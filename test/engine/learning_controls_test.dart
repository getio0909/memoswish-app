import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/engine/feedback/implicit_feedback_tracker.dart';

import '../support/fakes.dart';

void main() {
  test('Hide discards only the active exposure without manufacturing feedback', () {
    final clock = FakeClock();
    var seq = 0;
    final tracker = ImplicitFeedbackTracker(clock: clock, newEventId: () => 'event-${++seq}');
    tracker.begin(cardId: 'a', slot: 0);
    clock.advance(const Duration(seconds: 1));
    tracker.markLoopCompleted();
    final queued = tracker.end(direction: SwipeDirection.next, velocity: 1);
    expect(queued, isNotNull);
    tracker.begin(cardId: 'b', slot: 1);
    tracker.markFlipped();
    tracker.markLoopCompleted();
    tracker.discard();
    expect(tracker.isActive, false);
    expect(tracker.end(direction: SwipeDirection.none, velocity: 0), isNull);
    expect(seq, 1);
    expect(queued!.cardId, 'a');
    expect(tracker.begin(cardId: 'c', slot: 2), isNull);
  });
}
