import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/data/demo/demo_feed.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/domain/ports/audio_session.dart';
import 'package:memoswish/domain/ports/study_reminder.dart';
import 'package:memoswish/presentation/appearance/appearance_controller.dart';
import 'package:memoswish/presentation/feed/feed_controller.dart';
import 'package:memoswish/presentation/feed/feed_screen.dart';
import 'package:memoswish/presentation/feed/widgets/card_view.dart';
import 'package:memoswish/presentation/feed/widgets/feed_end_card.dart';
import 'package:memoswish/presentation/feed/widgets/feed_header.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/layout/paper.dart';
import 'package:memoswish/presentation/layout/reading_layout.dart';
import 'package:memoswish/presentation/privacy/privacy_controller.dart';
import 'package:memoswish/presentation/providers.dart';
import 'package:memoswish/presentation/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/appearance.dart';
import '../support/fakes.dart';

final _clock = FakeClock();

/// 与服务端 2.39 相同：每页都带剩余数量，学完返回空页。
FeedPage _page(int count, {int firstSlot = 0, int due = 0, int fresh = 0, int practice = 0, DateTime? nextDueAt}) {
  final page = testPage(count, firstSlot: firstSlot);
  return FeedPage(
    sessionId: 'session',
    items: page.items,
    nextCursor: 'next',
    prefetch: page.prefetch,
    generatedAt: page.generatedAt,
    progress: StudyProgress(due: due, fresh: fresh, practice: practice, nextDueAt: nextDueAt),
  );
}

/// 续页在放行前一直不返回。
class _SlowFeed extends FakeFeedRepository {
  _SlowFeed(super.pages);

  final gate = Completer<void>();

  @override
  Future<RepositoryResult<FeedPage>> fetchPage({
    String? sessionId,
    String? cursor,
    String? requestId,
    int? limit,
    String? deckId,
  }) async {
    if (cursor != null) await gate.future;
    return super.fetchPage(sessionId: sessionId, cursor: cursor, requestId: requestId, limit: limit, deckId: deckId);
  }
}

Future<(ProviderContainer, FakeFeedbackRepository)> _open(
  WidgetTester tester,
  FakeFeedRepository feed, {
  StudyReminder? reminder,
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final players = FakePlayerFactory();
  final feedback = FakeFeedbackRepository();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        studyReminderProvider.overrideWithValue(reminder),
        appearanceStoreProvider.overrideWithValue(testAppearanceStore(prefs)),
        sessionStoreProvider.overrideWithValue(MemorySessionStore()),
        clockProvider.overrideWithValue(_clock),
        schedulerProvider.overrideWithValue(ManualScheduler(_clock)),
        feedRepositoryProvider.overrideWithValue(feed),
        feedbackRepositoryProvider.overrideWithValue(feedback),
        feedbackQueueStoreProvider.overrideWithValue(MemoryFeedbackQueueStore()),
        assetRepositoryProvider.overrideWithValue(FakeAssetRepository()),
        audioPlayerFactoryProvider.overrideWithValue(() => players.call),
        studyAccessProvider.overrideWithValue(StudyAccess.confirmed),
        audioSessionProvider.overrideWithValue(SilentAudioSession()),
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
  return (ProviderScope.containerOf(tester.element(find.byType(FeedScreen))), feedback);
}

Future<void> _swipe(WidgetTester tester) async {
  _clock.advance(const Duration(seconds: 3));
  await tester.fling(find.byType(PageView), const Offset(0, -500), 1800);
  await tester.pumpAndSettle();
}

Future<void> _swipeBack(WidgetTester tester) async {
  _clock.advance(const Duration(seconds: 3));
  await tester.fling(find.byType(PageView), const Offset(0, 500), 1800);
  await tester.pumpAndSettle();
}

Widget _card(StudyFinished finished) => Builder(
  builder: (context) => DeskCard(title: finished.title(context), children: finished.rows(context)),
);

/// 不论选了哪个卡组，都按顺序给出预设的页，并保留学习进度。
class _AnyDeckFeed extends FakeFeedRepository {
  _AnyDeckFeed(super.pages);

  @override
  Future<RepositoryResult<FeedPage>> fetchPage({
    String? sessionId,
    String? cursor,
    String? requestId,
    int? limit,
    String? deckId,
  }) => super.fetchPage(sessionId: sessionId, cursor: cursor, requestId: requestId, limit: limit);
}

class _Quiet implements StudyReminder {
  final until = <DateTime?>[];
  @override
  Future<void> quietUntil(DateTime? until) async => this.until.add(until);
  @override
  Future<void> studied() async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

void main() {
  testWidgets('the reminder stays quiet from the last answer until the next card is due', (tester) async {
    final due = _clock.nowUtc().add(const Duration(days: 2));
    final reminder = _Quiet();
    await _open(
      tester,
      FakeFeedRepository([_page(1), _page(0, nextDueAt: due), _page(0, nextDueAt: due)]),
      reminder: reminder,
    );
    expect(reminder.until.nonNulls, isEmpty);
    await _swipe(tester);
    expect(reminder.until.last, due);
  });

  testWidgets('with no cards at all the reminder stays quiet until a deck has some', (tester) async {
    final reminder = _Quiet();
    final feed = _AnyDeckFeed([_page(0), _page(2)]);
    final (container, _) = await _open(tester, feed, reminder: reminder);
    expect(reminder.until.last!.isAfter(_clock.nowUtc().add(const Duration(days: 3650))), isTrue);
    // 加入卡组后直接打开它，不必回到全部卡组。
    container.read(feedControllerProvider.notifier).selectDeck('new-deck');
    await tester.pumpAndSettle();
    expect(reminder.until.last, isNull);
  });

  testWidgets('finishing one deck does not quiet the reminder for the others', (tester) async {
    final due = _clock.nowUtc().add(const Duration(days: 2));
    final reminder = _Quiet();
    final (container, _) = await _open(
      tester,
      _AnyDeckFeed([_page(2, due: 5), _page(0, nextDueAt: due), _page(0, nextDueAt: due)]),
      reminder: reminder,
    );
    container.read(feedControllerProvider.notifier).selectDeck('small-deck');
    await tester.pumpAndSettle();
    expect(reminder.until.nonNulls, isEmpty);
  });

  testWidgets('the demo speaks the app’s language and ends with a way out', (tester) async {
    for (final language in ['en', 'zh']) {
      final cards = demoCardsIn(language);
      expect(cards.map((card) => card.deckId).toSet(), demoDecksIn(language).map((deck) => deck.id).toSet());
      // 正面只有问题，也不显示原始属性。
      expect(cards.every((card) => card.attributes.isEmpty && card.tags.isEmpty), isTrue);
      final chinese = RegExp('[一-鿿]');
      final text = [for (final card in cards) card.toJson()].toString();
      expect(chinese.hasMatch(text), language == 'zh');
    }
    expect(demoCardsIn('fr'), demoCardsIn('en'));
    var left = 0, again = 0;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Material(
          child: FeedEndCard(onRefresh: () => again++, onPrevious: () {}, onLeaveDemo: () => left++),
        ),
      ),
    );
    expect(find.text('That’s the end of the demo'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Leave the demo'));
    await tester.tap(find.text('Start again'));
    expect((left, again), (1, 1));
  });

  testWidgets('a session asks once more after the last answers, then says it is done', (tester) async {
    final due = _clock.nowUtc().add(const Duration(days: 2));
    final feed = FakeFeedRepository([
      _page(2),
      _page(0),
      _page(1, firstSlot: 2),
      _page(0),
      _page(0, practice: 3, nextDueAt: due),
    ]);
    feed.practicePages = [_page(1)];
    final (container, feedback) = await _open(tester, feed);
    await _swipe(tester);
    await _swipe(tester);
    // 走到末尾时先上传答案，再取回刚才没记住的卡片。
    expect(find.text('All done for now'), findsNothing);
    expect(find.byType(LearnCardView), findsWidgets);
    expect(container.read(feedControllerProvider).entries, hasLength(3));
    expect(feedback.batches.expand((batch) => batch.events), hasLength(2));

    await _swipe(tester);
    expect(feed.requests, hasLength(5));
    expect(find.text('All done for now').hitTestable(), findsOneWidget);
    expect(find.textContaining('Next cards: ').hitTestable(), findsOneWidget);
    expect(container.read(feedControllerProvider).emittedFeedback, 3);

    await tester.tap(find.text('Keep practicing').hitTestable());
    await tester.pumpAndSettle();
    expect(container.read(feedControllerProvider).source, FeedSource.practice);
    expect(feed.practiceRequests.first.cursor, isNull);
    await _swipe(tester);
    expect(find.text('You’ve practiced every card').hitTestable(), findsOneWidget);
    await tester.tap(find.text('Back to study').hitTestable());
    await tester.pumpAndSettle();
    expect(container.read(feedControllerProvider).source, FeedSource.study);
  });

  testWidgets('opening the app with nothing due explains when to come back', (tester) async {
    final due = _clock.nowUtc().add(const Duration(hours: 30));
    final feed = FakeFeedRepository([_page(0, practice: 2, nextDueAt: due)]);
    await _open(tester, feed);
    expect(find.text('All done for now'), findsOneWidget);
    expect(find.textContaining('Next cards: '), findsOneWidget);
    expect(find.text('Keep practicing'), findsOneWidget);
    expect(find.textContaining('No cards to study yet'), findsNothing);
  });

  testWidgets('the title names the deck, counts what is left today and opens the picker', (tester) async {
    final feed = FakeFeedRepository([_page(2, due: 5, fresh: 3), _page(0, due: 5, fresh: 3)]);
    await _open(tester, feed);
    final title = find.byKey(const ValueKey('deck-filter-button'));
    expect(find.text('10 cards left to study').hitTestable(), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('All decks\n10 cards left to study')), findsOneWidget);
    await _swipe(tester);
    expect(find.text('9 cards left to study').hitTestable(), findsOneWidget);

    // 名称右边的空白也能点。
    await tester.tapAt(tester.getRect(title).centerRight - const Offset(12, 0));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('deck-picker')), findsOneWidget);
  });

  testWidgets('the deck name stays put while the count comes and goes', (tester) async {
    Future<Rect> name({int? left, double scale = 1}) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildMemoswishTheme(brightness: Brightness.light),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: MediaQuery(
            data: MediaQueryData(size: const Size(360, 800), textScaler: TextScaler.linear(scale)),
            child: Builder(
              builder: (context) => Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: 360,
                  height: FeedHeader.heightOf(context),
                  child: FeedHeader(deck: 'Spanish', left: left, selectDeck: () {}, stats: () {}, menu: const []),
                ),
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      return tester.getRect(find.text('Spanish'));
    }

    for (final scale in [1.0, 1.15, 1.3, 2.0]) {
      expect(await name(scale: scale), await name(left: 12, scale: scale));
    }
    // 与其他标签页的标题同一条左边线。
    expect((await name()).left, ReadingLayout.faceInset);
  });

  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('the finished message shows today’s real result in $locale at large text', (tester) async {
      final s = lookupAppLocalizations(locale);
      await tester.pumpWidget(
        MaterialApp(
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: Scaffold(
            body: _card(
              StudyFinished(
                progress: const StudyProgress(due: 0, fresh: 0, practice: 4),
                practised: false,
                now: _clock.nowUtc(),
                today: (reviews: 24, streakDays: 5),
              ),
            ),
          ),
        ),
      );
      final result = find.byKey(const ValueKey('study-today'));
      expect(tester.widget<Text>(result).data, '${s.studyTodayReviews(24)} · ${s.activityStreak(5)}');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a list whose new cards all wait until tomorrow is not treated as empty', (tester) async {
    final due = _clock.nowUtc().add(const Duration(hours: 16));
    await _open(tester, FakeFeedRepository([_page(0, nextDueAt: due)]));
    expect(find.text('All done for now'), findsOneWidget);
    expect(find.textContaining('Next cards: '), findsOneWidget);
    expect(find.text('Keep practicing'), findsNothing);
  });

  testWidgets('answers that fail to upload keep the session open until a retry succeeds', (tester) async {
    final feed = FakeFeedRepository([_page(1), _page(0), _page(1, firstSlot: 1), _page(0), _page(0, practice: 2)]);
    final (container, feedback) = await _open(tester, feed);
    feedback.failuresRemaining = 1;
    await _swipe(tester);
    expect(find.text('All done for now'), findsNothing);
    expect(feed.requests, hasLength(2));
    await tester.tap(find.byKey(const ValueKey('reshuffle-feed-button')).hitTestable());
    await tester.pumpAndSettle();
    // 重试成功后，刚才没记住的卡片仍会回来。
    expect(feedback.batches.expand((batch) => batch.events), hasLength(1));
    expect(container.read(feedControllerProvider).entries, hasLength(2));
    await _swipe(tester);
    expect(find.text('All done for now').hitTestable(), findsOneWidget);
  });

  testWidgets('looking back at a card does not count as another review', (tester) async {
    final (container, feedback) = await _open(tester, FakeFeedRepository([_page(3), _page(0), _page(0)]));
    final controller = container.read(feedControllerProvider.notifier);
    int answers() => container.read(feedControllerProvider).emittedFeedback;

    controller.onFlipped(0, toBack: true);
    await _swipe(tester);
    expect(answers(), 1);
    // 没看答案就往回翻，这张卡片还没有作答。
    await _swipeBack(tester);
    expect(answers(), 1);
    // 再看一遍答案也只算一次复习。
    controller.onFlipped(0, toBack: true);
    await _swipe(tester);
    expect(answers(), 1);

    // 回去改记「没记住」仍然生效。
    await _swipeBack(tester);
    expect(controller.onRecallFailed(0, true), isTrue);
    await _swipe(tester);
    expect(answers(), 2);
    await _swipe(tester);
    expect(answers(), 3);
    await _swipe(tester);
    final events = feedback.batches.expand((batch) => batch.events).toList();
    expect(events.map((event) => event.slot), [0, 0, 1, 2]);
    expect(events.map((event) => event.recallFailed), [false, true, false, false]);
  });

  for (final seen in [false, true]) {
    testWidgets('leaving a card is not a review, with the answer ${seen ? 'seen' : 'unseen'}', (tester) async {
      final (container, _) = await _open(tester, FakeFeedRepository([_page(3)]));
      final controller = container.read(feedControllerProvider.notifier);
      if (seen) controller.onFlipped(0, toBack: true);
      _clock.advance(const Duration(seconds: 3));
      controller.browseCommunity();
      await tester.pumpAndSettle();
      expect(container.read(feedControllerProvider).emittedFeedback, 0);
    });
  }

  testWidgets('a next review at the start of a study day names the day only', (tester) async {
    final now = DateTime(2026, 11, 7, 20);
    Future<void> show(DateTime due) => tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: _card(
            StudyFinished(
              progress: StudyProgress(due: 0, fresh: 0, practice: 0, nextDueAt: due.toUtc()),
              practised: false,
              now: now.toUtc(),
            ),
          ),
        ),
      ),
    );
    await show(DateTime(2026, 11, 8, 4));
    expect(find.text('Next cards: tomorrow'), findsOneWidget);
    await show(DateTime(2026, 11, 10, 4));
    expect(find.text('Next cards: Tue, Nov 10'), findsOneWidget);
    await show(DateTime(2026, 11, 10, 15, 30));
    expect(find.text('Next cards: Tue, Nov 10 3:30 PM'), findsOneWidget);
  });

  testWidgets('reaching the end before the last page arrives still checks for forgotten cards', (tester) async {
    final feed = _SlowFeed([_page(1), _page(0), _page(1, firstSlot: 1), _page(0), _page(0, practice: 2)]);
    final (container, feedback) = await _open(tester, feed);
    await _swipe(tester);
    expect(feed.requests, hasLength(1));
    feed.gate.complete();
    await tester.pumpAndSettle();
    expect(feedback.batches.expand((batch) => batch.events), hasLength(1));
    expect(container.read(feedControllerProvider).entries, hasLength(2));
    expect(find.text('All done for now'), findsNothing);
  });

  testWidgets('coming back after the next review is due starts studying again', (tester) async {
    final due = _clock.nowUtc().add(const Duration(hours: 8));
    final feed = FakeFeedRepository([_page(0, practice: 2, nextDueAt: due), _page(1)]);
    final (container, _) = await _open(tester, feed);
    final controller = container.read(feedControllerProvider.notifier);
    for (final hours in [1, 8]) {
      expect(find.text('All done for now'), findsOneWidget);
      controller.onAppPaused();
      _clock.advance(Duration(hours: hours));
      controller.onAppResumed();
      await tester.pumpAndSettle();
    }
    expect(find.text('All done for now'), findsNothing);
    expect(container.read(feedControllerProvider).entries, hasLength(1));
  });

  testWidgets('servers without progress keep the endless feed', (tester) async {
    final feed = FakeFeedRepository([testPage(1)]);
    await _open(tester, feed);
    final requests = feed.requests.length;
    await _swipe(tester);
    expect(find.byKey(const ValueKey('study-left')), findsNothing);
    expect(find.text('All done for now'), findsNothing);
    expect(feed.requests, hasLength(requests));
  });
}
