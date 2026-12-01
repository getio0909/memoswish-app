import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/edition.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/data/api/content_repository.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/domain/repositories/content_repository.dart';
import 'package:memoswish/presentation/content/content_providers.dart';
import 'package:memoswish/presentation/content/content_screen.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/providers.dart';

import '../support/fakes.dart';
import '../support/repository_http.dart';

class _ImportRepository implements ContentRepository {
  static const _importedDeckId = 'imported-deck';
  final imported = Deck.fromJson({...loadFixture('deck.json'), 'id': _importedDeckId});
  final importedCard = LearnCard.fromJson({...loadFixture('card.json'), 'deck_id': _importedDeckId});
  final packRequests = <ContentImport>[];
  final apkgRequests = <ContentApkgImport>[];
  final cardReads = <(String, int)>[];
  int deckReads = 0;
  bool importFails = false;
  bool cardsFail = false;

  @override
  Future<List<Deck>> decks() async {
    deckReads++;
    return [];
  }

  @override
  Future<Deck> importPack(ContentImport input) async {
    packRequests.add(input);
    if (importFails) throw const NetworkException('Import request failed');
    return imported;
  }

  @override
  Future<Deck> importApkg(ContentApkgImport input) async {
    apkgRequests.add(input);
    return imported;
  }

  @override
  Future<List<LearnCard>> cards(String deckId, {int offset = 0}) async {
    cardReads.add((deckId, offset));
    if (cardsFail) throw const NetworkException('Card read failed');
    return [importedCard];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<AppLocalizations> _openImport(
  WidgetTester tester,
  ContentRepository repository, {
  required String fixture,
  Locale locale = const Locale('en'),
  EditionConfiguration edition = EditionConfiguration.community,
}) async {
  final session = Session(
    mode: edition.officialCloud ? ConnectionMode.cloud : ConnectionMode.selfHosted,
    baseUrl: 'https://learn.example',
    serverInfo: ServerInfo.fromJson(loadFixture('server-info.json')),
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        editionProvider.overrideWithValue(edition),
        sessionStoreProvider.overrideWithValue(MemorySessionStore(session: session)),
        contentRepositoryProvider.overrideWithValue(repository),
      ],
      child: MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(),
      ),
    ),
  );
  unawaited(
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .push<void>(MaterialPageRoute<void>(builder: (_) => const ContentScreen())),
  );
  await tester.pumpAndSettle();
  final strings = lookupAppLocalizations(locale);
  await _tap(tester, strings.contentImport);
  await tester.enterText(find.byType(TextField), jsonEncode(loadFixture(fixture)));
  return strings;
}

Future<void> _tap(WidgetTester tester, String label) async {
  final action = find.widgetWithText(FilledButton, label);
  await tester.ensureVisible(action);
  await tester.pumpAndSettle();
  await tester.tap(action);
  await tester.pumpAndSettle();
}

void main() {
  for (final (edition, locale, fixture) in [
    (EditionConfiguration.community, const Locale('en'), 'portable-deck-pack.json'),
    (EditionConfiguration.commercial, const Locale('zh'), 'apkg-import-request.json'),
  ]) {
    testWidgets('import shows the first page of cards from $fixture', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repository = _ImportRepository();
      final strings = await _openImport(tester, repository, fixture: fixture, locale: locale, edition: edition);
      await _tap(tester, strings.contentImportDraft);

      expect(repository.packRequests.length + repository.apkgRequests.length, 1);
      expect(repository.cardReads, [(repository.imported.id, 0)]);
      expect(find.text(repository.imported.title), findsOneWidget);
      expect(find.widgetWithText(ListTile, repository.importedCard.front.title).hitTestable(), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
    });
  }

  testWidgets('retry after a successful import only reads the imported deck', (tester) async {
    final repository = _ImportRepository()..cardsFail = true;
    final strings = await _openImport(tester, repository, fixture: 'deck-pack.json');
    await _tap(tester, strings.contentImportPublish);

    const message = 'Deck imported. Could not load cards.';
    final notice = find.text(message);
    expect(find.text(repository.imported.title), findsOneWidget);
    expect(notice, findsOneWidget);
    expect(tester.getSemantics(notice), matchesSemantics(label: message, isLiveRegion: true));
    expect(find.text(strings.contentError), findsNothing);
    expect(find.text(strings.contentImportPublish), findsNothing);
    expect(find.text(strings.contentFirst), findsNothing);
    expect(repository.cardReads, [(repository.imported.id, 0)]);

    final retry = find.widgetWithText(FilledButton, strings.contentRetry);
    expect(tester.getSize(retry).height, greaterThanOrEqualTo(48));
    await _tap(tester, strings.contentRetry);
    expect(notice, findsOneWidget);
    expect(repository.packRequests, hasLength(1));
    expect(repository.cardReads, List.filled(2, (repository.imported.id, 0)));

    repository.cardsFail = false;
    await _tap(tester, strings.contentRetry);
    expect(notice, findsNothing);
    expect(retry, findsNothing);
    expect(find.text(repository.importedCard.front.title), findsOneWidget);
    expect(repository.packRequests.single.publish, isTrue);
    expect(repository.apkgRequests, isEmpty);
    expect(repository.deckReads, 1);
    expect(repository.cardReads, List.filled(3, (repository.imported.id, 0)));
  });

  testWidgets('rapid retry starts one card GET and a late response leaves the popped route closed', (tester) async {
    const deckId = 'imported-deck';
    const importPath = '/v1/content/import';
    const cardsPath = '/v1/decks/$deckId/cards';
    final http = RepositoryHttp()
      ..responses['/v1/decks'] = []
      ..responses[importPath] = {...loadFixture('deck.json'), 'id': deckId}
      ..statuses[cardsPath] = 503;
    final api = MemoswishApi(baseUrl: 'https://learn.example', dio: MemoswishApi.createDio()..httpClientAdapter = http);
    addTearDown(api.close);
    final repository = ApiContentRepository(api, onMutation: () async {});
    final strings = await _openImport(tester, repository, fixture: 'portable-deck-pack.json');
    await _tap(tester, strings.contentImportDraft);
    expect(find.text(strings.contentImportedCardsError), findsOneWidget);

    final response = Completer<void>();
    final card = {...loadFixture('card.json'), 'deck_id': deckId};
    http
      ..statuses[cardsPath] = 200
      ..responses[cardsPath] = [card]
      ..barrier = response;
    final retry = find.widgetWithText(FilledButton, strings.contentRetry);
    final content = tester.state(find.byType(ContentScreen));

    // 在重建移除按钮前完成两次点击，覆盖同一帧内的重入。
    await tester.tap(retry);
    await tester.tap(retry);
    await tester.idle();
    await tester.pump();

    final requests = http.requests.map((request) => (request.method, request.uri.path));
    final expected = [('GET', '/v1/decks'), ('POST', importPath), ('GET', cardsPath), ('GET', cardsPath)];
    expect(requests, expected);
    expect(http.requests.last.uri.queryParameters, {'offset': '0', 'limit': '50'});
    expect(response.isCompleted, isFalse);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);

    Navigator.of(content.context).pop();
    await tester.pumpAndSettle();
    expect(content.mounted, isFalse);
    expect(response.isCompleted, isFalse);

    response.complete();
    await tester.idle();
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(tester.takeException(), isNull);
    expect(find.byType(ContentScreen), findsNothing);
    expect(requests, expected);
  });

  testWidgets('import failure preserves the form, error and request identity', (tester) async {
    final repository = _ImportRepository()..importFails = true;
    final strings = await _openImport(tester, repository, fixture: 'deck-pack.json');
    await _tap(tester, strings.contentImportDraft);

    expect(find.text(strings.contentError), findsOneWidget);
    expect(find.text(repository.imported.title), findsNothing);
    expect(find.byType(TextField), findsOneWidget);
    expect(repository.cardReads, isEmpty);
    final key = repository.packRequests.single.idempotencyKey;
    expect(key, isNotEmpty);

    await _tap(tester, strings.contentImportDraft);
    expect(find.text(strings.contentError), findsOneWidget);
    expect(repository.packRequests.map((request) => request.idempotencyKey), [key, key]);
    expect(repository.cardReads, isEmpty);
  });
}
