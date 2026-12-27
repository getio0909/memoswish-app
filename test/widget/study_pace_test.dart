import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/domain/ports/audio_session.dart';
import 'package:memoswish/presentation/appearance/appearance_controller.dart';
import 'package:memoswish/presentation/feed/feed_screen.dart';
import 'package:memoswish/presentation/feed/widgets/study_tip.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/privacy/privacy_controller.dart';
import 'package:memoswish/presentation/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/appearance.dart';
import '../support/fakes.dart';

FeedPage _page(int count, StudyProgress progress) {
  final page = testPage(count);
  return FeedPage(
    sessionId: 'session',
    items: page.items,
    nextCursor: 'next',
    prefetch: page.prefetch,
    generatedAt: page.generatedAt,
    progress: progress,
  );
}

/// 保存设置要等一会儿，期间界面已经按新设置重建。
class _SlowStore extends MemorySessionStore {
  _SlowStore({super.session});

  @override
  Future<void> saveSettings(AppSettings settings) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    await super.saveSettings(settings);
  }
}

Future<(ProviderContainer, FakeFeedRepository)> _open(
  WidgetTester tester,
  List<FeedPage> pages, {
  AppSettings settings = const AppSettings(),
  String protocol = '2.43.0',
  bool slowSettings = false,
}) async {
  final clock = FakeClock();
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final players = FakePlayerFactory();
  final feed = FakeFeedRepository(pages);
  final session = Session(
    mode: ConnectionMode.selfHosted,
    baseUrl: 'https://learn.example',
    serverInfo: ServerInfo.fromJson({...loadFixture('server-info.json'), 'protocol_version': protocol}),
  );
  final store = slowSettings ? _SlowStore(session: session) : MemorySessionStore(session: session);
  await tester.runAsync(() => store.saveSettings(settings));
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        appearanceStoreProvider.overrideWithValue(testAppearanceStore(prefs)),
        sessionStoreProvider.overrideWithValue(store),
        clockProvider.overrideWithValue(clock),
        schedulerProvider.overrideWithValue(ManualScheduler(clock)),
        feedRepositoryProvider.overrideWithValue(feed),
        feedbackRepositoryProvider.overrideWithValue(FakeFeedbackRepository()),
        feedbackQueueStoreProvider.overrideWithValue(MemoryFeedbackQueueStore()),
        assetRepositoryProvider.overrideWithValue(FakeAssetRepository()),
        audioPlayerFactoryProvider.overrideWithValue(() => players.call),
        studyAccessProvider.overrideWithValue(StudyAccess.confirmed),
        audioSessionProvider.overrideWithValue(SilentAudioSession()),
        offlineStudyProvider.overrideWithValue(null),
      ],
      child: const MaterialApp(
        locale: Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: FeedScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (ProviderScope.containerOf(tester.element(find.byType(FeedScreen))), feed);
}

/// 重新取了几次首页；续页不算。
int _starts(FakeFeedRepository feed) => feed.requests.where((request) => request.cursor == null).length;

final _lastWeek = FakeClock().nowUtc().subtract(const Duration(days: 9));

void main() {
  test('only one tip shows and a refused pace stays quiet until the next long break', () {
    final now = DateTime.utc(2026, 12, 27, 12);
    StudyTip? tip({
      int reviews = 0,
      int fresh = 0,
      DateTime? last,
      bool guide = false,
      AppSettings settings = const AppSettings(),
    }) => chooseStudyTip(
      waiting: (reviews: reviews, fresh: fresh),
      lastReviewAt: last,
      settings: settings,
      guideWanted: guide,
      now: now,
    );
    expect(tip(reviews: 300, fresh: 300, guide: true), StudyTip.guide);
    expect(
      tip(reviews: 300, fresh: 300, guide: true, settings: const AppSettings(studyGuideSeen: true)),
      StudyTip.reviewPace,
    );
    expect(tip(reviews: paceOfferFrom - 1), isNull);
    expect(tip(reviews: 300, settings: const AppSettings(reviewsPerDay: 30)), isNull);
    expect(tip(fresh: 300), StudyTip.newPace);
    expect(tip(fresh: 300, settings: const AppSettings(newPaceAsked: true)), isNull);

    final refused = AppSettings(reviewPaceAskedAt: now.subtract(const Duration(days: 40)));
    // 拒绝之后一直在学，不再问；又离开一周以上才重新提议。
    expect(tip(reviews: 300, last: now.subtract(const Duration(days: 1)), settings: refused), isNull);
    expect(tip(reviews: 300, last: now.subtract(const Duration(days: 50)), settings: refused), isNull);
    expect(tip(reviews: 300, last: now.subtract(const Duration(days: 10)), settings: refused), StudyTip.reviewPace);
  });

  test('pace choices survive a restart and unusable values are ignored', () {
    final asked = DateTime.utc(2026, 12, 27, 12);
    final settings = AppSettings(reviewsPerDay: 50, studyGuideSeen: true, reviewPaceAskedAt: asked, newPaceAsked: true);
    final restored = AppSettings.fromJson(settings.toJson());
    expect(restored.reviewsPerDay, 50);
    expect(restored.studyGuideSeen, isTrue);
    expect(restored.reviewPaceAskedAt, asked);
    expect(restored.newPaceAsked, isTrue);
    expect(settings.copyWith(clearReviewsPerDay: true).reviewsPerDay, isNull);
    for (final value in [0, 1001, '30', 2.5]) {
      expect(AppSettings.fromJson({'reviews_per_day': value}).reviewsPerDay, isNull);
    }
    expect(AppSettings.fromJson({'review_pace_asked_at': 'soon'}).reviewPaceAskedAt, isNull);
  });

  testWidgets('a first learner sees how studying works until they dismiss it', (tester) async {
    final (container, _) = await _open(tester, [_page(5, const StudyProgress(due: 0, fresh: 3, practice: 0))]);
    expect(find.text('How studying works').hitTestable(), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('study-guide-done')).hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('How studying works'), findsNothing);
    expect(container.read(settingsProvider).studyGuideSeen, isTrue);
  });

  testWidgets('older servers and people who have reviewed before get no guide', (tester) async {
    await _open(tester, [_page(5, const StudyProgress(due: 0, fresh: 3, practice: 0))], protocol: '2.42.0');
    expect(find.text('How studying works'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await _open(tester, [_page(5, StudyProgress(due: 5, fresh: 3, practice: 0, lastReviewAt: _lastWeek))]);
    expect(find.text('How studying works'), findsNothing);
  });

  testWidgets('a backlog can be spread over days and today’s share can be extended', (tester) async {
    final waiting = StudyProgress(due: 295, fresh: 0, practice: 0, lastReviewAt: _lastWeek);
    final (container, feed) = await _open(tester, [
      _page(5, waiting),
      _page(0, waiting),
      _page(0, StudyProgress(due: 0, fresh: 0, practice: 9, later: 270, lastReviewAt: _lastWeek)),
      _page(5, StudyProgress(due: 25, fresh: 0, practice: 0, later: 240, lastReviewAt: _lastWeek)),
    ]);
    // 样例卡片都标成新卡，只有还没取到的算复习。
    expect(find.textContaining('295 cards are waiting').hitTestable(), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('review-pace-choose')).hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('Caught up in about 10 days'), findsOneWidget);
    await tester.tap(find.text('30 a day'));
    await tester.pumpAndSettle();
    expect(container.read(settingsProvider).reviewsPerDay, 30);
    expect(container.read(reviewLimitProvider), 30);
    expect(_starts(feed), 2);

    expect(find.text('Today’s reviews are done').hitTestable(), findsOneWidget);
    expect(find.text('270 more are waiting, about 9 days at this pace').hitTestable(), findsOneWidget);
    expect(find.text('Keep practicing'), findsNothing);
    await tester.tap(find.text('Study 30 more').hitTestable());
    await tester.pumpAndSettle();
    expect(container.read(reviewLimitProvider), 60);
    expect(_starts(feed), 3);
    expect(find.text('Today’s reviews are done'), findsNothing);
  });

  testWidgets('keeping every review for today closes the offer without loading again', (tester) async {
    final (container, feed) = await _open(tester, [
      _page(5, StudyProgress(due: 295, fresh: 0, practice: 0, lastReviewAt: _lastWeek)),
    ]);
    await tester.tap(find.byKey(const ValueKey('review-pace-choose')).hitTestable());
    await tester.pumpAndSettle();
    await tester.tap(find.text('All of them now'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('review-pace')), findsNothing);
    expect(container.read(settingsProvider).reviewsPerDay, isNull);
    expect(container.read(reviewLimitProvider), isNull);
    expect(_starts(feed), 1);
  });

  testWidgets('the chosen pace applies even when saving it takes a while', (tester) async {
    final waiting = StudyProgress(due: 295, fresh: 0, practice: 0, lastReviewAt: _lastWeek);
    final (container, feed) = await _open(tester, [
      _page(5, waiting),
      _page(0, waiting),
      _page(5, StudyProgress(due: 25, fresh: 0, practice: 0, later: 270, lastReviewAt: _lastWeek)),
    ], slowSettings: true);
    await tester.tap(find.byKey(const ValueKey('review-pace-choose')).hitTestable());
    await tester.pumpAndSettle();
    await tester.tap(find.text('30 a day'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(container.read(reviewLimitProvider), 30);
    expect(_starts(feed), 2);
  });

  testWidgets('asking for more than the server can cap lifts the cap', (tester) async {
    final (container, _) = await _open(tester, [
      _page(5, StudyProgress(due: 295, fresh: 0, practice: 0, lastReviewAt: _lastWeek)),
    ], settings: const AppSettings(reviewsPerDay: 200));
    final extra = container.read(extraReviewsProvider.notifier)..add(800);
    expect(container.read(reviewLimitProvider), 1000);
    extra.add(200);
    expect(container.read(reviewLimitProvider), isNull);
  });
}
