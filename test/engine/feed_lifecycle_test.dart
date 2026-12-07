// 刷流生命周期状态机测试：纯函数转移与副作用指令。

import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/engine/lifecycle/feed_lifecycle.dart';

/// 依次派发事件，返回最终状态与全部副作用。
(FeedState, List<FeedEffect>) _run(FeedState s, List<FeedEvent> events) {
  final effects = <FeedEffect>[];
  var state = s;
  for (final e in events) {
    final t = reduceFeed(state, e);
    state = t.state;
    effects.addAll(t.effects);
  }
  return (state, effects);
}

void main() {
  test('idle -> loading -> ready(0) emits fetch, exposure, window and prefetch check', () {
    var t = reduceFeed(const FeedIdle(), const FeedRequested());
    expect(t.state, isA<FeedLoading>());
    expect(t.effects, [const FetchFirstPage()]);

    t = reduceFeed(t.state, const PageLoaded(5));
    expect(t.state, const FeedReady(0));
    expect(t.effects, [const BeginExposure(0), const MoveWindow(0), const CheckPrefetch(0)]);
  });

  test('empty first page and failures', () {
    expect(reduceFeed(const FeedLoading(), const PageLoaded(0)).state, isA<FeedEmpty>());
    final err = reduceFeed(const FeedLoading(), const PageFailed('boom'));
    expect(err.state, const FeedError('boom'));
    final retry = reduceFeed(err.state, const RetryRequested());
    expect(retry.state, isA<FeedLoading>());
    expect(retry.effects, [const FetchFirstPage()]);
  });

  test('prefetch hit goes straight to playing (0-latency voice)', () {
    final t = reduceFeed(const FeedReady(2), const PrefetchHit(2));
    expect(t.state, const FeedPlaying(2));
    expect(t.effects, [const StartPlayback(2)]);
  });

  test('prefetch miss buffers, then plays when assets arrive or time out', () {
    final miss = reduceFeed(const FeedReady(2), const PrefetchMiss(2));
    expect(miss.state, const FeedBuffering(2));
    expect(miss.effects, [const AwaitAssets(2)]);
    final ready = reduceFeed(miss.state, const AssetsReady(2, timedOut: true));
    expect(ready.state, const FeedPlaying(2));
    expect(ready.effects, [const StartPlayback(2)]);
  });

  test('stale events for another index are ignored', () {
    expect(reduceFeed(const FeedReady(3), const PrefetchHit(2)).state, const FeedReady(3));
    expect(reduceFeed(const FeedBuffering(3), const AssetsReady(2)).state, const FeedBuffering(3));
    expect(reduceFeed(const FeedPlaying(3), const SpeechStarted(2)).state, const FeedPlaying(3));
  });

  test('speech start / loop completion drive speaking flag and loop recording', () {
    final (state, effects) = _run(const FeedPlaying(1), const [
      SpeechStarted(1),
      SpeechLoopCompleted(1),
      SpeechStarted(1),
    ]);
    expect(state, const FeedPlaying(1, speaking: true, loops: 1));
    expect(effects, [const RecordLoop()]);
  });

  test('full swipe: playing -> settling -> ready(next) ends previous exposure with direction', () {
    final (state, effects) = _run(const FeedPlaying(0, speaking: true), const [
      SwipeStarted(),
      SwipeSettled(toIndex: 1, velocity: 2.5),
    ]);
    expect(state, const FeedReady(1));
    expect(effects, [
      const EndExposure(direction: SwipeDirection.next, velocity: 2.5),
      const BeginExposure(1),
      const MoveWindow(1),
      const CheckPrefetch(1),
    ]);
  });

  test('swiping back reports direction previous', () {
    final t = reduceFeed(const FeedSettling(4, FeedPlaying(4)), const SwipeSettled(toIndex: 3, velocity: 1));
    expect(t.effects.first, const EndExposure(direction: SwipeDirection.previous, velocity: 1));
  });

  test('cancelled drag (or settle on same page) restores the previous state without feedback', () {
    const playing = FeedPlaying(2, speaking: true, loops: 1);
    expect(reduceFeed(const FeedSettling(2, playing), const SwipeCancelled()).state, playing);
    final same = reduceFeed(const FeedSettling(2, playing), const SwipeSettled(toIndex: 2, velocity: 0.1));
    expect(same.state, playing);
    expect(same.effects, isEmpty);
  });

  test('end card tracks a drag until it settles on the tail or a learning card', () {
    const end = FeedEnd(3);
    final drag = reduceFeed(end, const SwipeStarted());
    expect(drag.state, const FeedSettling(3, end));
    expect(drag.effects, isEmpty);
    expect(reduceFeed(drag.state, const AppPaused()).state, drag.state);
    expect(reduceFeed(drag.state, const SwipeCancelled()).state, same(end));

    final tail = reduceFeed(drag.state, const SwipeSettled(toIndex: 3, velocity: 0, atEnd: true));
    expect(tail.state, same(end));
    expect(tail.effects, isEmpty);
    for (final index in [2, 3]) {
      final arrival = reduceFeed(drag.state, SwipeSettled(toIndex: index, velocity: 0));
      expect(arrival.state, FeedReady(index));
      expect(arrival.effects, [BeginExposure(index), MoveWindow(index), CheckPrefetch(index)]);
    }
    expect(reduceFeed(drag.state, const FeedStopped()).effects, [const StopAudio(), const FlushFeedback()]);
  });

  test('audio events during a drag update the stashed state', () {
    const s = FeedSettling(2, FeedPlaying(2));
    final t = reduceFeed(s, const SpeechLoopCompleted(2));
    expect(t.state, const FeedSettling(2, FeedPlaying(2, loops: 1)));
    expect(t.effects, [const RecordLoop()]);
  });

  test('app pause / resume', () {
    const playing = FeedPlaying(1, speaking: true);
    final paused = reduceFeed(playing, const AppPaused());
    expect(paused.state, const FeedPaused(1, playing));
    expect(paused.effects, [const PauseAll(), const FlushFeedback()]);
    // 重复的 pause 事件被忽略
    expect(reduceFeed(paused.state, const AppPaused()).effects, isEmpty);
    final resumed = reduceFeed(paused.state, const AppResumed());
    expect(resumed.state, playing);
    expect(resumed.effects, [const ResumeAll()]);
  });

  test('paused paging advances exposure and keeps playback admission paused', () {
    const paused = FeedPaused(1, FeedPlaying(1));
    final next = reduceFeed(paused, const SwipeSettled(toIndex: 2, velocity: 1));
    expect(next.state, const FeedPaused(2, FeedReady(2)));
    expect(next.effects, [
      const EndExposure(direction: SwipeDirection.next, velocity: 1),
      const BeginExposure(2),
      const MoveWindow(2),
      const CheckPrefetch(2),
    ]);
  });

  test('stop ends exposure, stops audio and flushes', () {
    final t = reduceFeed(const FeedPlaying(3), const FeedStopped());
    expect(t.state, isA<FeedIdle>());
    expect(t.effects, [
      const EndExposure(direction: SwipeDirection.none, velocity: 0),
      const StopAudio(),
      const FlushFeedback(),
    ]);
    expect(reduceFeed(const FeedLoading(), const FeedStopped()).effects, [const StopAudio(), const FlushFeedback()]);
  });

  test('programmatic settle without drag start still transitions', () {
    final t = reduceFeed(const FeedBuffering(0), const SwipeSettled(toIndex: 1, velocity: 0));
    expect(t.state, const FeedReady(1));
  });
}
