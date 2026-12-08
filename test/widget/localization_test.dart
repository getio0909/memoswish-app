import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/app.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/data/storage/prefs_stores.dart';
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
import 'package:memoswish/presentation/startup_failure.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/appearance.dart';
import '../support/fakes.dart';

void main() {
  late SharedPreferences appearancePrefs;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    appearancePrefs = await SharedPreferences.getInstance();
  });
  test('only Chinese language tags resolve to Chinese', () {
    for (final value in ['en', 'EN', 'en-US', 'en_GB', 'fr-FR', 'ja-JP', '', 'zh--TW', 'zho']) {
      expect(resolveAppLocale(value), const Locale('en'));
    }
    for (final value in ['zh', 'ZH', 'zh-Hant', 'zh-Hant-TW', 'zh-TW', 'zh-HK', 'zh_CN', 'zh-u-nu-hanidec']) {
      expect(resolveAppLocale(value), const Locale('zh'));
    }
    expect(resolvePlatformLocale([], AppLocalizations.supportedLocales), const Locale('en'));
    expect(
      resolvePlatformLocale([const Locale('fr'), const Locale('zh')], AppLocalizations.supportedLocales),
      const Locale('en'),
    );
  });

  test('language migration preserves both legacy languages and unrelated preferences', () {
    expect(const AppSettings().locale, 'system');
    expect(AppSettings.fromJson({}).locale, 'system');
    final legacy = AppSettings.fromJson({'locale': 'zh', 'muted': true, 'bgm_volume': .4, 'show_debug_hud': true});
    expect(legacy.locale, 'zh');
    expect(legacy.muted, true);
    expect(legacy.bgmVolume, .4);
    expect(legacy.showDebugHud, true);
    for (final value in ['zh', 'ZH', 'zh-Hant-TW', 'zh_CN', 'zh-u-nu-hanidec', 'zh-min-nan']) {
      expect(AppSettings.fromJson({'locale': value}).locale, 'zh');
    }
    for (final value in ['en', 'en-US', 'en-GB', 'EN_gb', 'en-001', 'en-x-private', 'en-GB-oed']) {
      expect(AppSettings.fromJson({'locale': value}).locale, 'en');
    }
    for (final value in [42, '', 'english', 'zho', 'zh--TW', 'en-1', 'en-US-u', 'fr']) {
      expect(AppSettings.fromJson({'locale': value}).locale, 'system');
    }
    expect(AppSettings.fromJson({'interface_language': 'system', 'locale': 'en'}).locale, 'system');
    expect(AppSettings.fromJson({'interface_language': 42, 'locale': 'en'}).locale, 'system');
    for (final choice in ['system', 'zh', 'en']) {
      expect(AppSettings.fromJson(AppSettings(locale: choice).toJson()).locale, choice);
    }
  });

  for (final (saved, system, displayed) in [
    ('{"locale":"zh"}', const Locale('en', 'US'), const Locale('zh')),
    ('{"locale":"en-US"}', const Locale('zh', 'TW'), const Locale('en')),
    (null, const Locale('zh', 'TW'), const Locale('zh')),
    (null, const Locale('en', 'US'), const Locale('en')),
    (null, const Locale('fr'), const Locale('en')),
  ]) {
    testWidgets('app displays $displayed with saved settings $saved and system locale $system', (tester) async {
      final dispatcher = tester.binding.platformDispatcher;
      dispatcher.localesTestValue = [system];
      addTearDown(dispatcher.clearLocalesTestValue);
      if (saved != null) await appearancePrefs.setString(PrefsKeys.settings, saved);
      final store = PrefsSessionStore(appearancePrefs);
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(appearancePrefs),
          appearanceStoreProvider.overrideWithValue(testAppearanceStore(appearancePrefs)),
          sessionStoreProvider.overrideWithValue(store),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const MemoswishApp()));
      await tester.pumpAndSettle();
      final navigator = find.byType(Navigator).first;
      expect(Localizations.localeOf(tester.element(navigator)), displayed);
      if (saved != null) {
        await container.read(settingsProvider.notifier).setLocale('system');
        await tester.pumpAndSettle();
        expect(Localizations.localeOf(tester.element(navigator)), Locale(system.languageCode));
        expect(store.loadSettings().locale, 'system');
      }
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('startup failure follows platform locale changes through the same resolver', (tester) async {
    final dispatcher = tester.binding.platformDispatcher;
    dispatcher.localesTestValue = [const Locale('fr', 'FR')];
    addTearDown(dispatcher.clearLocalesTestValue);
    await tester.pumpWidget(StartupFailureApp(onRetry: () {}));
    await tester.pumpAndSettle();
    expect(find.text(lookupAppLocalizations(const Locale('en')).startupUnavailable), findsOneWidget);
    dispatcher.localesTestValue = [const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant')];
    await tester.pumpAndSettle();
    expect(find.text(lookupAppLocalizations(const Locale('zh')).startupUnavailable), findsOneWidget);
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
    final dispatcher = tester.binding.platformDispatcher;
    dispatcher.localesTestValue = [const Locale('zh', 'HK')];
    addTearDown(dispatcher.clearLocalesTestValue);
    final store = MemorySessionStore(
      settings: const AppSettings(),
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
    expect(find.text('要点整理'), findsOneWidget);
    dispatcher.localesTestValue = [const Locale('fr', 'FR')];
    await tester.pumpAndSettle();
    expect(find.text('Key points'), findsOneWidget);
    dispatcher.localesTestValue = [const Locale('zh', 'HK')];
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, '阅读完整内容'));
    await tester.pumpAndSettle();
    final reader = tester.state(find.byType(ReaderScreen));
    dispatcher.localesTestValue = [const Locale('ja', 'JP')];
    await tester.pumpAndSettle();
    expect(identical(tester.state(find.byType(ReaderScreen)), reader), true);
    expect(find.text('Read full content'), findsOneWidget);
    expect(container.read(feedControllerProvider).currentIndex, before.currentIndex);
    expect(container.read(feedControllerProvider).emittedFeedback, before.emittedFeedback);
    expect(players.players['tts']!.calls.where((call) => call.startsWith('load:')).length, loads);
    expect(repository.explainRequests, isEmpty);
    expect(store.settings.locale, 'system');
    await container.read(settingsProvider.notifier).setLocale('en');
    dispatcher.localesTestValue = [const Locale('zh', 'TW')];
    await tester.pumpAndSettle();
    expect(find.text('Read full content'), findsOneWidget);
    await container.read(settingsProvider.notifier).setLocale('zh');
    dispatcher.localesTestValue = [const Locale('en', 'GB')];
    await tester.pumpAndSettle();
    expect(find.text('阅读完整内容'), findsOneWidget);
    await container.read(settingsProvider.notifier).setLocale('system');
    await tester.pumpAndSettle();
    expect(find.text('Read full content'), findsOneWidget);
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
