// 组件测试：用假仓储 + 假音频驱动信息流页面，验证刷卡、双击、埋点产出与上报；以及连接页单用户模式直连。

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/core/logging.dart';
import 'package:memoswish/data/ai/byo_ai_service.dart';
import 'package:memoswish/data/demo/demo_feed.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/domain/ports/audio_session.dart';
import 'package:memoswish/engine/lifecycle/feed_lifecycle.dart';
import 'package:memoswish/presentation/ai/ai_providers.dart';
import 'package:memoswish/presentation/appearance/appearance_controller.dart';
import 'package:memoswish/presentation/connect/connect_screen.dart';
import 'package:memoswish/presentation/feed/feed_controller.dart';
import 'package:memoswish/presentation/feed/feed_screen.dart';
import 'package:memoswish/presentation/feed/widgets/karaoke_text.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/l10n/localization.dart';
import 'package:memoswish/presentation/privacy/privacy_controller.dart';
import 'package:memoswish/presentation/providers.dart';
import 'package:memoswish/presentation/settings/settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/appearance.dart';
import '../support/card_finders.dart';
import '../support/fakes.dart';
import '../support/session_fakes.dart';

class _FakeAuthRepository implements AuthRepository {
  _FakeAuthRepository(this.info);

  final ServerInfo info;
  final List<String> probed = [];
  final List<RegisterRequest> registered = [];
  int refreshCalls = 0;

  @override
  Future<ServerInfo> fetchServerInfo(String baseUrl) async {
    probed.add(baseUrl);
    return info;
  }

  @override
  Future<AuthResponse> login(String baseUrl, LoginRequest request) async =>
      AuthResponse.fromJson(loadFixture('auth-response.json'));

  @override
  Future<AuthResponse> register(String baseUrl, RegisterRequest request) async {
    registered.add(request);
    return AuthResponse.fromJson(loadFixture('auth-response.json'));
  }

  @override
  Future<AuthResponse> refreshToken() async {
    refreshCalls++;
    return AuthResponse.fromJson(loadFixture('auth-response.json'));
  }

  @override
  Future<UserProfile> me() async => AuthResponse.fromJson(loadFixture('auth-response.json')).user;
}

final testZh = lookupAppLocalizations(const Locale('zh'));
String testError(Object error) => localizedError(lookupAppLocalizations(const Locale('zh')), error);

void main() {
  late SharedPreferences appearancePrefs;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    appearancePrefs = await SharedPreferences.getInstance();
  });
  Logger.minLevel = LogLevel.error;

  final serverInfo = ServerInfo.fromJson(loadFixture('server-info.json'));
  final session = Session(mode: ConnectionMode.selfHosted, baseUrl: 'http://127.0.0.1:8787', serverInfo: serverInfo);

  testWidgets('feed screen: swipe + double-tap produce an implicit feedback event that gets uploaded', (tester) async {
    final clock = FakeClock();
    final scheduler = ManualScheduler(clock);
    final players = FakePlayerFactory();
    final feedbackRepo = FakeFeedbackRepository();
    final queueStore = MemoryFeedbackQueueStore();
    final feedRepo = FakeFeedRepository([FeedPage.fromJson(loadFixture('feed-page.json'))]);
    var seq = 0;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(appearancePrefs),
          appearanceStoreProvider.overrideWithValue(testAppearanceStore(appearancePrefs)),
          sessionStoreProvider.overrideWithValue(MemorySessionStore(session: session)),
          clockProvider.overrideWithValue(clock),
          schedulerProvider.overrideWithValue(scheduler),
          eventIdGeneratorProvider.overrideWithValue(() => 'evt-${seq++}'),
          feedRepositoryProvider.overrideWithValue(feedRepo),
          feedbackRepositoryProvider.overrideWithValue(feedbackRepo),
          feedbackQueueStoreProvider.overrideWithValue(queueStore),
          assetRepositoryProvider.overrideWithValue(FakeAssetRepository()),
          offlineStudyProvider.overrideWithValue(null),
          audioPlayerFactoryProvider.overrideWithValue(() => players.call),
          studyAccessProvider.overrideWithValue(StudyAccess.confirmed),
          audioSessionProvider.overrideWithValue(SilentAudioSession()),
        ],
        child: const MaterialApp(home: FeedScreen()),
      ),
    );
    // 首帧后启动 → 拉取首页 → 预加载命中 → 开始播放
    await tester.pump();
    await tester.pump();
    await tester.pump();

    final container = ProviderScope.containerOf(tester.element(find.byType(FeedScreen)));
    var state = container.read(feedControllerProvider);
    expect(state.items, hasLength(2));
    expect(find.text('serendipity'), findsOneWidget);
    expect(state.lifecycle, isA<FeedPlaying>());
    expect(state.stats.hits, 1);
    expect(players.players['tts']!.isPlaying, isTrue);
    expect(players.players['bgm-a']!.isPlaying, isTrue);
    expect(state.speaking, isTrue);

    // 字幕：推进 TTS 位置，卡拉 OK 组件随之重建
    players.players['tts']!.emitPosition(const Duration(milliseconds: 1200));
    await tester.pump();
    expect(find.text('finding'), findsOneWidget);

    // 双击：爱心动效 + 标记 double_tapped
    final gesture = activeCardGesture(tester);
    await tester.tap(gesture);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tap(gesture);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byIcon(Icons.favorite), findsWidgets);
    await tester.pump(const Duration(seconds: 1));
    state = container.read(feedControllerProvider);
    expect(state.favorites, contains(0));

    // 停留 3 秒后上滑
    clock.advance(const Duration(seconds: 3));
    await tester.fling(find.byType(PageView), const Offset(0, -600), 2000);
    await tester.pumpAndSettle();

    state = container.read(feedControllerProvider);
    expect(state.currentIndex, 1);
    expect(state.lifecycle, isA<FeedPlaying>());
    expect(state.emittedFeedback, 1);
    expect(find.text('质能方程说了什么？'), findsOneWidget);
    expect(find.text('Albert Einstein · 1905'), findsOneWidget);
    expect(tester.widget<Math>(find.byType(Math)).parseError, isNull);
    expect(find.text(testZh.cardFormula), findsOneWidget);
    expect(find.text('field: physics'), findsOneWidget);

    // 轻点翻转到背面，验证全部 ContentBlock 变体正常渲染
    await tester.tap(activeCardGesture(tester));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    final back = find.byKey(const ValueKey('study-back'));
    final backScroll = find.descendant(of: back, matching: find.byType(Scrollable)).first;
    for (final label in ['质量与能量可以相互转化', '核裂变', '符号', 'Einstein at the blackboard', '— Albert Einstein', 'Wikipedia']) {
      final block = find.text(label);
      await tester.scrollUntilVisible(block, 160, scrollable: backScroll);
      await tester.pumpAndSettle();
      expect(block.hitTestable(), findsOneWidget);
    }
    expect(container.read(feedControllerProvider).currentIndex, 1);
    expect(container.read(feedControllerProvider).emittedFeedback, 1);

    final uploader = container.read(feedbackUploaderProvider);
    expect(uploader.pendingCount, 1);
    final event = uploader.pending.single.event;
    expect(event.cardId, '0192f3a0-0000-7000-8000-000000000001');
    expect(event.slot, 0);
    expect(event.doubleTapped, isTrue);
    expect(event.flipped, isFalse);
    expect(event.swipeDirection, SwipeDirection.next);
    expect(event.swipeVelocity, greaterThan(0));
    expect(event.dwellTimeMs, greaterThanOrEqualTo(3000));
    expect(event.eventId, 'evt-0');
    expect(queueStore.saved, hasLength(1));

    // App 切后台：立即上报
    container.read(feedControllerProvider.notifier).onAppPaused();
    await tester.pump();
    expect(feedbackRepo.batches, hasLength(1));
    expect(feedbackRepo.batches.single.sessionId, 'sess_0192f3a0');
    expect(feedbackRepo.batches.single.events.single.doubleTapped, isTrue);
    expect(uploader.pendingCount, 0);
    expect(container.read(feedControllerProvider).lifecycle, isA<FeedPaused>());
  });

  for (final (input, expected) in [
    ('192.168.1.5:8787/', 'http://192.168.1.5:8787'),
    ('Learn.Example.com/api/', 'https://learn.example.com/api'),
  ]) {
    testWidgets('connect screen: single-user server at $input connects without login', (tester) async {
      final auth = _FakeAuthRepository(serverInfo);
      final store = MemorySessionStore();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(appearancePrefs),
            appearanceStoreProvider.overrideWithValue(testAppearanceStore(appearancePrefs)),
            sessionStoreProvider.overrideWithValue(store),
            authRepositoryProvider.overrideWithValue(auth),
            apiFactoryProvider.overrideWithValue(
              (url, {accessToken, mode = ConnectionMode.selfHosted}) =>
                  SessionApi(SessionNetwork(), baseUrl: url, accessToken: accessToken, mode: mode),
            ),
          ],
          child: const MaterialApp(home: ConnectScreen()),
        ),
      );
      await tester.enterText(find.byKey(const ValueKey('server-url-field')), input);
      await tester.tap(find.byKey(const ValueKey('connect-button')));
      await tester.pump();

      expect(auth.probed, [expected]);
      final container = ProviderScope.containerOf(tester.element(find.byType(ConnectScreen)));
      expect(container.read(sessionProvider), isNull);
      expect(find.byKey(const ValueKey('privacy-policy-link')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('start-learning-button')));
      await tester.pumpAndSettle();
      final s = container.read(sessionProvider);
      expect(s, isNotNull);
      expect(s!.baseUrl, expected);
      expect(s.accessToken, isNull);
      expect(store.lastServerUrl(), expected);
    });
  }

  testWidgets('feed screen: AI deep explain drawer, deck switcher, stats sheet, surprise banner & debug HUD', (
    tester,
  ) async {
    final clock = FakeClock();
    final scheduler = ManualScheduler(clock);
    final players = FakePlayerFactory();
    final demoPage = FeedPage.fromJson({
      ...buildDemoFeedPage(language: 'zh').toJson(),
      'items': [
        for (final item in buildDemoFeedPage(language: 'zh').items)
          {...item.toJson(), if (item.card.id == 'demo-chinese-idiom') 'reason': 'surprise'},
      ],
    });
    final manyDecks = [
      ...demoDecksIn('zh'),
      for (var i = 0; i < 60; i++)
        Deck(id: 'extra-$i', title: 'Extra $i', language: 'en', cardCount: 1, createdAt: DateTime.utc(2026)),
    ];
    final feedRepo = FakeFeedRepository([demoPage, demoPage], decks: manyDecks);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(appearancePrefs),
          appearanceStoreProvider.overrideWithValue(testAppearanceStore(appearancePrefs)),
          sessionStoreProvider.overrideWithValue(MemorySessionStore(session: session)),
          clockProvider.overrideWithValue(clock),
          schedulerProvider.overrideWithValue(scheduler),
          feedRepositoryProvider.overrideWithValue(feedRepo),
          serverAiConsentProvider.overrideWith((ref) async => true),
          byoAiSettingsProvider.overrideWith((ref) async => const ByoAiSettings()),
          feedbackRepositoryProvider.overrideWithValue(FakeFeedbackRepository()),
          feedbackQueueStoreProvider.overrideWithValue(MemoryFeedbackQueueStore()),
          assetRepositoryProvider.overrideWithValue(FakeAssetRepository()),
          audioPlayerFactoryProvider.overrideWithValue(() => players.call),
          studyAccessProvider.overrideWithValue(StudyAccess.confirmed),
          audioSessionProvider.overrideWithValue(SilentAudioSession()),
        ],
        child: const MaterialApp(home: FeedScreen()),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump();

    // 1. 切换开启实时调试 HUD，验证指标面板渲染
    expect(find.byKey(const ValueKey('debug-hud-overlay')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('feed-overflow')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('debug-hud-button')));
    await tester.pump();
    expect(find.byKey(const ValueKey('debug-hud-overlay')), findsOneWidget);
    expect(find.textContaining('状态 '), findsOneWidget);
    expect(find.textContaining('待上报 '), findsOneWidget);

    // 长按呼出要点整理，验证摘要、类比和自定义追问。
    await tester.longPress(activeCardGesture(tester));
    await tester.pumpAndSettle();
    expect(find.text(testZh.keyPointsTitle), findsOneWidget);
    expect(find.text(testZh.privacyHeuristic), findsOneWidget);
    expect(find.text(testZh.deepExplainTitle), findsNothing);
    expect(find.text('builtin-heuristic'), findsNothing);
    expect(find.text(testZh.explainSummary), findsOneWidget);
    expect(find.text(testZh.explainAnalogy), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('explain-question-field')));
    await tester.enterText(find.byKey(const ValueKey('explain-question-field')), '如何造句？');
    await tester.ensureVisible(find.byKey(const ValueKey('explain-send-button')));
    await tester.tap(find.byKey(const ValueKey('explain-send-button')));
    await tester.pumpAndSettle();
    expect(find.textContaining('针对「如何造句？」'), findsOneWidget);
    expect(feedRepo.explainRequests.last.question, '如何造句？');
    Navigator.of(tester.element(find.byType(FeedScreen))).pop();
    await tester.pumpAndSettle();

    // 3. 打开学习统计与重点记忆库抽屉，验证统计卡片与收藏列表
    await tester.tap(find.byKey(const ValueKey('stats-starred-button')));
    await tester.pumpAndSettle();
    expect(find.text(testZh.learningStatsTitle), findsOneWidget);
    expect(find.text(testZh.statsTotalCards), findsOneWidget);
    expect(find.text('85%'), findsOneWidget);
    Navigator.of(tester.element(find.byType(FeedScreen))).pop();
    await tester.pumpAndSettle();

    // 4. 选择卡组过滤：筛选到成语卡组（对应 surprise 惊喜卡），验证惊喜横幅渲染
    await tester.tap(find.byKey(const ValueKey('deck-filter-button')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('deck-option-deck-zh-idiom')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('deck-option-deck-zh-idiom')));
    await tester.pumpAndSettle();

    expect(feedRepo.requests.last.deckId, 'deck-zh-idiom');
    expect(find.text('庖丁解牛'), findsOneWidget);
    expect(find.text(testZh.surpriseBanner), findsOneWidget);

    // 5. 打开选择器后可以只用键盘：方向键移动，回车选中，输入后回车取第一个匹配
    Future<void> openPicker() async {
      await tester.tap(find.byKey(const ValueKey('deck-filter-button')));
      await tester.pumpAndSettle();
      await tester.showKeyboard(find.byType(TextField));
    }

    await openPicker();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(feedRepo.requests.last.deckId, isNull);

    await openPicker();
    await tester.enterText(find.byType(TextField), '成语');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('deck-option-all')), findsNothing);
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(feedRepo.requests.last.deckId, 'deck-zh-idiom');

    // 向上绕到还没构建的最后一项时滚动过去，选中前能看到它
    await openPicker();
    final last = find.byKey(const ValueKey('deck-option-extra-59'));
    expect(last, findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(last.hitTestable(), findsOneWidget);
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(feedRepo.requests.last.deckId, 'extra-59');
  });

  testWidgets('connect screen: multi-tenant server supports switching to registration mode', (tester) async {
    const multiInfo = ServerInfo(
      name: 'memoswishd',
      version: '0.5.0',
      protocolVersion: '2.0.0',
      mode: DeploymentMode.multiTenant,
      features: [],
      registrationOpen: true,
      ttsEngines: ['placeholder'],
    );
    final auth = _FakeAuthRepository(multiInfo);
    final store = MemorySessionStore();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(appearancePrefs),
          appearanceStoreProvider.overrideWithValue(testAppearanceStore(appearancePrefs)),
          sessionStoreProvider.overrideWithValue(store),
          authRepositoryProvider.overrideWithValue(auth),
        ],
        child: const MaterialApp(home: ConnectScreen()),
      ),
    );
    await tester.enterText(find.byKey(const ValueKey('server-url-field')), 'https://example.com');
    await tester.tap(find.byKey(const ValueKey('connect-button')));
    await tester.pump();

    // 切换到注册模式并填写注册表单
    await tester.tap(find.byKey(const ValueKey('toggle-register-button')));
    await tester.pump();
    await tester.enterText(find.byKey(const ValueKey('email-field')), 'learner@example.com');
    await tester.enterText(find.byKey(const ValueKey('password-field')), 'secret123');
    await tester.enterText(find.byKey(const ValueKey('display-name-field')), 'Alice');
    await tester.ensureVisible(find.byKey(const ValueKey('auth-submit-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('auth-submit-button')));
    await tester.pump();

    expect(auth.registered, hasLength(1));
    expect(auth.registered.single.email, 'learner@example.com');
    expect(auth.registered.single.displayName, 'Alice');
    expect(auth.registered.single.tenantName, isNull);
    final container = ProviderScope.containerOf(tester.element(find.byType(ConnectScreen)));
    expect(container.read(sessionProvider)?.accessToken, isNotNull);
  });

  test('testZh.describeError maps quota_exceeded (429) to user-friendly quota notice', () {
    const err = ApiException(statusCode: 429, code: 'quota_exceeded', message: 'Daily TTS limit reached');
    expect(testError(err), '配额已达上限，请在设置中查看套餐用量或升级');
  });

  testWidgets('feed screen: content changed on another page is fetched again on return', (tester) async {
    final clock = FakeClock();
    final page = FeedPage.fromJson({...loadFixture('feed-page.json'), 'progress': null});
    final feedRepo = FakeFeedRepository(List.filled(6, page));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(appearancePrefs),
          appearanceStoreProvider.overrideWithValue(testAppearanceStore(appearancePrefs)),
          sessionStoreProvider.overrideWithValue(MemorySessionStore(session: session)),
          clockProvider.overrideWithValue(clock),
          schedulerProvider.overrideWithValue(ManualScheduler(clock)),
          feedRepositoryProvider.overrideWithValue(feedRepo),
          feedbackRepositoryProvider.overrideWithValue(FakeFeedbackRepository()),
          feedbackQueueStoreProvider.overrideWithValue(MemoryFeedbackQueueStore()),
          assetRepositoryProvider.overrideWithValue(FakeAssetRepository()),
          offlineStudyProvider.overrideWithValue(null),
          audioPlayerFactoryProvider.overrideWithValue(() => FakePlayerFactory().call),
          studyAccessProvider.overrideWithValue(StudyAccess.confirmed),
          audioSessionProvider.overrideWithValue(SilentAudioSession()),
        ],
        child: const MaterialApp(home: FeedScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('serendipity'), findsOneWidget);
    final container = ProviderScope.containerOf(tester.element(find.byType(FeedScreen)));
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    unawaited(navigator.push(MaterialPageRoute<void>(builder: (_) => const Scaffold())));
    await tester.pumpAndSettle();
    // 恢复备份等操作会换掉本机的学习快照，学习页随之清空。
    container.invalidate(feedControllerProvider);
    await tester.pumpAndSettle();
    expect(container.read(feedControllerProvider).lifecycle, isA<FeedIdle>());
    navigator.pop();
    await tester.pumpAndSettle();
    expect(container.read(feedControllerProvider).lifecycle, isNot(isA<FeedIdle>()));
    expect(find.text('serendipity'), findsOneWidget);
  });

  testWidgets('feed screen: cards fetched again behind another tab stay silent until Study is opened', (tester) async {
    final clock = FakeClock();
    final players = FakePlayerFactory();
    final page = FeedPage.fromJson({...loadFixture('feed-page.json'), 'progress': null});
    final feedRepo = FakeFeedRepository(List.filled(6, page));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(appearancePrefs),
          appearanceStoreProvider.overrideWithValue(testAppearanceStore(appearancePrefs)),
          sessionStoreProvider.overrideWithValue(MemorySessionStore(session: session)),
          clockProvider.overrideWithValue(clock),
          schedulerProvider.overrideWithValue(ManualScheduler(clock)),
          feedRepositoryProvider.overrideWithValue(feedRepo),
          feedbackRepositoryProvider.overrideWithValue(FakeFeedbackRepository()),
          feedbackQueueStoreProvider.overrideWithValue(MemoryFeedbackQueueStore()),
          assetRepositoryProvider.overrideWithValue(FakeAssetRepository()),
          offlineStudyProvider.overrideWithValue(null),
          audioPlayerFactoryProvider.overrideWithValue(() => players.call),
          studyAccessProvider.overrideWithValue(StudyAccess.confirmed),
          audioSessionProvider.overrideWithValue(SilentAudioSession()),
        ],
        child: const MaterialApp(home: FeedScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('serendipity'), findsOneWidget);
    final container = ProviderScope.containerOf(tester.element(find.byType(FeedScreen)));
    bool playing() => players.players.values.any((player) => player.isPlaying);
    expect(playing(), isTrue);
    await tester.tap(find.text(testZh.navProfile));
    await tester.pumpAndSettle();
    expect(playing(), isFalse);
    container.invalidate(feedControllerProvider);
    await tester.pumpAndSettle();
    expect(container.read(feedControllerProvider).items, isNotEmpty);
    expect(playing(), isFalse);
    await tester.tap(find.text(testZh.navStudy));
    await tester.pumpAndSettle();
    expect(playing(), isTrue);
  });

  testWidgets('feed screen: Alt paging enters and leaves the end card before reload', (tester) async {
    final clock = FakeClock();
    final scheduler = ManualScheduler(clock);
    final players = FakePlayerFactory();
    final page = FeedPage.fromJson({...loadFixture('feed-page.json'), 'progress': null});
    final emptyPage = FeedPage(
      sessionId: page.sessionId,
      items: const [],
      nextCursor: page.nextCursor,
      prefetch: page.prefetch,
      generatedAt: page.generatedAt,
    );
    final feedRepo = FakeFeedRepository([page, emptyPage, page]);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(appearancePrefs),
          appearanceStoreProvider.overrideWithValue(testAppearanceStore(appearancePrefs)),
          sessionStoreProvider.overrideWithValue(MemorySessionStore(session: session)),
          clockProvider.overrideWithValue(clock),
          schedulerProvider.overrideWithValue(scheduler),
          feedRepositoryProvider.overrideWithValue(feedRepo),
          feedbackRepositoryProvider.overrideWithValue(FakeFeedbackRepository()),
          feedbackQueueStoreProvider.overrideWithValue(MemoryFeedbackQueueStore()),
          assetRepositoryProvider.overrideWithValue(FakeAssetRepository()),
          audioPlayerFactoryProvider.overrideWithValue(() => players.call),
          studyAccessProvider.overrideWithValue(StudyAccess.confirmed),
          audioSessionProvider.overrideWithValue(SilentAudioSession()),
        ],
        child: const MaterialApp(home: FeedScreen()),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump();

    // 在首张卡片时，即使后续页为空，未到末尾也不展示重新洗牌胶囊
    expect(find.byKey(const ValueKey('reshuffle-feed-button')), findsNothing);

    final container = ProviderScope.containerOf(tester.element(find.byType(FeedScreen)));
    final pages = tester.widget<PageView>(find.byType(PageView)).controller!;
    final reload = find.byKey(const ValueKey('reshuffle-feed-button')).hitTestable();
    Future<void> pageWithAlt(LogicalKeyboardKey arrow, int expectedIndex) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyEvent(arrow);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      await tester.pumpAndSettle();
      expect(pages.page, expectedIndex);
      expect(container.read(feedControllerProvider).currentIndex, expectedIndex);
    }

    await pageWithAlt(LogicalKeyboardKey.arrowDown, 1);
    expect(reload, findsNothing);
    await pageWithAlt(LogicalKeyboardKey.arrowDown, 2);
    expect(reload, findsOneWidget);
    await pageWithAlt(LogicalKeyboardKey.arrowUp, 1);
    expect(reload, findsNothing);
    await pageWithAlt(LogicalKeyboardKey.arrowDown, 2);
    await tester.tap(reload);
    await tester.pumpAndSettle();
    expect(container.read(feedControllerProvider).currentIndex, 0);
  });

  testWidgets('settings screen: offers three language preferences and multi-tenant token refresh', (tester) async {
    const multiInfo = ServerInfo(
      name: 'memoswishd',
      version: '0.5.0',
      protocolVersion: '2.0.0',
      mode: DeploymentMode.multiTenant,
      features: ['commercial-saas'],
      registrationOpen: true,
      ttsEngines: ['placeholder'],
    );
    final authResp = AuthResponse.fromJson(loadFixture('auth-response.json'));
    final multiSession = Session(
      mode: ConnectionMode.selfHosted,
      baseUrl: 'http://127.0.0.1:8787',
      serverInfo: multiInfo,
      accessToken: 'initial_token',
      expiresAt: DateTime.utc(2026, 12, 31),
      user: authResp.user,
    );
    final auth = _FakeAuthRepository(multiInfo);
    final store = MemorySessionStore(session: multiSession);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(appearancePrefs),
          appearanceStoreProvider.overrideWithValue(testAppearanceStore(appearancePrefs)),
          sessionStoreProvider.overrideWithValue(store),
          authRepositoryProvider.overrideWithValue(auth),
          feedRepositoryProvider.overrideWithValue(FakeFeedRepository([buildDemoFeedPage()])),
          feedbackRepositoryProvider.overrideWithValue(FakeFeedbackRepository()),
          feedbackQueueStoreProvider.overrideWithValue(MemoryFeedbackQueueStore()),
          assetRepositoryProvider.overrideWithValue(FakeAssetRepository()),
          audioPlayerFactoryProvider.overrideWithValue(() => FakePlayerFactory().call),
          studyAccessProvider.overrideWithValue(StudyAccess.confirmed),
          audioSessionProvider.overrideWithValue(SilentAudioSession()),
        ],
        child: Consumer(
          builder: (context, ref, _) => MaterialApp(
            locale: resolveAppLocale(ref.watch(settingsProvider).locale),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: const SettingsScreen(),
          ),
        ),
      ),
    );
    await tester.pump();

    final language = find.byKey(const ValueKey('interface-language'));
    await tester.scrollUntilVisible(language, 200);
    expect(find.text('中文'), findsOneWidget);
    expect(find.text('界面语言'), findsOneWidget);

    await tester.ensureVisible(language);
    await tester.pumpAndSettle();
    await tester.tap(language);
    await tester.pumpAndSettle();
    expect(find.text(testZh.themeSystem).hitTestable(), findsOneWidget);
    await tester.tap(find.text('English').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('English'), findsOneWidget);
    expect(find.text('Language'), findsOneWidget);
    expect(store.settings.locale, 'en');

    // 手动刷新访问令牌位于折叠的“高级”中：展开后点击，验证会话令牌更新
    final advanced = find.text(lookupAppLocalizations(const Locale('en')).settingsAdvanced);
    await tester.scrollUntilVisible(advanced, 200);
    await tester.tap(advanced);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(const ValueKey('refresh-token-button')), 200);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('refresh-token-button')));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await Future<void>.delayed(Duration.zero);
    });
    await tester.pumpAndSettle();
    expect(auth.refreshCalls, 1);
    expect(store.session?.accessToken, authResp.accessToken);
  });

  testWidgets(
    'KaraokeSubtitle: exposes stable non-live semantics and skips scale bounce when animations are disabled',
    (tester) async {
      final track = TtsTrack(
        audio: testAsset('tts-sha'),
        text: 'hello world',
        language: 'en-US',
        voice: 'default',
        engine: 'placeholder',
        durationMs: 1000,
        words: const [
          WordTimestamp(text: 'hello', startMs: 0, endMs: 500, charStart: 0, charEnd: 5),
          WordTimestamp(text: 'world', startMs: 500, endMs: 1000, charStart: 6, charEnd: 11),
        ],
      );
      final pos = StreamController<Duration>.broadcast(sync: true);
      addTearDown(pos.close);

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: MaterialApp(
            home: Scaffold(
              body: KaraokeSubtitle(
                track: track,
                accent: Colors.redAccent,
                positionStream: pos.stream,
                initialPosition: const Duration(milliseconds: 100),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      final semanticsFinder = find.descendant(
        of: find.byType(KaraokeSubtitle),
        matching: find.byWidgetPredicate(
          (w) =>
              w is Semantics &&
              w.properties.label == 'hello world' &&
              !(w.properties.liveRegion ?? false) &&
              w.excludeSemantics,
        ),
      );
      expect(semanticsFinder, findsOneWidget);

      // 开启减少动态效果时，当前高亮词不触发 1.22x 放大弹跳（scale 保持 1.0）
      final firstScale = tester.widget<AnimatedScale>(
        find.descendant(of: find.byKey(const ValueKey('karaoke-word-0')), matching: find.byType(AnimatedScale)),
      );
      expect(firstScale.scale, 1.0);
    },
  );
}
