import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/core/json.dart';
import 'package:memoswish/data/api/content_repository.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/data/storage/deck_files.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/domain/repositories/content_repository.dart';
import 'package:memoswish/presentation/community/community_providers.dart';
import 'package:memoswish/presentation/content/card_editor.dart';
import 'package:memoswish/presentation/content/content_providers.dart';
import 'package:memoswish/presentation/content/content_screen.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/layout/app_sheet.dart';
import 'package:memoswish/presentation/layout/file_target.dart';
import 'package:memoswish/presentation/providers.dart';

import '../support/fakes.dart';
import '../support/fields.dart';
import '../support/repository_http.dart';

class _ImportRepository implements ContentRepository {
  static const _importedDeckId = 'imported-deck';
  final imported = Deck.fromJson({...loadFixture('deck.json'), 'id': _importedDeckId});
  final importedCard = LearnCard.fromJson({...loadFixture('card.json'), 'deck_id': _importedDeckId});
  final packRequests = <ContentImport>[];
  final apkgRequests = <ContentApkgImport>[];
  final cardReads = <(String, int)>[];
  final exports = <String>[];
  List<Deck> listed = [];
  List<LearnCard> deckCards = [];
  final deletes = <String>[];
  final deckDeletes = <String>[];
  int deckReads = 0;
  bool importFails = false;
  ApkgImportResult? apkgResult;
  final apkgAnswers = <Object>[];
  bool cardsFail = false;

  Completer<void>? decksGate;
  @override
  Future<List<Deck>> decks() async {
    deckReads++;
    await decksGate?.future;
    return listed;
  }

  List<StarterDeck> ready = const [
    StarterDeck(id: 'one', title: 'Starter one', description: '', attribution: 'Memoswish', rights: 'MIT'),
  ];
  @override
  Future<List<StarterDeck>> starters() async => ready;

  Completer<void>? installGate;
  @override
  Future<Deck> install(String id, String idempotencyKey) async {
    await installGate?.future;
    listed = [imported];
    return imported;
  }

  @override
  Future<Deck> importPack(ContentImport input) async {
    packRequests.add(input);
    if (importFails) throw const NetworkException('Import request failed');
    return imported;
  }

  @override
  Future<ApkgImportResult> importApkg(ContentApkgImport input) async {
    apkgRequests.add(input);
    if (importFails) throw const NetworkException('Import request failed');
    if (apkgAnswers.isNotEmpty) {
      final answer = apkgAnswers.removeAt(0);
      if (answer is Exception) throw answer;
      return answer as ApkgImportResult;
    }
    return apkgResult ?? ApkgImportResult(deck: imported);
  }

  @override
  Future<Deck> editDeck(Deck deck, DeckEdit edit) async =>
      Deck.fromJson({...deck.toJson(), 'title': edit.title, 'revision': edit.expectedRevision + 1});

  @override
  Future<void> deleteDeck(Deck deck) async {
    deckDeletes.add(deck.id);
    listed = [];
  }

  @override
  Future<void> delete(LearnCard card) async => deletes.add(card.id);

  @override
  Future<LearnCard> card(String id) async => importedCard;

  @override
  Future<List<ContentReport>> reports(String id, {int offset = 0}) async => [];

  @override
  Future<List<CardRevision>> revisions(String id, {int before = 4294967296}) async => [];

  @override
  Future<PortableDeckPack> exportPortable(String deckId) async {
    exports.add(deckId);
    return PortableDeckPack.fromJson(loadFixture('portable-deck-pack.json'));
  }

  @override
  Future<List<LearnCard>> cards(String deckId, {int offset = 0, String query = ''}) async {
    cardReads.add((deckId, offset));
    if (cardsFail) throw const NetworkException('Card read failed');
    if (deckCards.isNotEmpty) return deckCards.skip(offset).take(50).toList();
    return [importedCard];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Files implements DeckFileTransfer {
  final picks = <Object?>[];
  final shared = <(String, List<int>)>[];
  bool delivers = true;
  @override
  Future<DeckFile?> pick() async {
    final next = picks.removeAt(0);
    if (next is Exception) throw next;
    return next as DeckFile?;
  }

  @override
  Future<bool> share(String fileName, List<int> bytes) async {
    shared.add((fileName, bytes));
    return delivers;
  }
}

Future<AppLocalizations> _openContent(
  WidgetTester tester,
  ContentRepository repository,
  DeckFileTransfer files, {
  Locale locale = const Locale('en'),
  LearnCard? initialCard,
  List<PublishedDeck> published = const [],
  String? protocol,
  bool pickStarter = false,
}) async {
  final session = Session(
    mode: ConnectionMode.selfHosted,
    baseUrl: 'https://learn.example',
    serverInfo: ServerInfo.fromJson({...loadFixture('server-info.json'), 'protocol_version': ?protocol}),
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sessionStoreProvider.overrideWithValue(MemorySessionStore(session: session)),
        contentRepositoryProvider.overrideWithValue(repository),
        deckFileTransferProvider.overrideWithValue(files),
        publishedDecksProvider.overrideWith((ref) async => published),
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
        .push<void>(
          MaterialPageRoute<void>(
            builder: (_) => ContentScreen(initialCard: initialCard, pickStarter: pickStarter),
          ),
        ),
  );
  await tester.pumpAndSettle();
  return lookupAppLocalizations(locale);
}

Future<AppLocalizations> _openImport(
  WidgetTester tester,
  ContentRepository repository, {
  required String fixture,
  Locale locale = const Locale('en'),
  DeckFileTransfer? files,
}) async {
  final session = Session(
    mode: ConnectionMode.selfHosted,
    baseUrl: 'https://learn.example',
    serverInfo: ServerInfo.fromJson(loadFixture('server-info.json')),
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sessionStoreProvider.overrideWithValue(MemorySessionStore(session: session)),
        contentRepositoryProvider.overrideWithValue(repository),
        if (files != null) deckFileTransferProvider.overrideWithValue(files),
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
  await _add(tester, strings.contentImport);
  await tester.tap(find.text(strings.contentImportJson));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), jsonEncode(loadFixture(fixture)));
  await tester.pumpAndSettle();
  return strings;
}

Future<void> _tap(WidgetTester tester, String label) async {
  final action = find.ancestor(
    of: find.text(label),
    matching: find.byWidgetPredicate(
      (widget) => widget is ButtonStyleButton || widget is ListTile || widget is FileTarget,
    ),
  );
  await tester.ensureVisible(action);
  await tester.pumpAndSettle();
  await tester.tap(action);
  await tester.pumpAndSettle();
}

/// “添加卡组”面板里的一项。
Future<void> _add(WidgetTester tester, String label) async {
  await tester.tap(find.byKey(const ValueKey('add-deck')));
  await tester.pumpAndSettle();
  await _tap(tester, label);
}

/// 卡组页或卡片页右上角菜单里的一项。
Future<void> _menu(WidgetTester tester, String menu, String action) async {
  await tester.tap(find.byKey(ValueKey(menu)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(ValueKey(action)));
  await tester.pumpAndSettle();
}

void main() {
  for (final (locale, fixture) in [
    (const Locale('en'), 'portable-deck-pack.json'),
    (const Locale('zh'), 'apkg-import-request.json'),
  ]) {
    testWidgets('import shows the first page of cards from $fixture', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repository = _ImportRepository();
      final strings = await _openImport(tester, repository, fixture: fixture, locale: locale);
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

    final message = strings.contentImportedCardsError;
    final notice = find.text(message);
    expect(find.text(repository.imported.title), findsOneWidget);
    expect(notice, findsOneWidget);
    expect(
      tester.getSemantics(notice).getSemanticsData().label +
          tester.getSemantics(notice).parent!.getSemanticsData().label,
      contains(message),
    );
    expect(find.text(strings.contentError), findsNothing);
    expect(find.text(strings.contentImportPublish), findsNothing);
    expect(repository.cardReads, [(repository.imported.id, 0)]);

    final retry = find.widgetWithText(TextButton, strings.contentRetry);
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
    final retry = find.widgetWithText(TextButton, strings.contentRetry);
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

    expect(find.text(strings.networkError), findsOneWidget);
    expect(find.text(repository.imported.title), findsNothing);
    expect(find.byType(TextField), findsOneWidget);
    expect(repository.cardReads, isEmpty);
    final key = repository.packRequests.single.idempotencyKey;
    expect(key, isNotEmpty);

    await _tap(tester, strings.contentImportDraft);
    expect(find.text(strings.networkError), findsOneWidget);
    expect(repository.packRequests.map((request) => request.idempotencyKey), [key, key]);
    expect(repository.cardReads, isEmpty);
  });

  testWidgets('a chosen APKG file imports with its name as title and a stable request identity', (tester) async {
    final repository = _ImportRepository();
    final files = _Files()..picks.add(DeckFile('Spanish verbs.apkg', Uint8List.fromList([1, 2, 3])));
    final strings = await _openContent(tester, repository, files);
    await _add(tester, strings.contentImport);
    await _tap(tester, strings.contentChooseFile);

    expect(find.text('Spanish verbs.apkg'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    repository.importFails = true;
    await _tap(tester, strings.contentImportDraft);
    await _tap(tester, strings.contentImportDraft);

    final requests = repository.apkgRequests;
    expect(requests, hasLength(2));
    expect(requests.first.apkg.apkgBase64, base64Encode([1, 2, 3]));
    expect(requests.first.apkg.title, 'Spanish verbs');
    expect(requests.first.publish, isFalse);
    expect(requests.map((request) => request.apkg.requestId).toSet(), hasLength(1));
    expect(repository.packRequests, isEmpty);
  });

  testWidgets('a large Anki file arrives in parts and says what came along', (tester) async {
    final repository = _ImportRepository();
    repository.apkgResult = ApkgImportResult(
      deck: repository.imported,
      imported: 400,
      total: 1206,
      skipped: 2,
      restored: 150,
      audioOmitted: 7,
    );
    final files = _Files()..picks.add(DeckFile('Spanish.apkg', Uint8List.fromList([1, 2, 3])));
    final strings = await _openContent(tester, repository, files);
    await _add(tester, strings.contentImport);
    await _tap(tester, strings.contentChooseFile);
    await _tap(tester, strings.contentImportPublish);

    final sent = [for (final request in repository.apkgRequests) request.apkg];
    expect(sent.map((apkg) => apkg.part), [0, 1, 2]);
    expect(sent.map((apkg) => apkg.title), ['Spanish', 'Spanish (2)', 'Spanish (3)']);
    expect(sent.map((apkg) => apkg.requestId).toSet(), hasLength(3));
    expect(
      find.text(
        '1200 cards imported into 3 decks of up to 500. 450 keep their Anki progress. '
        '6 were left out because they can’t be shown here. Sound isn’t imported.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('a very long file name leaves room for the part number', (tester) async {
    final repository = _ImportRepository();
    repository.apkgResult = ApkgImportResult(deck: repository.imported, imported: 500, total: 600);
    final files = _Files()..picks.add(DeckFile('${'词' * 230}.apkg', Uint8List.fromList([1, 2, 3])));
    final strings = await _openContent(tester, repository, files);
    await _add(tester, strings.contentImport);
    await _tap(tester, strings.contentChooseFile);
    await _tap(tester, strings.contentImportPublish);
    expect(repository.apkgRequests.map((request) => request.apkg.title), ['词' * 200, '${'词' * 196} (2)']);
  });

  testWidgets('parts without a usable card are passed over', (tester) async {
    const empty = ApiException(
      statusCode: 400,
      code: 'bad_request',
      message: 'invalid input: Anki file has no cards that can be imported',
    );
    const missing = ApiException(
      statusCode: 400,
      code: 'bad_request',
      message: 'invalid input: Anki file has no such part',
    );
    final repository = _ImportRepository();
    final file = DeckFile('Spanish.apkg', Uint8List.fromList([1, 2, 3]));
    final files = _Files()..picks.addAll([file, file]);
    final strings = await _openContent(tester, repository, files);
    await _add(tester, strings.contentImport);
    await _tap(tester, strings.contentChooseFile);
    repository.apkgAnswers.addAll([empty, missing]);
    await _tap(tester, strings.contentImportPublish);
    expect(find.text(strings.ankiNoCards), findsOneWidget);
    expect(repository.apkgRequests, hasLength(2));

    repository.apkgAnswers.addAll([
      empty,
      ApkgImportResult(deck: repository.imported, imported: 500, total: 1100),
      empty,
    ]);
    await _tap(tester, strings.contentImportPublish);
    expect(repository.apkgRequests.map((request) => request.apkg.part), [0, 1, 0, 1, 2]);
    expect(find.text('500 cards imported. 600 were left out because they can’t be shown here.'), findsOneWidget);
  });

  testWidgets('a file that never yields a card stops after the last possible part', (tester) async {
    const empty = ApiException(
      statusCode: 400,
      code: 'bad_request',
      message: 'invalid input: Anki file has no cards that can be imported',
    );
    final repository = _ImportRepository()..apkgAnswers.addAll(List.filled(100, empty));
    final files = _Files()..picks.add(DeckFile('Empty.apkg', Uint8List.fromList([1, 2, 3])));
    final strings = await _openContent(tester, repository, files);
    await _add(tester, strings.contentImport);
    await _tap(tester, strings.contentChooseFile);
    await _tap(tester, strings.contentImportPublish);
    expect(find.text(strings.ankiNoCards), findsOneWidget);
    expect(repository.apkgRequests, hasLength(40));
  });

  testWidgets('an older server gets no parts and files from a current Anki are explained first', (tester) async {
    final repository = _ImportRepository();
    final modern = Uint8List.fromList([80, 75, ...ascii.encode('collection.anki21b'), 0]);
    final files = _Files()
      ..picks.addAll([
        DeckFile('new.apkg', modern),
        DeckFile('old.apkg', Uint8List.fromList([80, 75])),
      ]);
    final strings = await _openContent(tester, repository, files, protocol: '2.42.0');
    await _add(tester, strings.contentImport);
    await _tap(tester, strings.contentChooseFile);
    expect(find.text(strings.ankiNeedsOlderFormat), findsOneWidget);
    expect(find.text('new.apkg'), findsNothing);
    await _tap(tester, strings.contentChooseFile);
    await _tap(tester, strings.contentImportPublish);
    expect(repository.apkgRequests.single.apkg.part, isNull);
    expect(find.byKey(const ValueKey('anki-import')), findsNothing);
  });

  testWidgets('a chosen JSON pack imports the file contents instead of the text field', (tester) async {
    final repository = _ImportRepository();
    final pack = utf8.encode(jsonEncode(loadFixture('portable-deck-pack.json')));
    final files = _Files()..picks.add(DeckFile('pack.memoswish.json', Uint8List.fromList(pack)));
    final strings = await _openContent(tester, repository, files);
    await _add(tester, strings.contentImport);
    await _tap(tester, strings.contentChooseFile);
    await _tap(tester, strings.contentImportPublish);

    expect(repository.packRequests.single.publish, isTrue);
    expect(
      repository.packRequests.single.pack.toJson(),
      PortableDeckPack.fromJson(asJsonMap(jsonDecode(utf8.decode(pack)))).toJson(),
    );
    expect(find.text(repository.imported.title), findsOneWidget);
  });

  testWidgets('rejected files explain why and can be removed to paste instead', (tester) async {
    final repository = _ImportRepository();
    final files = _Files()
      ..picks.addAll([
        const DeckFileTooLarge(apkgFileLimit),
        const DeckFileUnsupported(),
        DeckFile('deck.apkg', Uint8List(1)),
      ]);
    final strings = await _openContent(tester, repository, files);
    await _add(tester, strings.contentImport);
    await _tap(tester, strings.contentChooseFile);
    expect(find.text(strings.contentFileTooLarge(10)), findsOneWidget);
    await _tap(tester, strings.contentChooseFile);
    expect(find.text(strings.contentFileUnsupported), findsOneWidget);
    await _tap(tester, strings.contentChooseFile);
    expect(find.text(strings.contentFileUnsupported), findsNothing);
    expect(find.byType(TextField), findsNothing);

    await tester.tap(find.byTooltip(strings.contentClearFile));
    await tester.pumpAndSettle();
    expect(find.text(strings.contentImportJson), findsOneWidget);
    expect(repository.apkgRequests, isEmpty);
  });

  testWidgets('export shares the portable pack as a JSON file named after the deck', (tester) async {
    final repository = _ImportRepository();
    repository.listed = [repository.imported];
    final files = _Files();
    final strings = await _openContent(tester, repository, files);
    await tester.tap(find.widgetWithText(ListTile, repository.imported.title));
    await tester.pumpAndSettle();
    await _menu(tester, 'deck-menu', 'export-deck');

    expect(repository.exports, [repository.imported.id]);
    final (name, bytes) = files.shared.single;
    expect(name, deckExportFileName(repository.imported.title));
    expect(jsonDecode(utf8.decode(bytes)), PortableDeckPack.fromJson(loadFixture('portable-deck-pack.json')).toJson());
    expect(find.text(strings.contentExported), findsOneWidget);
  });

  testWidgets('a pasted word list imports as a named deck and retries with the same identity', (tester) async {
    final repository = _ImportRepository()..importFails = true;
    final strings = await _openContent(tester, repository, _Files());
    await _add(tester, strings.contentPaste);
    final submit = find.widgetWithText(FilledButton, strings.contentImportPublish);
    expect(tester.widget<FilledButton>(submit).onPressed, isNull);

    await tester.enterText(fieldLabeled(strings.contentDeckTitle), 'Kitchen words');
    await tester.enterText(find.byKey(const ValueKey('word-list')), 'whisk :: 打蛋器\nladle - 汤勺\nno back here');
    await tester.pumpAndSettle();
    expect(find.text('2 cards found. 1 line has no back and will be skipped.'), findsOneWidget);
    await _tap(tester, strings.contentImportPublish);
    expect(find.text(strings.networkError), findsOneWidget);

    repository.importFails = false;
    await _tap(tester, strings.contentImportPublish);
    final requests = repository.packRequests;
    expect(requests.map((request) => request.idempotencyKey).toSet(), hasLength(1));
    expect(requests.last.toJson(), requests.first.toJson());
    final content = requests.last.pack.content;
    expect((content.deck.title, content.deck.language, requests.last.publish), ('Kitchen words', 'en-US', true));
    expect(content.cards.map((card) => (card.front.title, card.back.title)), [('whisk', '打蛋器'), ('ladle', '汤勺')]);
    expect(find.text(repository.imported.title), findsOneWidget);
  });

  testWidgets('a word list without a name goes to the name box instead of leaving a gray button', (tester) async {
    final repository = _ImportRepository();
    final strings = await _openContent(tester, repository, _Files());
    await _add(tester, strings.contentPaste);
    await tester.enterText(
      find.byKey(const ValueKey('word-list')),
      [for (var i = 0; i < 12; i++) 'front $i - back $i'].join('\n'),
    );
    await tester.pumpAndSettle();
    await _tap(tester, strings.contentImportPublish);
    await tester.pumpAndSettle();
    expect(repository.packRequests, isEmpty);
    final message = find.text(strings.contentDeckTitleMissing);
    expect(message, findsOneWidget);
    expect(message.hitTestable(), findsOneWidget);
    tester.testTextInput.enterText('Kitchen words');
    await tester.pumpAndSettle();
    expect(message, findsNothing);
    await _tap(tester, strings.contentImportPublish);
    expect(repository.packRequests.single.pack.content.deck.title, 'Kitchen words');
  });

  testWidgets('a spreadsheet file becomes a deck that can be studied both ways', (tester) async {
    final repository = _ImportRepository();
    final files = _Files()
      ..picks.addAll([
        DeckFile('broken.csv', Uint8List.fromList([0xC4, 0xE3, 0x2C, 0xFF])),
        DeckFile('Spanish.csv', utf8.encode('word,meaning\r\nel perro,"dog, hound"\r\nla casa,house\r\nsolo,\r\n')),
      ]);
    final strings = await _openContent(tester, repository, files);
    await _add(tester, strings.contentImport);
    await _tap(tester, strings.contentChooseFile);
    expect(find.text(strings.contentFileEncoding), findsOneWidget);

    await _tap(tester, strings.contentChooseFile);
    expect(find.text('Spanish.csv'), findsOneWidget);
    expect(find.text('2 cards found. 1 line has no back and will be skipped.'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('list-two-way')));
    await tester.tap(find.byKey(const ValueKey('list-two-way')));
    await tester.pumpAndSettle();
    await _tap(tester, strings.contentImportPublish);

    final content = repository.packRequests.single.pack.content;
    expect(content.deck.title, 'Spanish');
    expect(content.cards.map((card) => (card.front.title, card.back.title)), [
      ('el perro', 'dog, hound'),
      ('dog, hound', 'el perro'),
      ('la casa', 'house'),
      ('house', 'la casa'),
    ]);
  });

  testWidgets('a long list becomes several decks, and a retry repeats the same requests', (tester) async {
    final repository = _ImportRepository()..importFails = true;
    final rows = [for (var i = 0; i < 1100; i++) 'w$i\tm$i'].join('\n');
    final strings = await _openContent(tester, repository, _Files()..picks.add(DeckFile('Big.txt', utf8.encode(rows))));
    await _add(tester, strings.contentImport);
    await _tap(tester, strings.contentChooseFile);
    expect(find.textContaining(strings.contentPasteSplit(3, 500)), findsOneWidget);
    await _tap(tester, strings.contentImportPublish);
    repository.importFails = false;
    await _tap(tester, strings.contentImportPublish);

    final requests = repository.packRequests;
    expect(requests.map((r) => r.pack.content.deck.title), ['Big (1/3)', 'Big (1/3)', 'Big (2/3)', 'Big (3/3)']);
    expect(requests.map((r) => r.pack.content.cards.length), [500, 500, 500, 100]);
    expect(requests[0].idempotencyKey, requests[1].idempotencyKey);
    expect(requests.map((r) => r.idempotencyKey).toSet(), hasLength(3));
  });

  testWidgets('saving deck details keeps its cards, and deleting a deck asks first', (tester) async {
    final repository = _ImportRepository();
    repository.listed = [
      Deck.fromJson({...repository.imported.toJson(), 'revision': 1}),
    ];
    final published = PublishedDeck(
      sourceDeckId: repository.imported.id,
      publicDeckId: 'public',
      publicVersion: 1,
      title: repository.imported.title,
      cardCount: 1,
      addedByCount: 0,
      publishedAt: DateTime.utc(2026),
    );
    final strings = await _openContent(tester, repository, _Files(), published: [published]);
    final own = ProviderScope.containerOf(tester.element(find.byType(ContentScreen)))
        .listen(ownSourceDecksProvider, (_, _) {});
    await tester.tap(find.widgetWithText(ListTile, repository.imported.title));
    await tester.pumpAndSettle();
    expect(own.read().value, {'public': repository.imported.id});
    await _menu(tester, 'deck-menu', 'edit-deck');
    await tester.enterText(fieldLabeled(strings.contentDeckTitle), 'Renamed');
    await _tap(tester, strings.saveAction);
    expect(find.text('Renamed'), findsOneWidget);
    expect(find.text(repository.importedCard.front.title), findsOneWidget);

    Future<void> requestDelete() => _menu(tester, 'deck-menu', 'delete-deck');

    await requestDelete();
    expect(find.text(strings.contentDeleteDeckConfirm('Renamed')), findsOneWidget);
    await tester.tap(find.text(strings.cancelAction));
    await tester.pumpAndSettle();
    expect(repository.deckDeletes, isEmpty);
    await requestDelete();
    await tester.tap(find.byKey(const ValueKey('delete-deck-confirm')));
    await tester.pumpAndSettle();
    expect(repository.deckDeletes, [repository.imported.id]);
    expect(own.read().value, isEmpty);
    expect(find.text(strings.contentDeckDeleted), findsOneWidget);
    expect(find.text('Renamed'), findsNothing);
  });

  testWidgets('a cancelled save shows no export confirmation', (tester) async {
    final repository = _ImportRepository();
    repository.listed = [repository.imported];
    final files = _Files()..delivers = false;
    final strings = await _openContent(tester, repository, files);
    await tester.tap(find.widgetWithText(ListTile, repository.imported.title));
    await tester.pumpAndSettle();
    await _menu(tester, 'deck-menu', 'export-deck');
    expect(files.shared, hasLength(1));
    expect(find.text(strings.contentExported), findsNothing);
  });

  testWidgets('deleting a loaded card moves the next page back so no card is skipped', (tester) async {
    final repository = _ImportRepository();
    repository.listed = [repository.imported];
    repository.deckCards = [
      for (var i = 0; i < 51; i++)
        LearnCard.fromJson({
          ...loadFixture('card.json'),
          'id': 'card-$i',
          'deck_id': repository.imported.id,
          'front': {...asJsonMap(loadFixture('card.json')['front']), 'title': 'Card $i'},
        }),
    ];
    final strings = await _openContent(tester, repository, _Files());
    await tester.tap(find.widgetWithText(ListTile, repository.imported.title));
    await tester.pumpAndSettle();
    final first = find.widgetWithText(ListTile, 'Card 0');
    await tester.ensureVisible(first);
    await tester.pumpAndSettle();
    await tester.tap(first);
    await tester.pumpAndSettle();
    await _menu(tester, 'card-menu', 'delete-card');
    await tester.tap(find.byKey(const ValueKey('delete-card-confirm')));
    await tester.pumpAndSettle();
    expect(repository.deletes, ['card-0']);
    repository.deckCards.removeAt(0);
    // 等短通知收起，它浮在清单末尾上方。
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await _tap(tester, strings.contentMore);
    expect(repository.cardReads.last, (repository.imported.id, 49));
    expect(find.widgetWithText(ListTile, 'Card 50'), findsOneWidget);
  });

  testWidgets('leaving a card returns to the same place in a long deck', (tester) async {
    final repository = _ImportRepository();
    final deck = repository.imported;
    final template = loadFixture('card.json');
    repository
      ..listed = [deck]
      ..deckCards = [
        for (var i = 0; i < 80; i++)
          LearnCard.fromJson({
            ...template,
            'id': 'card-$i',
            'deck_id': deck.id,
            'front': {...asJsonMap(template['front']), 'title': 'Card number $i'},
          }),
      ];
    final s = await _openContent(tester, repository, _Files());
    final list = find.byType(Scrollable).first;
    double offset() => tester.state<ScrollableState>(list).position.pixels;
    Future<void> open(String text) async {
      await tester.ensureVisible(find.text(text));
      await tester.pumpAndSettle();
      await tester.tap(find.text(text));
      await tester.pumpAndSettle();
    }

    await open(deck.title);
    await open(s.contentMore);
    await tester.ensureVisible(find.text('Card number 70'));
    await tester.pumpAndSettle();
    final before = offset();
    expect(before, greaterThan(3000));
    await tester.tap(find.text('Card number 70'));
    await tester.pumpAndSettle();
    expect(find.byType(CardEditorPage), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(offset(), before);
    expect(find.text('Card number 70').hitTestable(), findsOneWidget);
    // 重新打开卡组从头开始。
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await open(deck.title);
    expect(offset(), 0);
  });

  testWidgets('deleting a card opened from the feed returns to the deck list', (tester) async {
    final repository = _ImportRepository();
    await _openContent(tester, repository, _Files(), initialCard: repository.importedCard);
    await _menu(tester, 'card-menu', 'delete-card');
    await tester.tap(find.byKey(const ValueKey('delete-card-confirm')));
    await tester.pumpAndSettle();
    expect(repository.deletes, [repository.importedCard.id]);
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('add-deck')), findsOneWidget);
  });

  testWidgets('system Back goes up one step and asks before losing a card being written', (tester) async {
    final repository = _ImportRepository();
    repository.listed = [repository.imported];
    final s = await _openContent(tester, repository, _Files());
    await tester.tap(find.widgetWithText(ListTile, repository.imported.title));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('deck-add-card')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('card-front')), 'el perro');
    // 打开着的面板先关，不离开正在写的卡片。
    unawaited(
      showAppSheet<void>(
        tester.element(find.byType(CardEditorPage)),
        title: 'sheet',
        builder: (_) => const Text('open'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('open'), findsNothing);
    expect(find.text(s.unsavedTitle), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text(s.unsavedTitle), findsOneWidget);
    await tester.tap(find.text(s.unsavedKeep));
    await tester.pumpAndSettle();
    expect(find.text('el perro'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text(s.unsavedDiscard));
    await tester.pumpAndSettle();
    // 回到卡组，再回到清单，最后才离开。
    expect(find.byKey(const ValueKey('deck-study')), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('add-deck')), findsOneWidget);
    expect(repository.deckReads, 2);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(ContentScreen), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an empty deck name is pointed out instead of sent', (tester) async {
    final repository = _ImportRepository();
    final s = await _openContent(tester, repository, _Files());
    expect(find.text(s.contentEmpty), findsOneWidget);
    await _add(tester, s.contentCreate);
    await tester.tap(find.byKey(const ValueKey('save-deck')));
    await tester.pumpAndSettle();
    expect(find.text(s.contentDeckTitleMissing), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text(s.contentEmpty), findsOneWidget);
  });

  testWidgets('starter decks load even while the deck list is still being read', (tester) async {
    final repository = _ImportRepository();
    repository.listed = [repository.imported];
    final s = await _openContent(tester, repository, _Files());
    await tester.tap(find.widgetWithText(ListTile, repository.imported.title));
    await tester.pumpAndSettle();
    final gate = repository.decksGate = Completer<void>();
    await tester.tap(find.byType(BackButton));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.tap(find.byKey(const ValueKey('add-deck')));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.tap(find.text(s.contentStarter));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Starter one'), findsOneWidget);
    gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('Starter one'), findsOneWidget);
  });

  testWidgets('ready-made decks in the app’s language come first', (tester) async {
    StarterDeck deck(String id, String? language) => StarterDeck(
      id: id,
      title: 'Deck $id',
      description: '',
      attribution: 'Memoswish',
      rights: 'MIT',
      explainedIn: language,
      cardCount: language == null ? null : 40,
    );
    final repository = _ImportRepository()..ready = [deck('zh', 'zh-CN'), deck('en', 'en')];
    final s = await _openContent(tester, repository, _Files(), pickStarter: true);
    double top(String text) => tester.getTopLeft(find.text(text)).dy;
    expect(top('Deck en'), lessThan(top(s.contentStarterOther)));
    expect(top(s.contentStarterOther), lessThan(top('Deck zh')));
    expect(find.text('40 cards · Memoswish · MIT'), findsNWidgets(2));
    // 从学习页直接打开时，返回就回到学习页。
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.byType(ContentScreen), findsNothing);
  });

  testWidgets('older servers list ready-made decks without a language', (tester) async {
    final repository = _ImportRepository();
    final s = await _openContent(tester, repository, _Files(), pickStarter: true);
    expect(find.text('Starter one'), findsOneWidget);
    expect(find.text('Memoswish · MIT'), findsOneWidget);
    expect(find.text(s.contentStarterOther), findsNothing);
  });

  testWidgets('a starter deck that finishes late leaves the new deck form alone', (tester) async {
    final repository = _ImportRepository()..installGate = Completer<void>();
    final s = await _openContent(tester, repository, _Files());
    Future<void> settle() async {
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await tester.tap(find.byKey(const ValueKey('add-deck')));
    await settle();
    await tester.tap(find.text(s.contentStarter));
    await settle();
    await tester.tap(find.text(s.contentInstall));
    await tester.pump();
    await tester.tap(find.byType(BackButton));
    await settle();
    await tester.tap(find.byKey(const ValueKey('add-deck')));
    await settle();
    await tester.tap(find.text(s.contentCreate));
    await settle();
    await tester.enterText(find.byType(TextField).first, 'Half written');
    repository.installGate!.complete();
    await tester.pumpAndSettle();
    expect(find.text('Half written'), findsOneWidget);
  });
}
