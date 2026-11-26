import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/domain/ports/learning_store.dart';
import 'package:memoswish/engine/feedback/feedback_uploader.dart';
import 'package:memoswish/engine/feedback/pending_favorites.dart';

import '../support/fakes.dart';

ImplicitFeedback _event(int id) => ImplicitFeedback(
  eventId: 'e$id',
  cardId: 'c$id',
  slot: id,
  shownAt: DateTime.utc(2026),
  dwellTimeMs: 1,
  loopCount: 0,
  swipeVelocity: 0,
  swipeDirection: SwipeDirection.next,
  doubleTapped: true,
);

class _Rejected extends FakeFeedbackRepository {
  @override
  Future<FeedbackAck> submit(FeedbackBatch batch) async => FeedbackAck(
    accepted: 0,
    duplicates: 0,
    rejected: [for (final event in batch.events) RejectedEvent(eventId: event.eventId, reason: 'invalid card')],
  );
}

void main() {
  for (final reject in [false, true]) {
    test(
      'projection preserves accepted queue on capacity rejection, restart and ${reject ? 'rejection' : 'ACK'}',
      () async {
        final clock = FakeClock();
        final store = MemoryFeedbackQueueStore();
        final uploader = FeedbackUploader(
          repository: reject ? _Rejected() : FakeFeedbackRepository(),
          store: store,
          clock: clock,
          scheduler: ManualScheduler(clock),
          clientId: 'test',
          batchSize: 100,
          maxQueueLength: 2,
        );
        final projection = PendingFavorites(capacity: 2);
        for (var i = 0; i < 3; i++) {
          projection.mark(testCard('c$i'), uploader.pending);
          projection.admit(_event(i));
          projection.endExposure();
          if (i == 2) {
            await expectLater(uploader.enqueue('s', _event(i)), throwsA(isA<LearningStoreException>()));
          } else {
            await uploader.enqueue('s', _event(i));
          }
          projection.settled('e$i');
        }
        expect(projection.snapshot(uploader.pending).keys, ['c0', 'c1']);
        final restored = PendingFavorites(capacity: 2).snapshot(store.saved);
        expect(restored.keys, ['c0', 'c1']);
        expect(restored.values, everyElement(isNull));
        await uploader.flush();
        expect(projection.snapshot(uploader.pending), isEmpty);
        await uploader.dispose();
      },
    );
  }
  test('active exposure is retained alongside a bounded pending queue', () {
    final projection = PendingFavorites(capacity: 2);
    final queue = [for (var i = 0; i < 4; i++) QueuedFeedback(sessionId: 's', event: _event(i))];
    projection.mark(testCard('active'), queue);
    expect(projection.snapshot(queue).keys, ['c2', 'c3', 'active']);
    projection.beginExposure();
    expect(projection.snapshot(queue).keys, ['c2', 'c3']);
  });
  test('ending retains an admission until it reaches the queue without another exposure', () {
    final projection = PendingFavorites(capacity: 2);
    final event = _event(0);
    projection.mark(testCard('c0'), []);
    projection.admit(event);
    projection.endExposure();
    expect(projection.snapshot([]).keys, ['c0']);
    final queue = [QueuedFeedback(sessionId: 's', event: event)];
    projection.settled(event.eventId);
    expect(projection.snapshot(queue).keys, ['c0']);
    expect(projection.snapshot([]), isEmpty);
  });
}
