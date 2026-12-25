import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/domain/ports/audio_session.dart';
import 'package:memoswish/presentation/appearance/appearance_controller.dart';
import 'package:memoswish/presentation/feed/feed_controller.dart';
import 'package:memoswish/presentation/feed/feed_screen.dart';
import 'package:memoswish/presentation/feed/widgets/card_view.dart';
import 'package:memoswish/presentation/feed/widgets/tiktok_viewport.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/privacy/privacy_controller.dart';
import 'package:memoswish/presentation/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/appearance.dart';
import '../support/card_finders.dart';
import '../support/fakes.dart';

const _command = 'echo hello  \r\n';
final _strings = lookupAppLocalizations(const Locale('en'));
final _examples = find.byKey(const ValueKey('command-examples')).hitTestable();
final _pager = find.byKey(const ValueKey('tiktok-viewport'));

ScrollPosition _position(WidgetTester tester, Finder region) =>
    tester.state<ScrollableState>(find.descendant(of: region, matching: find.byType(Scrollable)).first).position;

PageController _pages(WidgetTester tester) => tester.widget<PageView>(_pager).controller!;

void _expectPage(WidgetTester tester, ProviderContainer container, int index) {
  expect(_pages(tester).page, index);
  expect(container.read(feedControllerProvider).currentIndex, index);
}

Offset _gutter(WidgetTester tester) => tester.getRect(_pager).centerLeft + const Offset(4, 0);

Future<ProviderContainer> _study(
  WidgetTester tester,
  FakeClock clock, {
  double textScale = 1,
  double pagerHeight = 600,
  double devicePixelRatio = 1,
  int longIndex = 0,
  Completer<FeedPage>? continuation,
}) async {
  tester.view.devicePixelRatio = devicePixelRatio;
  tester.view.physicalSize = const Size(360, 800) * devicePixelRatio;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final players = FakePlayerFactory();
  final explanation = List.filled(24, 'Read the example slowly and check the output.').join(' ');
  final long = LearnCard(
    id: 'long',
    deckId: 'deck',
    language: 'en',
    front: const CardFace(title: 'echo'),
    back: CardFace(
      blocks: [
        const CodeBlock(language: 'shell', source: _command),
        const TableBlock(
          header: ['First', 'Second', 'Third'],
          rows: [
            ['one', 'two', 'three'],
          ],
        ),
        TextBlock(text: explanation),
        const CodeBlock(language: 'shell', source: 'echo goodbye'),
      ],
    ),
    createdAt: DateTime.utc(2026),
    updatedAt: DateTime.utc(2026),
  );
  final shortCommand = LearnCard(
    id: 'short-command',
    deckId: 'deck',
    language: 'en',
    front: const CardFace(title: 'echo'),
    back: const CardFace(
      blocks: [CodeBlock(language: 'shell', source: _command)],
    ),
    createdAt: DateTime.utc(2026),
    updatedAt: DateTime.utc(2026),
  );
  final cards = [testCard('short'), testCard('third'), shortCommand]..insert(longIndex, long);
  final page = FeedPage(
    sessionId: 'study-gesture',
    items: [
      for (final (index, card) in cards.indexed)
        FeedItem(
          slot: index,
          reason: FeedReason.new_,
          card: card,
          deliveryId: index == longIndex ? 'first-delivery' : null,
        ),
    ],
    nextCursor: continuation == null ? '' : 'continuation',
    prefetch: const PrefetchManifest(windowBefore: 3, windowAfter: 5, entries: []),
    generatedAt: DateTime.utc(2026),
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        appearanceStoreProvider.overrideWithValue(testAppearanceStore(prefs)),
        sessionStoreProvider.overrideWithValue(MemorySessionStore()),
        clockProvider.overrideWithValue(clock),
        schedulerProvider.overrideWithValue(ManualScheduler(clock)),
        feedRepositoryProvider.overrideWithValue(
          continuation == null ? FakeFeedRepository([page]) : _DelayedContinuation(page, continuation.future),
        ),
        feedbackRepositoryProvider.overrideWithValue(FakeFeedbackRepository()),
        feedbackQueueStoreProvider.overrideWithValue(MemoryFeedbackQueueStore()),
        assetRepositoryProvider.overrideWithValue(FakeAssetRepository()),
        audioPlayerFactoryProvider.overrideWithValue(() => players.call),
        studyAccessProvider.overrideWithValue(StudyAccess.confirmed),
        audioSessionProvider.overrideWithValue(SilentAudioSession()),
      ],
      child: MaterialApp(
        theme: ThemeData(platform: TargetPlatform.android),
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: const FeedScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  tester.view.physicalSize += Offset(0, pagerHeight - tester.getSize(_pager).height) * devicePixelRatio;
  await tester.pumpAndSettle();
  expect(tester.getSize(_pager).height, pagerHeight);
  return ProviderScope.containerOf(tester.element(find.byType(FeedScreen)));
}

class _DelayedContinuation extends FakeFeedRepository {
  _DelayedContinuation(FeedPage first, this.continuation) : super([first]);

  final Future<FeedPage> continuation;

  @override
  Future<RepositoryResult<FeedPage>> fetchPage({
    String? sessionId,
    String? cursor,
    String? requestId,
    int? limit,
    String? deckId,
  }) async => cursor == null
      ? super.fetchPage(sessionId: sessionId, requestId: requestId, limit: limit, deckId: deckId)
      : liveResult(await continuation);
}

Future<void> _flip(WidgetTester tester, {bool viaFace = false}) async {
  await tester.tap(viaFace ? activeCardGesture(tester) : find.byTooltip(_strings.flip).hitTestable());
  if (viaFace) await tester.pump(const Duration(milliseconds: 350));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Study semantics scroll actions settle on one adjacent card', (tester) async {
    final container = await _study(tester, FakeClock());
    final pagerSemantics = find.semantics.scrollable(axis: Axis.vertical);
    for (final (action, index) in [
      (ui.SemanticsAction.scrollUp, 1),
      (ui.SemanticsAction.scrollUp, 2),
      (ui.SemanticsAction.scrollDown, 1),
    ]) {
      tester.semantics.performAction(pagerSemantics, action);
      await tester.pumpAndSettle();
      _expectPage(tester, container, index);
    }
  });

  for (final (atEnd, direction) in [(false, -1), (true, 1)]) {
    testWidgets('fresh outward flick at the ${atEnd ? 'end' : 'start'} of a 0.5 px inner range', (tester) async {
      final pages = PageController(initialPage: 1);
      final inner = ScrollController(initialScrollOffset: atEnd ? .5 : 0);
      final settled = <int>[];
      addTearDown(pages.dispose);
      addTearDown(inner.dispose);
      const content = ValueKey('subpixel-content');
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(platform: TargetPlatform.android),
          home: TikTokViewport(
            controller: pages,
            itemCount: 3,
            currentIndex: 1,
            chainInnerScrolls: true,
            onSwipeStarted: () {},
            onSettled: (index, _) => settled.add(index),
            itemBuilder: (_, index) => index == 1
                ? Center(
                    child: SizedBox(
                      height: 300,
                      child: SingleChildScrollView(
                        key: content,
                        controller: inner,
                        physics: const ClampingScrollPhysics(),
                        child: const SizedBox(height: 300.5, width: 200),
                      ),
                    ),
                  )
                : const SizedBox.expand(),
          ),
        ),
      );
      expect(inner.position.maxScrollExtent, .5);
      expect(inner.offset, atEnd ? .5 : 0);
      await tester.fling(find.byKey(content), Offset(0, -32.0 * direction), 450);
      await tester.pumpAndSettle();
      expect(pages.page, 1 + direction);
      expect(settled, [1 + direction]);
    });
  }

  for (final (distance, duration, moves, lift, synthesizeEndpoint, index) in [
    // Android 按已用时间插值，注入耗时决定每次实际送到的移动时间。
    (40.0, 60, [18], 60, true, 1),
    (40.0, 80, [17, 60], 80, true, 1),
    (60.0, 60, [5, 12, 55], 60, true, 1),
    (80.0, 60, [44], 60, true, 1),
    (20.0, 60, [44], 60, true, 0),
    (100.0, 310, [285], 310, true, 0),
    (80.0, 60, [20, 60], 150, false, 0),
    (40.0, 60, [13, 28, 44, 59], 62, true, 1),
    (40.0, 120, [14, 29, 44, 59, 74, 89, 104, 119], 124, true, 1),
    (40.0, 120, [15, 30, 45, 60, 75, 90, 105, 120], 120, false, 1),
    (24.0, 60, [13, 28, 44, 59], 60, false, 1),
    (20.0, 120, [14, 29, 44, 59, 74, 89, 104, 119], 120, true, 0),
    (30.0, 120, [14, 29, 44, 59, 74, 89, 104, 119], 120, true, 0),
  ]) {
    testWidgets('sparse Android swipe: $distance dp in $duration ms, up at $lift ms', (tester) async {
      const density = 2.0;
      const physicalTouchSlop = 16.0;
      tester.view.gestureSettings = const ui.GestureSettings(physicalTouchSlop: physicalTouchSlop);
      final container = await _study(tester, FakeClock(), longIndex: 3, devicePixelRatio: density);
      final settings = MediaQuery.gestureSettingsOf(tester.element(_pager));
      expect(settings.touchSlop, physicalTouchSlop / density);

      final start = tester.getCenter(activeCardGesture(tester));
      final pointer = TestPointer(tester.nextPointer);
      await tester.sendEventToBinding(pointer.down(start));
      for (final ms in moves) {
        final y = distance * ms / duration;
        await tester.sendEventToBinding(pointer.move(start.translate(0, -y), timeStamp: Duration(milliseconds: ms)));
      }
      final end = start.translate(0, -distance);
      final releaseTime = Duration(milliseconds: lift);
      if (synthesizeEndpoint) {
        // Android 在抬手时发送终点，Flutter 在坐标改变时补发同一时间戳的移动。
        await tester.sendEventToBinding(pointer.move(end, timeStamp: releaseTime).copyWith(synthesized: true));
      }
      await tester.sendEventToBinding(pointer.up(timeStamp: releaseTime).copyWith(position: end));
      await tester.pumpAndSettle();
      _expectPage(tester, container, index);
    });
  }

  for (final (liftShift, synthesized) in [(0.0, false), (1.0, false), (1.0, true), (2.0, true)]) {
    testWidgets('Study stays after a 90 ms pause with a $liftShift dp lift shift (synthesized: $synthesized)', (
      tester,
    ) async {
      final container = await _study(tester, FakeClock());
      final start = _gutter(tester);
      final pointer = TestPointer(tester.nextPointer);
      await tester.sendEventToBinding(pointer.down(start));
      await tester.sendEventToBinding(
        pointer.move(start.translate(0, -80), timeStamp: const Duration(milliseconds: 60)),
      );
      final end = start.translate(0, -80 - liftShift);
      const lift = Duration(milliseconds: 150);
      if (synthesized) {
        await tester.sendEventToBinding(pointer.move(end, timeStamp: lift).copyWith(synthesized: true));
      }
      await tester.sendEventToBinding(pointer.up(timeStamp: lift).copyWith(position: end));
      await tester.pumpAndSettle();
      _expectPage(tester, container, 0);
    });
  }

  for (final (recentTravel, index) in [(2.0, 0), (3.0, 1)]) {
    testWidgets('Study release after $recentTravel dp of recent travel settles on page $index', (tester) async {
      final container = await _study(tester, FakeClock());
      final start = _gutter(tester);
      final gesture = await tester.startGesture(start);
      await gesture.moveTo(start.translate(0, -80), timeStamp: const Duration(milliseconds: 110));
      await gesture.moveTo(start.translate(0, -80 - recentTravel / 2), timeStamp: const Duration(milliseconds: 125));
      await gesture.moveTo(start.translate(0, -80 - recentTravel), timeStamp: const Duration(milliseconds: 145));
      await gesture.up(timeStamp: const Duration(milliseconds: 155));
      await tester.pumpAndSettle();
      _expectPage(tester, container, index);
    });
  }

  testWidgets('a short flick can use its average when recent movement is slower', (tester) async {
    final container = await _study(tester, FakeClock());
    final start = _gutter(tester);
    final gesture = await tester.startGesture(start);
    await gesture.moveTo(start.translate(0, -30), timeStamp: const Duration(milliseconds: 24));
    await gesture.moveTo(start.translate(0, -36), timeStamp: const Duration(milliseconds: 50));
    await gesture.up(timeStamp: const Duration(milliseconds: 60));
    await tester.pumpAndSettle();
    _expectPage(tester, container, 1);
  });

  testWidgets('light flick pages from a short face, gutter and Copy target in either direction', (tester) async {
    final container = await _study(tester, FakeClock());

    Future<void> flick(Offset start, double dy, double speed, int index) async {
      await tester.flingFrom(start, Offset(0, dy), speed);
      await tester.pumpAndSettle();
      _expectPage(tester, container, index);
    }

    await flick(tester.getCenter(activeCardGesture(tester)), -20, 700, 0);
    await flick(tester.getCenter(activeCardGesture(tester)), -32, 450, 1);
    await flick(tester.getCenter(activeCardGesture(tester)), 32, 450, 0);
    await flick(_gutter(tester), -32, 450, 1);
    await flick(_gutter(tester), -32, 450, 2);
    await flick(_gutter(tester), -32, 450, 3);
    await _flip(tester);
    expect(_position(tester, _examples).maxScrollExtent, 0);
    final copy = find.byTooltip(_strings.cardCopyExact(_command.trim())).hitTestable();
    await flick(tester.getCenter(copy), -32, 450, 4);
  });

  for (final height in [600.0, 450.0]) {
    testWidgets('slow release uses 20 percent of a $height px pager', (tester) async {
      final container = await _study(tester, FakeClock(), pagerHeight: height);
      final threshold = height / 5;
      for (final (distance, index) in [(threshold - 1, 0), (threshold + 1, 1)]) {
        await tester.timedDragFrom(_gutter(tester), Offset(0, -distance), const Duration(seconds: 1));
        await tester.pumpAndSettle();
        _expectPage(tester, container, index);
      }
    });
  }

  testWidgets('short release sample uses full travel and expires after a pause', (tester) async {
    final container = await _study(tester, FakeClock());
    for (final (pause, index) in [(60, 0), (0, 1)]) {
      final start = _gutter(tester);
      final gesture = await tester.startGesture(start);
      for (final (time, dy) in [(16, -12.0), (32, -24.0), (112, -26.0), (128, -32.0), (144, -38.0)]) {
        await gesture.moveTo(start + Offset(0, dy), timeStamp: Duration(milliseconds: time));
      }
      await gesture.up(timeStamp: Duration(milliseconds: 148 + pause));
      await tester.pumpAndSettle();
      _expectPage(tester, container, index);
    }
  });

  testWidgets('a long fling cannot double-advance when a continuation arrives during its snap', (tester) async {
    final continuation = Completer<FeedPage>();
    final clock = FakeClock();
    final container = await _study(tester, clock, continuation: continuation);
    final controller = container.read(feedControllerProvider.notifier);
    final states = <int>[];
    final subscription = container.listen(feedControllerProvider.select((s) => s.currentIndex), (_, next) {
      states.add(next);
    });
    addTearDown(subscription.close);
    expect(container.read(feedControllerProvider).loadingMore, isTrue);
    expect(controller.tracker.currentCardId, 'long');
    clock.advance(const Duration(seconds: 3));

    await tester.flingFrom(_gutter(tester), const Offset(0, -1200), 3000);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 110));
    expect(container.read(feedControllerProvider).currentIndex, 0);
    expect(controller.tracker.currentCardId, 'long');
    expect(container.read(feedbackUploaderProvider).pending, isEmpty);

    continuation.complete(
      FeedPage(
        sessionId: 'study-gesture',
        items: [FeedItem(slot: 4, reason: FeedReason.new_, card: testCard('continuation'))],
        nextCursor: '',
        prefetch: const PrefetchManifest(windowBefore: 3, windowAfter: 5, entries: []),
        generatedAt: DateTime.utc(2026),
      ),
    );
    await tester.pump();
    expect(container.read(feedControllerProvider).entries, hasLength(5));
    expect(states, isEmpty);
    await tester.pumpAndSettle();
    _expectPage(tester, container, 1);
    expect(states, [1]);
    expect(controller.tracker.currentCardId, 'short');
    expect(container.read(feedbackUploaderProvider).pending, hasLength(1));
  });

  testWidgets('dragging says what release will do and ticks once at the threshold', (tester) async {
    final container = await _study(tester, FakeClock());
    final ticks = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') ticks.add(call.arguments);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    final pending = find.byKey(const ValueKey('swipe-hint-pending'));
    final armed = find.byKey(const ValueKey('swipe-hint-armed'));

    // 第一张没有上一张，向下拖动不承诺任何结果。
    final down = await tester.startGesture(_gutter(tester));
    await down.moveBy(const Offset(0, 180));
    await tester.pump();
    expect(pending, findsNothing);
    expect(armed, findsNothing);
    await down.up();
    await tester.pumpAndSettle();

    final gesture = await tester.startGesture(_gutter(tester));
    await gesture.moveBy(const Offset(0, -20));
    await tester.pump();
    expect(pending, findsNothing);
    await gesture.moveBy(const Offset(0, -60));
    await tester.pump();
    expect(find.descendant(of: pending, matching: find.text('Next card')), findsOneWidget);
    expect(ticks, isEmpty);
    await gesture.moveBy(const Offset(0, -60));
    await tester.pump();
    expect(find.descendant(of: armed, matching: find.text('Release for the next card')), findsOneWidget);
    // 提示压在两张卡片的交界上。
    final seam = tester.getRect(_pager).bottom - _pages(tester).page! * 600;
    expect(tester.getCenter(armed).dy, closeTo(seam, 1));
    await gesture.moveBy(const Offset(0, 40));
    await tester.pump();
    expect(pending, findsOneWidget);
    expect(ticks, ['HapticFeedbackType.selectionClick']);

    // 停住后松手，结果与提示一致：没到距离就留在原处。
    await tester.pump(const Duration(milliseconds: 100));
    await gesture.up(timeStamp: const Duration(seconds: 1));
    await tester.pump();
    expect(pending, findsNothing);
    await tester.pumpAndSettle();
    _expectPage(tester, container, 0);

    final commit = await tester.startGesture(_gutter(tester));
    await commit.moveBy(const Offset(0, -160));
    await tester.pump();
    expect(armed, findsOneWidget);
    await commit.up(timeStamp: const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(armed, findsNothing);
    _expectPage(tester, container, 1);
    expect(ticks, hasLength(2));
  });

  testWidgets('undo returns to the last answered card while the answer is still on the phone', (tester) async {
    final clock = FakeClock();
    final container = await _study(tester, clock, longIndex: 2);
    final undo = find.byKey(const ValueKey('undo-answer')).hitTestable();
    final uploader = container.read(feedbackUploaderProvider);
    Future<void> next() async {
      clock.advance(const Duration(seconds: 3));
      await tester.fling(_pager, const Offset(0, -300), 1500);
      await tester.pumpAndSettle();
    }

    await _flip(tester);
    await next();
    _expectPage(tester, container, 1);
    expect(undo, findsOneWidget);
    final answer = uploader.pending.single.event;
    expect(answer.flipped, isTrue);

    clock.advance(const Duration(seconds: 2));
    await tester.tap(undo);
    await tester.pumpAndSettle();
    _expectPage(tester, container, 0);
    expect(uploader.pending, isEmpty);
    expect(undo, findsNothing);

    // 接着原来的作答继续，误滑到的那张没有留下记录。
    await next();
    final again = uploader.pending.single.event;
    expect(again.cardId, answer.cardId);
    expect(again.eventId, isNot(answer.eventId));
    expect(again.flipped, isTrue);
    expect(again.dwellTimeMs, answer.dwellTimeMs + 3000);
    expect(again.shownAt, answer.shownAt);

    // 停留时间结束后撤销入口消失，答案照常上传。
    (container.read(schedulerProvider) as ManualScheduler).advance(FeedController.undoWindow);
    await tester.pumpAndSettle();
    expect(undo, findsNothing);
    expect(uploader.heldEventId, isNull);
  });

  testWidgets('undo is offered only for cards whose answer was seen, and leaves when upload starts', (tester) async {
    final clock = FakeClock();
    final container = await _study(tester, clock, longIndex: 2);
    final undo = find.byKey(const ValueKey('undo-answer')).hitTestable();
    clock.advance(const Duration(seconds: 3));
    await tester.fling(_pager, const Offset(0, -300), 1500);
    await tester.pumpAndSettle();
    _expectPage(tester, container, 1);
    expect(undo, findsNothing);

    await _flip(tester);
    clock.advance(const Duration(seconds: 3));
    await tester.fling(_pager, const Offset(0, -300), 1500);
    await tester.pumpAndSettle();
    expect(undo, findsOneWidget);
    await container.read(feedbackUploaderProvider).flush(force: true);
    await tester.pumpAndSettle();
    expect(undo, findsNothing);
  });

  testWidgets('favoriting the next card on an older server ends the undo so the favorite is kept', (tester) async {
    final clock = FakeClock();
    final container = await _study(tester, clock, longIndex: 2);
    final undo = find.byKey(const ValueKey('undo-answer')).hitTestable();
    await _flip(tester);
    clock.advance(const Duration(seconds: 3));
    await tester.fling(_pager, const Offset(0, -300), 1500);
    await tester.pumpAndSettle();
    expect(undo, findsOneWidget);

    expect(container.read(libraryCoordinatorProvider), isNull);
    container.read(feedControllerProvider.notifier).onDoubleTap(1);
    await tester.pumpAndSettle();
    expect(undo, findsNothing);
    clock.advance(const Duration(seconds: 3));
    await tester.fling(_pager, const Offset(0, -300), 1500);
    await tester.pumpAndSettle();
    final answers = container.read(feedbackUploaderProvider).pending.map((item) => item.event);
    expect(answers.map((event) => event.doubleTapped), [false, true]);
  });

  testWidgets('swiping on while an undo is being saved keeps the answer', (tester) async {
    final clock = FakeClock();
    final container = await _study(tester, clock, longIndex: 2);
    await _flip(tester);
    clock.advance(const Duration(seconds: 3));
    await tester.fling(_pager, const Offset(0, -300), 1500);
    await tester.pumpAndSettle();
    final uploader = container.read(feedbackUploaderProvider);
    final answer = uploader.pending.single.eventId;

    final controller = container.read(feedControllerProvider.notifier);
    final undone = controller.undoAnswer(generation: controller.viewportGeneration);
    controller.onSwipeStarted(generation: controller.viewportGeneration);
    expect(await undone, isNull);
    expect(uploader.pending.single.eventId, answer);
    expect(uploader.heldEventId, isNull);
  });

  testWidgets('snap follows easeOutCubic and reaches the exact target at 275 ms', (tester) async {
    final container = await _study(tester, FakeClock());
    final states = <int>[];
    final subscription = container.listen(feedControllerProvider.select((s) => s.currentIndex), (_, next) {
      states.add(next);
    });
    addTearDown(subscription.close);
    await tester.flingFrom(_gutter(tester), const Offset(0, -32), 450);
    final from = _pages(tester).page!;
    expect(from, inExclusiveRange(0, 1));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 110));
    expect(_pages(tester).page, closeTo(from + (1 - from) * Curves.easeOutCubic.transform(.4), 1e-6));
    expect(states, isEmpty);
    await tester.pump(const Duration(milliseconds: 164));
    expect(_pages(tester).page!, lessThan(1));
    expect(states, isEmpty);
    await tester.pump(const Duration(milliseconds: 1));
    expect(_pages(tester).page, 1);
    await tester.pumpAndSettle();
    _expectPage(tester, container, 1);
    expect(states, [1]);
  });

  testWidgets('cancellation and simultaneous pointers cannot advance Study', (tester) async {
    final container = await _study(tester, FakeClock());
    final cancelled = await tester.startGesture(_gutter(tester));
    await cancelled.moveBy(const Offset(0, -180), timeStamp: const Duration(milliseconds: 20));
    expect(_pages(tester).page, greaterThan(0));
    await cancelled.cancel(timeStamp: const Duration(milliseconds: 30));
    await tester.pumpAndSettle();
    _expectPage(tester, container, 0);

    final first = await tester.startGesture(_gutter(tester));
    await first.moveBy(const Offset(0, -180), timeStamp: const Duration(milliseconds: 20));
    final second = await tester.startGesture(_gutter(tester) + const Offset(16, 0));
    await second.up();
    await first.moveBy(const Offset(0, -180), timeStamp: const Duration(milliseconds: 36));
    await first.up(timeStamp: const Duration(milliseconds: 40));
    await tester.pumpAndSettle();
    _expectPage(tester, container, 0);
  });

  testWidgets('touch during a snap holds the target and cannot queue another advance', (tester) async {
    final container = await _study(tester, FakeClock());
    await tester.flingFrom(_gutter(tester), const Offset(0, -32), 450);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final held = _pages(tester).page!;
    expect(held, inExclusiveRange(0, 1));
    final second = await tester.startGesture(_gutter(tester));
    await second.moveBy(const Offset(0, -1200), timeStamp: const Duration(milliseconds: 20));
    await tester.pump(const Duration(milliseconds: 300));
    expect(_pages(tester).page, held);
    expect(container.read(feedControllerProvider).currentIndex, 0);
    await second.up(timeStamp: const Duration(milliseconds: 32));
    await tester.pumpAndSettle();
    _expectPage(tester, container, 1);
  });

  testWidgets('rebasing an active snap preserves its logical target and elapsed time', (tester) async {
    final controller = PageController(initialPage: 1);
    addTearDown(controller.dispose);
    final settled = <int>[];
    var base = 0;
    late StateSetter update;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(platform: TargetPlatform.android),
        home: Center(
          child: SizedBox(
            height: 600,
            child: StatefulBuilder(
              builder: (context, setState) {
                update = setState;
                return TikTokViewport(
                  controller: controller,
                  itemCount: 5 - base,
                  currentIndex: 1,
                  baseOffset: base,
                  onSwipeStarted: () {},
                  onSettled: (index, _) => settled.add(index),
                  itemBuilder: (_, index) => Center(child: Text('Page ${index + base}')),
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.flingFrom(_gutter(tester), const Offset(0, -32), 450);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    final logicalPage = controller.page!;
    expect(logicalPage, inExclusiveRange(1, 2));
    update(() => base = 1);
    await tester.pump();
    expect(controller.page, closeTo(logicalPage - base, 1e-6));
    expect(settled, isEmpty);
    await tester.pump(const Duration(milliseconds: 195));
    expect(controller.page, 1);
    expect(settled, [2]);
    await tester.pumpAndSettle();
    expect(settled, [2]);
  });

  for (final reduceMotion in [false, true]) {
    testWidgets('examples keep a drag until lift and page on the next edge drag, Reduce Motion $reduceMotion', (
      tester,
    ) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue = FakeAccessibilityFeatures(reduceMotion: reduceMotion);
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      final clock = FakeClock();
      final container = await _study(tester, clock, textScale: reduceMotion ? 2 : 1);
      int index() => container.read(feedControllerProvider).currentIndex;
      final queue = container.read(feedbackUploaderProvider);
      final header = find.byKey(const ValueKey('deck-filter-button'));
      final frontTop = tester.getTopLeft(_pager).dy;

      await tester.tap(find.byTooltip(_strings.flip).hitTestable());
      await tester.pump();
      if (!reduceMotion) {
        expect(_examples, findsNothing);
        await tester.pump(const Duration(milliseconds: 100));
        expect(tester.getTopLeft(_pager).dy, frontTop);
        await tester.pumpAndSettle();
      }
      expect(header, findsNothing);
      expect(tester.getTopLeft(_examples).dy, closeTo(frontTop + (reduceMotion ? 0 : 56), 0.01));
      final position = _position(tester, _examples);
      expect(position.maxScrollExtent, greaterThan(100));
      clock.advance(const Duration(seconds: 3));

      await tester.fling(_examples, const Offset(0, -80), 900);
      await tester.pumpAndSettle();
      expect(position.pixels, greaterThan(0));
      expect(index(), 0);

      final scrollable = find.descendant(of: _examples, matching: find.byType(Scrollable)).first;
      final lastCopy = find.byTooltip(_strings.cardCopyExact('echo goodbye'));
      await tester.scrollUntilVisible(lastCopy, 360, scrollable: scrollable);
      await tester.pumpAndSettle();
      final extent = position.maxScrollExtent;
      position.jumpTo(extent - 8);
      await tester.pumpAndSettle();
      await tester.fling(_examples, const Offset(0, -100), 700);
      await tester.pumpAndSettle();
      expect(position.pixels, extent);
      _expectPage(tester, container, 0);
      expect(queue.pending, isEmpty);
      expect(container.read(feedControllerProvider).emittedFeedback, 0);

      await tester.fling(_examples, const Offset(0, -20), 700);
      await tester.pumpAndSettle();
      expect(index(), 0);
      expect(queue.pending, isEmpty);

      await tester.fling(_examples, const Offset(0, 32), 450);
      await tester.pumpAndSettle();
      expect(position.pixels, lessThan(extent));
      _expectPage(tester, container, 0);

      position.jumpTo(extent - .5);
      await tester.pumpAndSettle();
      await tester.fling(_examples, const Offset(0, -32), 450);
      if (reduceMotion) expect(_pages(tester).page, 1);
      await tester.pumpAndSettle();
      _expectPage(tester, container, 1);
      expect(header.hitTestable(), findsOneWidget);
      expect(tester.getTopLeft(_pager).dy, frontTop);
      expect(queue.pending.single.event.flipped, isTrue);

      await _flip(tester, viaFace: reduceMotion);
      expect(find.text('back short'), findsOneWidget);
      await tester.fling(activeCardGesture(tester), const Offset(0, -240), 1600);
      await tester.pumpAndSettle();
      expect(index(), 2);
      expect(tester.takeException(), isNull);
    });
  }

  for (final scale in [1.0, 2.0]) {
    testWidgets('top edge keeps inward reading and accepts a fresh outward flick at ${scale}x text', (tester) async {
      final container = await _study(tester, FakeClock(), textScale: scale, longIndex: 1);
      _pages(tester).jumpToPage(1);
      await tester.pumpAndSettle();
      await _flip(tester, viaFace: scale == 2);
      final position = _position(tester, _examples);
      position.jumpTo(8);
      await tester.pumpAndSettle();
      await tester.fling(_examples, const Offset(0, 100), 700);
      await tester.pumpAndSettle();
      expect(position.pixels, 0);
      _expectPage(tester, container, 1);

      await tester.fling(_examples, const Offset(0, -32), 450);
      await tester.pumpAndSettle();
      expect(position.pixels, greaterThan(0));
      _expectPage(tester, container, 1);

      position.jumpTo(0);
      await tester.pumpAndSettle();
      await tester.fling(_examples, const Offset(0, 32), 450);
      await tester.pumpAndSettle();
      _expectPage(tester, container, 0);
    });
  }

  testWidgets('Reduce Motion lands a direct flick before the next frame', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(reduceMotion: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final container = await _study(tester, FakeClock());
    await tester.flingFrom(_gutter(tester), const Offset(0, -32), 450);
    expect(_pages(tester).page, 1);
    expect(container.read(feedControllerProvider).currentIndex, 0);
    await tester.pumpAndSettle();
    _expectPage(tester, container, 1);
  });

  testWidgets('returning to a card restores its examples without replaying feedback gestures', (tester) async {
    final clock = FakeClock();
    final container = await _study(tester, clock);
    final queue = container.read(feedbackUploaderProvider);
    await _flip(tester);

    final copied = <Object?>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied.add(call.arguments);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await tester.tap(find.byTooltip(_strings.cardCopyExact(_command.trim())).hitTestable());
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(copied, [
      {'text': _command},
    ]);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();

    final table = find.descendant(
      of: _examples,
      matching: find.byWidgetPredicate(
        (widget) => widget is Scrollable && axisDirectionToAxis(widget.axisDirection) == Axis.horizontal,
      ),
    );
    final horizontal = tester.state<ScrollableState>(table).position;
    await tester.drag(table, const Offset(-100, -12));
    await tester.pumpAndSettle();
    expect(horizontal.pixels, greaterThan(0));
    _expectPage(tester, container, 0);

    final position = _position(tester, _examples);
    await tester.drag(_examples, const Offset(0, -120));
    await tester.pumpAndSettle();
    final readingOffset = position.pixels;
    expect(readingOffset, greaterThan(0));
    expect(readingOffset, lessThan(position.maxScrollExtent));
    expect(queue.pending, isEmpty);

    Future<void> altPage(LogicalKeyboardKey key) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyEvent(key);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      await tester.pumpAndSettle();
    }

    clock.advance(const Duration(seconds: 3));
    await altPage(LogicalKeyboardKey.arrowDown);
    expect(container.read(feedControllerProvider).currentIndex, 1);
    expect(queue.pending.single.event.flipped, isTrue);
    expect(find.byKey(const ValueKey('command-examples')), findsNothing);

    await tester.fling(activeCardGesture(tester), const Offset(0, 240), 1600);
    await tester.pumpAndSettle();
    expect(container.read(feedControllerProvider).currentIndex, 0);
    expect(tester.widget<LearnCardView>(find.byType(LearnCardView)).item.card.id, 'long');
    expect(_position(tester, _examples).pixels, readingOffset);
    expect(queue.pending, hasLength(1));

    clock.advance(const Duration(seconds: 3));
    await tester.tap(find.byTooltip(_strings.cardMoreActions).hitTestable());
    await tester.pumpAndSettle();
    final next = find.widgetWithText(ListTile, _strings.nextCard).hitTestable();
    expect(next, findsOneWidget);
    await tester.tap(next);
    await tester.pumpAndSettle();
    expect(container.read(feedControllerProvider).currentIndex, 1);
    final events = queue.pending.map((entry) => entry.event).toList();
    expect(events.map((event) => event.deliveryId), ['first-delivery', 'first-delivery']);
    expect(events.map((event) => event.flipped), [true, false]);
    expect(events.map((event) => event.eventId).toSet(), hasLength(2));
  });
}
