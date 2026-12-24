// 埋点采集与批量上报测试：指标计算、批量阈值、定时上报、持久化、指数退避与去重。

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/engine/feedback/feedback_uploader.dart';
import 'package:memoswish/engine/feedback/implicit_feedback_tracker.dart';

import '../support/fakes.dart';

ImplicitFeedback _event(String id) => ImplicitFeedback(
  eventId: id,
  deliveryId: 'dlv-$id',
  cardId: 'card',
  slot: 0,
  shownAt: DateTime.utc(2026),
  dwellTimeMs: 1000,
  loopCount: 0,
  swipeVelocity: 1,
);

class RestoringQueueStore extends MemoryFeedbackQueueStore {
  final restored = Completer<List<QueuedFeedback>>();
  @override
  Future<List<QueuedFeedback>> load() => restored.future;
}

class FailingQueueStore extends MemoryFeedbackQueueStore {
  @override
  Future<void> save(List<QueuedFeedback> items) async => throw StateError('Disk unavailable');
}

void main() {
  group('ImplicitFeedbackTracker', () {
    late FakeClock clock;
    late ImplicitFeedbackTracker tracker;
    var seq = 0;

    setUp(() {
      clock = FakeClock();
      seq = 0;
      tracker = ImplicitFeedbackTracker(clock: clock, newEventId: () => 'evt-${seq++}');
    });

    test('measures dwell, loops, interactions and swipe', () {
      tracker.begin(cardId: 'c1', slot: 7, deliveryId: 'dlv-original');
      clock.advance(const Duration(milliseconds: 5400));
      tracker
        ..markLoopCompleted()
        ..markLoopCompleted()
        ..markFlipped()
        ..markDoubleTapped();
      final fb = tracker.end(direction: SwipeDirection.next, velocity: -0.8)!;
      expect(fb.eventId, 'evt-0');
      expect(fb.cardId, 'c1');
      expect(fb.slot, 7);
      expect(fb.deliveryId, 'dlv-original');
      expect(ImplicitFeedback.fromJson(fb.toJson()).deliveryId, 'dlv-original');
      expect(fb.shownAt, DateTime.utc(2026, 9, 21, 16, 13, 30));
      expect(fb.dwellTimeMs, 5400);
      expect(fb.loopCount, 2);
      expect(fb.swipeVelocity, 0.8);
      expect(fb.swipeDirection, SwipeDirection.next);
      expect(fb.flipped, isTrue);
      expect(fb.doubleTapped, isTrue);
      expect(fb.longPressed, isFalse);
      expect(fb.muted, isFalse);
      expect(tracker.isActive, isFalse);
    });

    test('background time is excluded from dwell', () {
      tracker.begin(cardId: 'c1', slot: 0);
      clock.advance(const Duration(seconds: 1));
      tracker.pause();
      clock.advance(const Duration(minutes: 10));
      tracker.resume();
      clock.advance(const Duration(milliseconds: 500));
      expect(tracker.end(direction: SwipeDirection.next, velocity: 1)!.dwellTimeMs, 1500);
    });

    test('muted at any time during exposure is recorded; global mute carries over', () {
      tracker.begin(cardId: 'c1', slot: 0);
      tracker.setMuted(true);
      tracker.setMuted(false);
      clock.advance(const Duration(milliseconds: 1));
      expect(tracker.end(direction: SwipeDirection.next, velocity: 1)!.muted, isTrue);
      tracker.setMuted(true);
      tracker.begin(cardId: 'c2', slot: 1);
      clock.advance(const Duration(milliseconds: 1));
      expect(tracker.end(direction: SwipeDirection.next, velocity: 1)!.muted, isTrue);
    });

    test('begin while active closes the previous exposure with direction none', () {
      tracker.begin(cardId: 'c1', slot: 0);
      clock.advance(const Duration(milliseconds: 1));
      final prev = tracker.begin(cardId: 'c2', slot: 1)!;
      expect(prev.cardId, 'c1');
      expect(prev.swipeDirection, SwipeDirection.none);
      expect(tracker.currentCardId, 'c2');
    });

    test('zero dwell cannot emit feedback or allocate an event ID', () {
      tracker.begin(cardId: 'hidden', slot: 0);
      tracker.pause();
      clock.advance(const Duration(seconds: 5));
      tracker.markLongPressed();
      expect(tracker.end(direction: SwipeDirection.next, velocity: 2), isNull);
      expect(tracker.isActive, isFalse);

      tracker.begin(cardId: 'transient', slot: 1);
      expect(tracker.begin(cardId: 'visible', slot: 2), isNull);
      clock.advance(const Duration(milliseconds: 1));
      expect(tracker.end(direction: SwipeDirection.none, velocity: 0)!.eventId, 'evt-0');
    });

    test('end without begin returns null; interactions without exposure are ignored', () {
      tracker.markDoubleTapped();
      expect(tracker.end(direction: SwipeDirection.next, velocity: 0), isNull);
    });

    test('pixel velocity converts to viewport heights per second', () {
      expect(ImplicitFeedbackTracker.viewportsPerSecond(-1600, 800), 2);
      expect(ImplicitFeedbackTracker.viewportsPerSecond(100, 0), 0);
    });
  });

  group('FeedbackUploader', () {
    late FakeClock clock;
    late ManualScheduler scheduler;
    late FakeFeedbackRepository repo;
    late MemoryFeedbackQueueStore store;
    late FeedbackUploader uploader;

    setUp(() async {
      clock = FakeClock();
      scheduler = ManualScheduler(clock);
      repo = FakeFeedbackRepository();
      store = MemoryFeedbackQueueStore();
      uploader = FeedbackUploader(
        repository: repo,
        store: store,
        clock: clock,
        scheduler: scheduler,
        clientId: 'client_test',
      );
      await uploader.start();
    });

    tearDown(() => uploader.dispose());

    test('flushes immediately when 20 events are queued', () async {
      for (var i = 0; i < 19; i++) {
        await uploader.enqueue('s1', _event('e$i'));
      }
      expect(repo.batches, isEmpty);
      expect(store.saved, hasLength(19));
      await uploader.enqueue('s1', _event('e19'));
      expect(repo.batches, hasLength(1));
      final batch = repo.batches.single;
      expect(batch.events, hasLength(20));
      expect(batch.sessionId, 's1');
      expect(batch.clientId, 'client_test');
      expect(uploader.pendingCount, 0);
      expect(store.saved, isEmpty);
    });

    test('flushes every 10 seconds when there is something to send', () async {
      await uploader.enqueue('s1', _event('a'));
      scheduler.advance(const Duration(seconds: 9));
      await Future<void>.delayed(Duration.zero);
      expect(repo.batches, isEmpty);
      scheduler.advance(const Duration(seconds: 1));
      await Future<void>.delayed(Duration.zero);
      expect(repo.batches, hasLength(1));
    });

    test('app pause flushes right away', () async {
      await uploader.enqueue('s1', _event('a'));
      final res = await uploader.onAppPaused();
      expect(res.ok, isTrue);
      expect(res.sent, 1);
      expect(repo.batches, hasLength(1));
    });

    group('last answer held for undo', () {
      test('stays on the phone through timed and full-batch uploads until released', () async {
        final released = <String>[];
        uploader.releasedStream.listen(released.add);
        for (var i = 0; i < 19; i++) {
          await uploader.enqueue('s1', _event('e$i'));
        }
        await uploader.enqueue('s1', _event('last'), undoable: true);
        expect(uploader.heldEventId, 'last');
        expect(repo.batches.single.events, hasLength(19));
        scheduler.advance(const Duration(seconds: 10));
        await pumpEventQueue();
        expect(repo.batches, hasLength(1));
        expect(store.saved.map((q) => q.eventId), ['last']);

        uploader.release();
        scheduler.advance(const Duration(seconds: 10));
        await pumpEventQueue();
        expect(released, ['last']);
        expect(repo.batches.last.events.single.eventId, 'last');
        expect(store.saved, isEmpty);
      });

      test('retracting removes it from the queue and from storage', () async {
        await uploader.enqueue('s1', _event('kept'));
        await uploader.enqueue('s1', _event('wrong'), undoable: true);
        expect(await uploader.retract('wrong'), isTrue);
        expect(store.saved.map((q) => q.eventId), ['kept']);
        await uploader.flush(force: true);
        expect(repo.batches.single.events.map((e) => e.eventId), ['kept']);
        expect(await uploader.retract('wrong'), isFalse);
      });

      test('a forced upload wins over undo, even while the answer is being stored', () async {
        await uploader.enqueue('s1', _event('a'), undoable: true);
        await uploader.onAppPaused();
        expect(repo.batches.single.events.single.eventId, 'a');
        expect(await uploader.retract('a'), isFalse);

        final storing = uploader.enqueue('s1', _event('b'), undoable: true);
        final paused = uploader.onAppPaused();
        await storing;
        await paused;
        expect(uploader.heldEventId, isNull);
        expect(repo.batches.last.events.single.eventId, 'b');
      });

      test('an upload that starts during a retraction leaves the answer out', () async {
        await uploader.enqueue('s1', _event('kept'));
        await uploader.enqueue('s1', _event('wrong'), undoable: true);
        final retracted = uploader.retract('wrong');
        final flushed = uploader.flush(force: true);
        expect(await retracted, isTrue);
        await flushed;
        expect(repo.batches.single.events.map((e) => e.eventId), ['kept']);
      });

      test('an answer that may have reached the server cannot be retracted', () async {
        repo.failuresRemaining = 1;
        await uploader.enqueue('s1', _event('a'), undoable: true);
        await uploader.flush(force: true);
        expect(uploader.pendingCount, 1);
        expect(await uploader.retract('a'), isFalse);
        expect(store.saved, hasLength(1));
      });

      test('answers given faster than storage never stay held back', () async {
        final first = uploader.enqueue('s1', _event('a'), undoable: true);
        final second = uploader.enqueue('s1', _event('b'));
        await Future.wait([first, second]);
        expect(uploader.heldEventId, isNull);
        scheduler.advance(const Duration(seconds: 10));
        await pumpEventQueue();
        expect(repo.batches.single.events.map((e) => e.eventId), ['a', 'b']);
      });

      test('an undo abandoned while storage is busy keeps the answer', () async {
        await uploader.enqueue('s1', _event('a'), undoable: true);
        // 开始时还要撤回，写入存储后学习者已经滑走。
        final wanted = [true, false].iterator;
        expect(await uploader.retract('a', stillWanted: () => wanted.moveNext() && wanted.current), isFalse);
        expect(uploader.heldEventId, isNull);
        expect(store.saved.map((q) => q.eventId), ['a']);
        await uploader.flush();
        expect(repo.batches.single.events.single.eventId, 'a');
      });

      test('the next answer ends the undo for the previous one', () async {
        await uploader.enqueue('s1', _event('a'), undoable: true);
        await uploader.enqueue('s1', _event('b'));
        expect(uploader.heldEventId, isNull);
        await uploader.flush();
        expect(repo.batches.single.events, hasLength(2));
      });
    });

    test('duplicate event ids are enqueued only once', () async {
      await uploader.enqueue('s1', _event('a'));
      await uploader.enqueue('s1', _event('a'));
      expect(uploader.pendingCount, 1);
    });

    test('groups events by session and caps 200 per request', () async {
      final big = FeedbackUploader(
        repository: repo,
        store: store,
        clock: clock,
        scheduler: scheduler,
        clientId: 'c',
        batchSize: 10000,
      );
      for (var i = 0; i < 250; i++) {
        await big.enqueue('s1', _event('x$i'));
      }
      await big.enqueue('s2', _event('y'));
      await big.flush();
      expect(repo.batches.map((b) => (b.sessionId, b.events.length)), [('s1', 200), ('s1', 50), ('s2', 1)]);
      await big.dispose();
    });

    test('failures persist the queue and retry with exponential backoff', () async {
      repo.failuresRemaining = 2;
      await uploader.enqueue('s1', _event('a'));
      var res = await uploader.flush();
      expect(res.ok, isFalse);
      expect(uploader.consecutiveFailures, 1);
      expect(uploader.isBackingOff, isTrue);
      expect(store.saved.map((q) => q.eventId), ['a']);

      // 退避期间定时器不会重复发送
      res = await uploader.flush();
      expect(res.ok, isFalse);
      expect(uploader.consecutiveFailures, 1);

      // 1s 后第一次重试（再次失败），之后 2s 再重试（成功）
      scheduler.advance(const Duration(seconds: 1));
      await Future<void>.delayed(Duration.zero);
      expect(uploader.consecutiveFailures, 2);
      scheduler.advance(const Duration(milliseconds: 1999));
      await Future<void>.delayed(Duration.zero);
      expect(repo.batches, isEmpty);
      scheduler.advance(const Duration(milliseconds: 1));
      await Future<void>.delayed(Duration.zero);
      expect(repo.batches, hasLength(1));
      expect(uploader.consecutiveFailures, 0);
      expect(uploader.pendingCount, 0);
      expect(store.saved, isEmpty);
    });

    test('backoff is capped', () {
      expect(uploader.backoffFor(1), const Duration(seconds: 1));
      expect(uploader.backoffFor(4), const Duration(seconds: 8));
      expect(uploader.backoffFor(30), const Duration(minutes: 5));
    });

    test('400 responses retain legacy pending events for visible recovery', () async {
      repo
        ..failuresRemaining = 1
        ..failure = const ApiException(statusCode: 400, code: 'bad_request', message: 'too many events');
      await uploader.enqueue('s1', _event('a'));
      final res = await uploader.flush();
      expect(res.ok, isFalse);
      expect(uploader.pendingCount, 1);
    });

    test('unsent events are restored from storage on start', () async {
      store.saved = [QueuedFeedback.fromJson(QueuedFeedback(sessionId: 's0', event: _event('old')).toJson())];
      final restored = FeedbackUploader(
        repository: repo,
        store: store,
        clock: clock,
        scheduler: scheduler,
        clientId: 'c',
      );
      await restored.start();
      expect(restored.pendingCount, 1);
      await restored.flush();
      expect(repo.batches.single.events.single.eventId, 'old');
      expect(repo.batches.single.events.single.deliveryId, 'dlv-old');
      expect(repo.batches.single.sessionId, 's0');
      await restored.dispose();
    });
  });
  group('FeedbackUploader transition barrier', () {
    for (final closeFirst in [true, false]) {
      test('restoration overlaps admitted exposure with close first=$closeFirst', () async {
        final clock = FakeClock();
        final scheduler = ManualScheduler(clock);
        final store = RestoringQueueStore();
        final repo = FakeFeedbackRepository();
        final uploader = FeedbackUploader(
          repository: repo,
          store: store,
          clock: clock,
          scheduler: scheduler,
          clientId: 'client',
          batchSize: 2,
        );
        final starting = uploader.start();
        final enqueue = uploader.enqueue('s-new', _event('new'));
        Future<void>? closing;
        if (closeFirst) closing = uploader.dispose();
        store.restored.complete([QueuedFeedback(sessionId: 's-old', event: _event('old'))]);
        await starting;
        await enqueue;
        if (!closeFirst) closing = uploader.dispose();
        await closing;
        await uploader.enqueue('late', _event('late'));
        scheduler.advance(const Duration(hours: 1));
        await Future<void>.delayed(Duration.zero);
        expect(repo.batches.expand((b) => b.events).any((e) => e.eventId == 'late'), false);
        if (closeFirst) {
          expect(repo.batches, isEmpty);
          expect(store.saved.map((q) => q.eventId).toSet(), {'old', 'new'});
        } else {
          expect(repo.batches.map((b) => b.sessionId).toSet(), {'s-old', 's-new'});
          expect(store.saved, isEmpty);
        }
      });
    }

    test('enqueue during restoration never overwrites restored events', () async {
      final clock = FakeClock();
      final store = RestoringQueueStore();
      final uploader = FeedbackUploader(
        repository: FakeFeedbackRepository(),
        store: store,
        clock: clock,
        scheduler: ManualScheduler(clock),
        clientId: 'client',
      );
      final enqueue = uploader.enqueue('new', _event('new'));
      store.restored.complete([QueuedFeedback(sessionId: 'old', event: _event('old'))]);
      await enqueue;
      expect(store.saved.map((q) => q.eventId).toSet(), {'old', 'new'});
      await uploader.dispose();
    });

    test('storage failure is visible to enqueue and shutdown barrier', () async {
      final clock = FakeClock();
      final uploader = FeedbackUploader(
        repository: FakeFeedbackRepository(),
        store: FailingQueueStore(),
        clock: clock,
        scheduler: ManualScheduler(clock),
        clientId: 'client',
      );
      await expectLater(uploader.enqueue('session', _event('pending')), throwsStateError);
      await expectLater(uploader.dispose(), throwsStateError);
      expect(uploader.pending, isEmpty);
    });
  });
}
