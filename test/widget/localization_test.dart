import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/app.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/domain/ports/audio_session.dart';
import 'package:memoswish/presentation/accessibility/study_actions.dart';
import 'package:memoswish/presentation/appearance/appearance_controller.dart';
import 'package:memoswish/presentation/feed/feed_controller.dart';
import 'package:memoswish/presentation/feed/feed_screen.dart';
import 'package:memoswish/presentation/feed/reader_screen.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/l10n/localization.dart';
import 'package:memoswish/presentation/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/appearance.dart';
import '../support/fakes.dart';

void main() {
  late SharedPreferences appearancePrefs;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    appearancePrefs = await SharedPreferences.getInstance();
  });
  test('saved locale normalizes regional tags and rejects malformed values deterministically', () {
    for (final value in ['en', 'EN', 'en-US', 'en_GB']) {
      expect(resolveAppLocale(value), const Locale('en'));
    }
    for (final value in ['zh', 'zh-Hant-TW', 'fr-FR', '', ' english ', 'en--US', 'english', 'en!']) {
      expect(resolveAppLocale(value), const Locale('zh'));
    }
  });

  testWidgets('Material delegates, ICU count, dates, percent and placeholders follow locale', (tester) async {
    for (final locale in ['zh', 'en']) {
      await tester.pumpWidget(
        MaterialApp(
          locale: Locale(locale),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) {
              final s = stringsOf(context);
              return Scaffold(
                body: Column(
                  children: [
                    Text(s.retainedCards(0)),
                    Text(s.retainedCards(1)),
                    Text(s.retainedCards(1000)),
                    Text(s.cachedAt(DateTime(2026, 11, 11))),
                    Text(s.hitRate(0.5)),
                    Text(s.inlineImage("{literal} 'quote'")),
                    Text(MaterialLocalizations.of(context).closeButtonTooltip),
                  ],
                ),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('50%'), findsOneWidget);
      expect(find.textContaining("{literal} 'quote'"), findsOneWidget);
      expect(find.textContaining(locale == 'en' ? 'One retained card' : '保留 1 张卡片'), findsOneWidget);
      expect(find.textContaining('2026'), findsOneWidget);
      expect(find.text(locale == 'en' ? 'Close' : '关闭'), findsOneWidget);
    }
  });

  test('role labels follow catalogs and preserve unknown machine roles without granting permission', () {
    final zh = lookupAppLocalizations(const Locale('zh'));
    final en = lookupAppLocalizations(const Locale('en'));
    expect(zh.accountRole('member'), '成员');
    expect(en.accountRole('member'), 'Member');
    expect(zh.accountRole('future_role'), 'future_role');
    expect(en.accountRole('future_role'), 'future_role');
  });

  test('typed errors use current language without changing machine semantics', () {
    const error = NetworkException('Private transport diagnostic');
    expect(localizedError(lookupAppLocalizations(const Locale('zh')), error), contains('无法连接'));
    expect(localizedError(lookupAppLocalizations(const Locale('en')), error), contains('Cannot connect'));
    expect(localizedError(lookupAppLocalizations(const Locale('en')), error), isNot(contains('Private')));
  });
  testWidgets('locale rebuild preserves reader, playback and exposure; retirement removes private reader', (
    tester,
  ) async {
    final clock = FakeClock();
    final players = FakePlayerFactory();
    final repository = FakeFeedRepository([FeedPage.fromJson(loadFixture('feed-page.json'))]);
    final store = MemorySessionStore(
      session: Session(
        mode: ConnectionMode.demo,
        baseUrl: 'http://127.0.0.1:8787',
        serverInfo: ServerInfo.fromJson(loadFixture('server-info.json')),
      ),
    );
    final queue = MemoryFeedbackQueueStore();
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(appearancePrefs),
        appearanceStoreProvider.overrideWithValue(testAppearanceStore(appearancePrefs)),
        sessionStoreProvider.overrideWithValue(store),
        clockProvider.overrideWithValue(clock),
        schedulerProvider.overrideWithValue(ManualScheduler(clock)),
        feedRepositoryProvider.overrideWithValue(repository),
        feedbackRepositoryProvider.overrideWithValue(FakeFeedbackRepository()),
        feedbackQueueStoreProvider.overrideWithValue(queue),
        assetRepositoryProvider.overrideWithValue(FakeAssetRepository()),
        audioPlayerFactoryProvider.overrideWithValue(() => players.call),
        audioSessionProvider.overrideWithValue(SilentAudioSession()),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const MemoswishApp()));
    await tester.pumpAndSettle();
    expect(find.byType(FeedScreen), findsOneWidget);
    clock.advance(const Duration(seconds: 1));
    final before = container.read(feedControllerProvider);
    final loads = players.players['tts']!.calls.where((call) => call.startsWith('load:')).length;
    await tester.tap(find.byTooltip('更多操作'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, '阅读完整内容'));
    await tester.pumpAndSettle();
    final reader = tester.state(find.byType(ReaderScreen));
    await container.read(settingsProvider.notifier).setLocale('en-US');
    await tester.pumpAndSettle();
    expect(identical(tester.state(find.byType(ReaderScreen)), reader), true);
    expect(find.text('Read full content'), findsOneWidget);
    expect(container.read(feedControllerProvider).currentIndex, before.currentIndex);
    expect(container.read(feedControllerProvider).emittedFeedback, before.emittedFeedback);
    expect(players.players['tts']!.calls.where((call) => call.startsWith('load:')).length, loads);
    expect(repository.explainRequests, isEmpty);
    expect(store.settings.locale, 'en-US');
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await tester.pumpAndSettle();
    expect(container.read(feedControllerProvider).currentIndex, 1);
    expect(container.read(feedControllerProvider).emittedFeedback, before.emittedFeedback + 1);
    expect(queue.saved.single.event.swipeVelocity, 0);
    final staleReaderCallback = tester
        .widget<StudyActionScope>(find.byType(StudyActionScope).hitTestable())
        .callbacks[StudyAction.reader]!;
    await tester.tap(find.byTooltip('More actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'Read full content'));
    await tester.pumpAndSettle();
    var retired = false;
    final retiring = container.read(sessionResourcesProvider).retire().then((_) => retired = true);
    while (!retired) {
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    }
    await retiring;
    await tester.pumpAndSettle();
    staleReaderCallback();
    await tester.pumpAndSettle();
    expect(find.byType(ReaderScreen), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
