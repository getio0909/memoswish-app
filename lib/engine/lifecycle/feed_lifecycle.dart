/// 刷流生命周期状态机（FeedLifecycle）。
///
/// 把“滑动切换 → 预加载命中/未命中 → 双轨混音闪避 → 字幕同步 → 埋点上报”
/// 建模为显式的状态、事件与副作用指令。[reduceFeed] 是纯函数，
/// 表现层控制器只负责：派发事件 → 执行返回的 [FeedEffect]。
///
/// ```text
/// Idle ─FeedRequested→ Loading ─PageLoaded→ Ready(i) ─PrefetchHit→ Playing(i)
///                         │                    └─PrefetchMiss→ Buffering(i) ─AssetsReady/Timeout→ Playing(i)
///                         └─PageFailed→ Error ─Retry→ Loading
/// Playing(i) ─SwipeStarted→ Settling(i) ─SwipeSettled(j)→ Ready(j)   (上一张卡产出埋点)
///                               └─SwipeCancelled→ Playing(i)
/// 任意卡片状态 ─AppPaused→ Paused(i) ─AppResumed→ 原状态
/// ```
library;

import '../../domain/entities/feedback.dart';

// ───────────────────────────── 状态 ─────────────────────────────

/// 生命周期状态基类。
sealed class FeedState {
  const FeedState();

  /// 当前卡片下标（无卡片时为 null）。
  int? get index => null;
}

/// 初始空闲。
final class FeedIdle extends FeedState {
  /// 构造。
  const FeedIdle();

  @override
  String toString() => 'Idle';
}

/// 正在拉取首页。
final class FeedLoading extends FeedState {
  /// 构造。
  const FeedLoading();

  @override
  String toString() => 'Loading';
}

/// 服务端没有可刷的卡片。
final class FeedEmpty extends FeedState {
  /// 构造。
  const FeedEmpty();

  @override
  String toString() => 'Empty';
}

/// 卡片已上屏，正在检查预加载是否命中。
final class FeedReady extends FeedState {
  /// 构造。
  const FeedReady(this.index);

  @override
  final int index;

  @override
  bool operator ==(Object other) => other is FeedReady && other.index == index;

  @override
  int get hashCode => Object.hash('ready', index);

  @override
  String toString() => 'Ready($index)';
}

/// 预加载未命中，等待资产。
final class FeedBuffering extends FeedState {
  /// 构造。
  const FeedBuffering(this.index);

  @override
  final int index;

  @override
  bool operator ==(Object other) => other is FeedBuffering && other.index == index;

  @override
  int get hashCode => Object.hash('buffering', index);

  @override
  String toString() => 'Buffering($index)';
}

/// 正在播放（BGM + TTS 混音，[speaking] 时 BGM 处于闪避、字幕高亮推进）。
final class FeedPlaying extends FeedState {
  /// 构造。
  const FeedPlaying(this.index, {this.speaking = false, this.loops = 0});

  @override
  final int index;

  /// TTS 是否正在发声。
  final bool speaking;

  /// 已完成的朗读循环次数。
  final int loops;

  /// 复制并修改。
  FeedPlaying copyWith({bool? speaking, int? loops}) =>
      FeedPlaying(index, speaking: speaking ?? this.speaking, loops: loops ?? this.loops);

  @override
  bool operator ==(Object other) =>
      other is FeedPlaying && other.index == index && other.speaking == speaking && other.loops == loops;

  @override
  int get hashCode => Object.hash('playing', index, speaking, loops);

  @override
  String toString() => 'Playing($index, speaking=$speaking, loops=$loops)';
}

/// 用户手指正在拖动页面（尚未决定是否切卡）。
final class FeedSettling extends FeedState {
  /// 构造。
  const FeedSettling(this.index, this.resumeTo);

  @override
  final int index;

  /// 若取消滑动应回到的状态。
  final FeedState resumeTo;

  @override
  bool operator ==(Object other) => other is FeedSettling && other.index == index && other.resumeTo == resumeTo;

  @override
  int get hashCode => Object.hash('settling', index, resumeTo);

  @override
  String toString() => 'Settling($index)';
}

/// 已到达本轮信息流的末尾。
final class FeedEnd extends FeedState {
  const FeedEnd(this.index);

  @override
  final int index;
}

/// 音频暂不可播放，页面仍可滑动。
final class FeedPaused extends FeedState {
  /// 构造。
  const FeedPaused(this.index, this.resumeTo);

  @override
  final int index;

  /// 回到前台后恢复的状态。
  final FeedState resumeTo;

  @override
  bool operator ==(Object other) => other is FeedPaused && other.index == index && other.resumeTo == resumeTo;

  @override
  int get hashCode => Object.hash('paused', index, resumeTo);

  @override
  String toString() => 'Paused($index)';
}

/// 错误（首屏加载失败等）。
final class FeedError extends FeedState {
  /// 构造。
  const FeedError(this.message);

  /// 英文错误描述。
  final String message;

  @override
  bool operator ==(Object other) => other is FeedError && other.message == message;

  @override
  int get hashCode => Object.hash('error', message);

  @override
  String toString() => 'Error($message)';
}

// ───────────────────────────── 事件 ─────────────────────────────

/// 生命周期事件基类。
sealed class FeedEvent {
  const FeedEvent();
}

/// 请求开始刷流（进入信息流页面）。
final class FeedRequested extends FeedEvent {
  /// 构造。
  const FeedRequested();
}

/// 首屏先显示本机内容，当前政策确认后由控制器另行启动网络请求。
final class StartupRequested extends FeedEvent {
  const StartupRequested(this.cachedCount);
  final int cachedCount;
}

/// 首页加载成功。
final class PageLoaded extends FeedEvent {
  /// 构造。
  const PageLoaded(this.itemCount);

  /// 已加载卡片总数。
  final int itemCount;
}

/// 首页加载失败。
final class PageFailed extends FeedEvent {
  /// 构造。
  const PageFailed(this.message);

  /// 英文错误描述。
  final String message;
}

/// 从错误 / 空状态重试。
final class RetryRequested extends FeedEvent {
  /// 构造。
  const RetryRequested();
}

/// 用户开始拖动。
final class SwipeStarted extends FeedEvent {
  /// 构造。
  const SwipeStarted();
}

/// 拖动结束但仍停留在原卡。
final class SwipeCancelled extends FeedEvent {
  /// 构造。
  const SwipeCancelled();
}

/// 页面吸附到新卡片。
final class SwipeSettled extends FeedEvent {
  /// 构造。
  const SwipeSettled({required this.toIndex, required this.velocity, this.atEnd = false});

  /// 目标下标。
  final int toIndex;
  final bool atEnd;

  /// 划走速度（视口高度/秒）。
  final double velocity;
}

/// 预加载命中。
final class PrefetchHit extends FeedEvent {
  /// 构造。
  const PrefetchHit(this.index);

  /// 卡片下标。
  final int index;
}

/// 预加载未命中。
final class PrefetchMiss extends FeedEvent {
  /// 构造。
  const PrefetchMiss(this.index);

  /// 卡片下标。
  final int index;
}

/// 未命中后资产已就绪或等待超时，混音器仍要求校验后的文件。
final class AssetsReady extends FeedEvent {
  /// 构造。
  const AssetsReady(this.index, {this.timedOut = false});

  /// 卡片下标。
  final int index;

  /// 是否超时。
  final bool timedOut;
}

/// TTS 开始发声。
final class SpeechStarted extends FeedEvent {
  /// 构造。
  const SpeechStarted(this.index);

  /// 卡片下标。
  final int index;
}

/// TTS 播完一遍。
final class SpeechLoopCompleted extends FeedEvent {
  /// 构造。
  const SpeechLoopCompleted(this.index);

  /// 卡片下标。
  final int index;
}

/// 一遍朗读因中断失去完整性，结束时只清除发声状态。
final class SpeechEnded extends FeedEvent {
  const SpeechEnded(this.index);
  final int index;
}

/// App 进入后台。
final class AppPaused extends FeedEvent {
  /// 构造。
  const AppPaused();
}

/// App 回到前台。
final class AppResumed extends FeedEvent {
  /// 构造。
  const AppResumed();
}

/// 停止刷流（登出 / 离开页面）。
final class FeedStopped extends FeedEvent {
  /// 构造。
  const FeedStopped();
}

// ───────────────────────────── 副作用 ─────────────────────────────

/// 副作用指令基类（由表现层控制器执行）。
sealed class FeedEffect {
  const FeedEffect();
}

/// 拉取首页。
final class FetchFirstPage extends FeedEffect {
  /// 构造。
  const FetchFirstPage();

  @override
  bool operator ==(Object other) => other is FetchFirstPage;

  @override
  int get hashCode => (FetchFirstPage).hashCode;
}

/// 结束上一张卡的曝光并产出埋点。
final class EndExposure extends FeedEffect {
  /// 构造。
  const EndExposure({required this.direction, required this.velocity});

  /// 离开方向。
  final SwipeDirection direction;

  /// 划走速度。
  final double velocity;

  @override
  bool operator ==(Object other) => other is EndExposure && other.direction == direction && other.velocity == velocity;

  @override
  int get hashCode => Object.hash(direction, velocity);
}

/// 开始新卡的曝光计时。
final class BeginExposure extends FeedEffect {
  /// 构造。
  const BeginExposure(this.index);

  /// 卡片下标。
  final int index;

  @override
  bool operator ==(Object other) => other is BeginExposure && other.index == index;

  @override
  int get hashCode => Object.hash('begin', index);
}

/// 移动预加载窗口（并在需要时拉取下一页）。
final class MoveWindow extends FeedEffect {
  /// 构造。
  const MoveWindow(this.index);

  /// 卡片下标。
  final int index;

  @override
  bool operator ==(Object other) => other is MoveWindow && other.index == index;

  @override
  int get hashCode => Object.hash('window', index);
}

/// 检查预加载命中情况（控制器随后派发 [PrefetchHit] / [PrefetchMiss]）。
final class CheckPrefetch extends FeedEffect {
  /// 构造。
  const CheckPrefetch(this.index);

  /// 卡片下标。
  final int index;

  @override
  bool operator ==(Object other) => other is CheckPrefetch && other.index == index;

  @override
  int get hashCode => Object.hash('check', index);
}

/// 等待资产就绪（控制器随后派发 [AssetsReady]）。
final class AwaitAssets extends FeedEffect {
  /// 构造。
  const AwaitAssets(this.index);

  /// 卡片下标。
  final int index;

  @override
  bool operator ==(Object other) => other is AwaitAssets && other.index == index;

  @override
  int get hashCode => Object.hash('await', index);
}

/// 进入卡片的双轨混音（重启 TTS、按策略处理 BGM、设置闪避参数）。
final class StartPlayback extends FeedEffect {
  /// 构造。
  const StartPlayback(this.index);

  /// 卡片下标。
  final int index;

  @override
  bool operator ==(Object other) => other is StartPlayback && other.index == index;

  @override
  int get hashCode => Object.hash('play', index);
}

/// 记录一次朗读循环（埋点 loop_count）。
final class RecordLoop extends FeedEffect {
  /// 构造。
  const RecordLoop();

  @override
  bool operator ==(Object other) => other is RecordLoop;

  @override
  int get hashCode => (RecordLoop).hashCode;
}

/// 暂停音频与曝光计时。
final class PauseAll extends FeedEffect {
  /// 构造。
  const PauseAll();

  @override
  bool operator ==(Object other) => other is PauseAll;

  @override
  int get hashCode => (PauseAll).hashCode;
}

/// 恢复音频与曝光计时。
final class ResumeAll extends FeedEffect {
  /// 构造。
  const ResumeAll();

  @override
  bool operator ==(Object other) => other is ResumeAll;

  @override
  int get hashCode => (ResumeAll).hashCode;
}

/// 停止全部音频。
final class StopAudio extends FeedEffect {
  /// 构造。
  const StopAudio();

  @override
  bool operator ==(Object other) => other is StopAudio;

  @override
  int get hashCode => (StopAudio).hashCode;
}

/// 立即上报埋点队列。
final class FlushFeedback extends FeedEffect {
  /// 构造。
  const FlushFeedback();

  @override
  bool operator ==(Object other) => other is FlushFeedback;

  @override
  int get hashCode => (FlushFeedback).hashCode;
}

/// 一次状态转移的结果。
class FeedTransition {
  /// 构造转移结果。
  const FeedTransition(this.state, [this.effects = const []]);

  /// 新状态。
  final FeedState state;

  /// 需要执行的副作用（按顺序）。
  final List<FeedEffect> effects;
}

// ───────────────────────────── 转移函数 ─────────────────────────────

/// 纯函数：根据当前状态与事件计算新状态和副作用。未定义的组合保持原状态。
FeedTransition reduceFeed(FeedState state, FeedEvent event) {
  // 全局事件：停止
  if (event is FeedStopped) {
    final hadCard = switch (state) {
      FeedEnd() || FeedSettling(resumeTo: FeedEnd()) => false,
      _ => state.index != null,
    };
    return FeedTransition(const FeedIdle(), [
      if (hadCard) const EndExposure(direction: SwipeDirection.none, velocity: 0),
      const StopAudio(),
      const FlushFeedback(),
    ]);
  }

  switch (state) {
    case FeedIdle():
      if (event is StartupRequested) {
        return event.cachedCount == 0 ? const FeedTransition(FeedLoading()) : _arrive(0, const []);
      }
      if (event is FeedRequested) {
        return const FeedTransition(FeedLoading(), [FetchFirstPage()]);
      }
    case FeedLoading():
      if (event is PageLoaded) {
        if (event.itemCount <= 0) {
          return const FeedTransition(FeedEmpty());
        }
        return _arrive(0, const []);
      }
      if (event is PageFailed) {
        return FeedTransition(FeedError(event.message));
      }
    case FeedEmpty():
    case FeedError():
      if (event is RetryRequested || event is FeedRequested) {
        return const FeedTransition(FeedLoading(), [FetchFirstPage()]);
      }
    case FeedReady(:final index):
      if (event is PrefetchHit && event.index == index) {
        return FeedTransition(FeedPlaying(index), [StartPlayback(index)]);
      }
      if (event is PrefetchMiss && event.index == index) {
        return FeedTransition(FeedBuffering(index), [AwaitAssets(index)]);
      }
      return _common(state, event);
    case FeedBuffering(:final index):
      if (event is AssetsReady && event.index == index) {
        return FeedTransition(FeedPlaying(index), [StartPlayback(index)]);
      }
      return _common(state, event);
    case FeedPlaying(:final index):
      if (event is SpeechEnded && event.index == index) {
        return FeedTransition(state.copyWith(speaking: false));
      }
      if (event is SpeechStarted && event.index == index) {
        return FeedTransition(state.copyWith(speaking: true));
      }
      if (event is SpeechLoopCompleted && event.index == index) {
        return FeedTransition(state.copyWith(speaking: false, loops: state.loops + 1), const [RecordLoop()]);
      }
      return _common(state, event);
    case FeedSettling(:final index, :final resumeTo):
      if (event is SwipeCancelled) {
        return FeedTransition(resumeTo);
      }
      if (event is SwipeSettled) {
        return _settle(index, event, sameIndex: resumeTo);
      }
      // 拖动过程中音频照常进行：把播放类事件转交给被暂存的状态
      if (event is SpeechStarted ||
          event is SpeechEnded ||
          event is SpeechLoopCompleted ||
          event is AssetsReady ||
          event is PrefetchHit ||
          event is PrefetchMiss) {
        final inner = reduceFeed(resumeTo, event);
        return FeedTransition(FeedSettling(index, inner.state), inner.effects);
      }
      if (event is AppPaused && resumeTo is! FeedEnd) {
        return FeedTransition(FeedPaused(index, resumeTo), const [PauseAll(), FlushFeedback()]);
      }
    case FeedEnd(:final index):
      if (event is SwipeStarted) {
        return FeedTransition(FeedSettling(index, state));
      }
      if (event is SwipeSettled) {
        return _settle(index, event, sameIndex: state);
      }
    case FeedPaused(:final index, :final resumeTo):
      if (event is SwipeSettled) {
        final next = _settle(index, event, sameIndex: resumeTo);
        if (next.state is FeedEnd) return next;
        return FeedTransition(FeedPaused(event.toIndex, next.state), next.effects);
      }
      if (event is AppResumed) {
        return FeedTransition(resumeTo, const [ResumeAll()]);
      }
      if (event is AssetsReady || event is PrefetchHit || event is PrefetchMiss) {
        final inner = reduceFeed(resumeTo, event);
        return FeedTransition(FeedPaused(state.index, inner.state), inner.effects);
      }
  }
  return FeedTransition(state);
}

// 处于某张卡片上时共有的转移：拖动、直接吸附（程序化翻页）、切后台
FeedTransition _common(FeedState state, FeedEvent event) {
  final index = state.index!;
  if (event is SwipeStarted) {
    return FeedTransition(FeedSettling(index, state));
  }
  if (event is SwipeSettled) {
    return _settle(index, event, sameIndex: state);
  }
  if (event is AppPaused) {
    return FeedTransition(FeedPaused(index, state), const [PauseAll(), FlushFeedback()]);
  }
  return FeedTransition(state);
}

// 吸附到新卡：结束上一张卡曝光并“到达”新卡；吸附回原卡则恢复 [sameIndex]
FeedTransition _settle(int from, SwipeSettled event, {required FeedState sameIndex}) {
  // 尾页没有曝光；续页可在原下标接纳，仍以吸附结果为准。
  if (sameIndex is FeedEnd) {
    if (!event.atEnd) return _arrive(event.toIndex, const []);
    return FeedTransition(event.toIndex == from ? sameIndex : FeedEnd(event.toIndex));
  }
  if (event.toIndex == from) {
    return FeedTransition(sameIndex);
  }
  final direction = event.toIndex > from ? SwipeDirection.next : SwipeDirection.previous;
  final end = EndExposure(direction: direction, velocity: event.velocity);
  if (event.atEnd) return FeedTransition(FeedEnd(event.toIndex), [end, const StopAudio(), MoveWindow(event.toIndex)]);
  return _arrive(event.toIndex, [end]);
}

FeedTransition _arrive(int index, List<FeedEffect> before) =>
    FeedTransition(FeedReady(index), [...before, BeginExposure(index), MoveWindow(index), CheckPrefetch(index)]);
