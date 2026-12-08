@Tags(['integration'])
library;

import 'dart:io';

import 'package:dio/io.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/data/ai/byo_ai_client.dart';
import 'package:memoswish/data/ai/byo_ai_service.dart';
import 'package:memoswish/data/api/content_repository.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/presentation/ai/ai_providers.dart';
import 'package:memoswish/presentation/content/content_providers.dart';
import 'package:memoswish/presentation/feed/widgets/deep_explain_drawer.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test/data/secure_session_store_test.dart' show MemoryVault;
import '../test/support/appearance.dart';
import '../test/support/fakes.dart';
import '../test/support/isolated_learning_daemon.dart';

class _RealNetwork extends HttpOverrides {}

Future<void> _waitFor(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 400 && finder.evaluate().isEmpty; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
    await tester.pump(const Duration(milliseconds: 10));
  }
  expect(finder, findsOneWidget);
}

void main() {
  late MemoswishApi api;
  late Session session;
  late LearnCard source;
  late Deck target;
  late SharedPreferences prefs;

  setUp(() async {
    final url = await startIsolatedLearningDaemon();
    final dio = MemoswishApi.createDio()
      ..httpClientAdapter = IOHttpClientAdapter(
        createHttpClient: () => HttpOverrides.runWithHttpOverrides(HttpClient.new, _RealNetwork()),
      );
    api = MemoswishApi(baseUrl: url, dio: dio);
    addTearDown(api.close);
    session = Session(mode: ConnectionMode.selfHosted, baseUrl: url, serverInfo: await api.serverInfo());
    final sourceDeck = await api.createContentDeck('Practice', '', 'en-US');
    source = await api.saveContentCard(
      CardSave(
        card: CardDraft(
          deckId: sourceDeck.id,
          front: const CardFace(title: 'Practice', titleLang: 'en-US'),
          back: const CardFace(title: 'Repeat a skill'),
        ),
        publish: true,
      ),
    );
    target = await api.createContentDeck('Private examples', '', 'en-US');

    prefs = await resetTestPreferences();
  });

  testWidgets('saving BYO examples creates an unpublished card in the selected private deck over HTTP', (tester) async {
    final service = ByoAiService(
      MemoryVault(),
      prefs,
      FakeClock(),
      ByoAiClient(
        (_, _, _) async => {
          'choices': [
            {
              'message': {'content': 'I practice every day'},
            },
          ],
        },
      ),
    );
    await service.save(
      ByoAiEndpoint.parse('https://api.example.com/v1'),
      newKey: 'synthetic-test-key',
      model: 'example-model',
      dailyCap: 10,
      enabled: true,
      approved: true,
    );
    final repository = ApiContentRepository(api, onMutation: () async {});
    addTearDown(repository.retire);
    const locale = Locale('en');
    final s = lookupAppLocalizations(locale);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(MemorySessionStore(session: session)),
          contentRepositoryProvider.overrideWithValue(repository),
          byoAiServiceProvider.overrideWithValue(service),
        ],
        child: MaterialApp(
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: DeepExplainDrawer(card: source)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final examples = find.widgetWithText(OutlinedButton, s.byoAiExamples);
    await tester.ensureVisible(examples);
    await tester.tap(examples);
    await tester.pumpAndSettle();

    final save = find.widgetWithText(OutlinedButton, s.byoAiPrivateCopy);
    await tester.ensureVisible(save);
    await tester.runAsync(() => tester.tap(save));
    final chosenDeck = find.widgetWithText(ListTile, target.title);
    await _waitFor(tester, chosenDeck);
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      expect(await api.contentCards(target.id), isEmpty);
      await tester.tap(chosenDeck);
    });
    await _waitFor(tester, find.text(s.byoAiCopySaved));
    await tester.runAsync(() async {
      final draft = (await api.contentCards(target.id)).single;
      expect(draft.deckId, target.id);
      expect(draft.published, isFalse);
      expect(draft.content?.publication, 'draft');
      expect(draft.content?.provenance.method, 'provider');
      expect(draft.content?.provenance.sourceGenerationClaim, 'byo-ai');
      expect(draft.back.primaryText, 'I practice every day');
      expect((await api.contentCards(source.deckId)).single.id, source.id);
      expect((await api.stats(deckId: target.id)).totalCards, 0);
    });
    expect(tester.takeException(), isNull);
  });
}
