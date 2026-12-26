/// 无感行为埋点采集器（Implicit Feedback Tracker）。
///
/// 每张卡片的一次曝光是一个会话：`begin` → 若干微交互标记 → `end` 产出一条
/// [ImplicitFeedback]。学习者只在想说明没记住时才需要按按钮，其余信号由操作推断。
///
/// 计时使用单调时钟，并扣除 App 处于后台的时间。
library;

import '../../core/clock.dart';
import '../../domain/entities/community.dart';
import '../../domain/entities/feedback.dart';

/// 生成事件 ID 的函数（生产环境为 UUID v4）。
typedef EventIdGenerator = String Function();

class _Exposure {
  _Exposure({required this.cardId, this.deliveryId, required this.slot, required this.shownAt, required this.startMs});

  final String cardId;
  final String? deliveryId;
  final int slot;
  DateTime shownAt;
  final int startMs;
  int pausedTotalMs = 0;
  int? pausedAtMs;
  int loopCount = 0;
  bool flipped = false;
  bool doubleTapped = false;
  bool longPressed = false;
  bool muted = false;
  bool recallFailed = false;

  bool get answered => flipped || recallFailed;

  /// 接着撤回的那次作答继续，保留当时已经发生的操作和停留时间。
  void resume(ImplicitFeedback answer) {
    shownAt = answer.shownAt;
    pausedTotalMs -= answer.dwellTimeMs;
    loopCount = answer.loopCount;
    flipped = answer.flipped;
    longPressed = answer.longPressed;
    muted = muted || answer.muted;
  }
}

/// 曝光埋点采集器。
class ImplicitFeedbackTracker {
  /// 构造采集器。
  ImplicitFeedbackTracker({required Clock clock, required EventIdGenerator newEventId})
    : _clock = clock,
      _newEventId = newEventId;

  final Clock _clock;
  final EventIdGenerator _newEventId;
  _Exposure? _current;
  bool _globalMuted = false;

  /// 是否有进行中的曝光。
  bool get isActive => _current != null;

  /// 当前曝光的卡片 ID。
  String? get currentCardId => _current?.cardId;

  /// 本次曝光是否已看过答案或做过标记。
  bool get answerSeen => _current?.answered ?? false;

  /// 当前曝光的 slot。
  int? get currentSlot => _current?.slot;

  /// 公开预览不分配曝光身份；离开的学习卡仍按原回执结算。
  ImplicitFeedback? beginItem(MixedFeedItem entry) => switch (entry) {
    MixedLearningItem(:final learning) => begin(
      cardId: learning.card.id,
      slot: learning.slot,
      deliveryId: learning.deliveryId,
    ),
    MixedCommunityPreview() => end(direction: SwipeDirection.none, velocity: 0),
  };

  /// 撤回答案后接着原来的曝光继续；「没记住」由学习者重新决定。
  void resumeAnswer(ImplicitFeedback answer) {
    final current = _current;
    if (current != null && current.cardId == answer.cardId && current.slot == answer.slot) current.resume(answer);
  }

  /// 开始一次曝光；若上一次曝光未结束，会以 `none` 方向结束并返回其埋点。
  ImplicitFeedback? begin({required String cardId, required int slot, String? deliveryId}) {
    final previous = _current == null ? null : end(direction: SwipeDirection.none, velocity: 0);
    _current = _Exposure(
      cardId: cardId,
      deliveryId: deliveryId,
      slot: slot,
      shownAt: _clock.nowUtc(),
      startMs: _clock.monotonicMs(),
    )..muted = _globalMuted;
    return previous;
  }

  /// 退役未提交曝光，不分配事件 ID，也不推断评分。
  void discard() => _current = null;

  /// 用户翻转查看背面。
  void markFlipped() => _current?.flipped = true;

  /// 用户双击点赞 / 加入重点记忆库。
  void markDoubleTapped() => _current?.doubleTapped = true;

  /// 用户长按呼出 AI 解析。
  void markLongPressed() => _current?.longPressed = true;

  /// 学习者标记或撤销「没记住」；没有进行中的曝光时返回 false。
  bool markRecallFailed(bool failed) {
    final current = _current;
    if (current == null) return false;
    current.recallFailed = failed;
    return true;
  }

  /// TTS 完整播完一遍。
  void markLoopCompleted() => _current?.loopCount++;

  /// 静音状态变化；曝光期间任意时刻静音即记为 `muted = true`。
  void setMuted(bool muted) {
    _globalMuted = muted;
    if (muted) {
      _current?.muted = true;
    }
  }

  /// App 进入后台：暂停计时。
  void pause() {
    final c = _current;
    if (c != null && c.pausedAtMs == null) {
      c.pausedAtMs = _clock.monotonicMs();
    }
  }

  /// App 回到前台：恢复计时。
  void resume() {
    final c = _current;
    final pausedAt = c?.pausedAtMs;
    if (c != null && pausedAt != null) {
      c.pausedTotalMs += _clock.monotonicMs() - pausedAt;
      c.pausedAtMs = null;
    }
  }

  /// 当前曝光已停留的毫秒数（扣除后台时间）。
  int currentDwellMs() {
    final c = _current;
    if (c == null) {
      return 0;
    }
    final now = c.pausedAtMs ?? _clock.monotonicMs();
    final dwell = now - c.startMs - c.pausedTotalMs;
    return dwell < 0 ? 0 : dwell;
  }

  /// 结束当前曝光并产出埋点；无进行中曝光时返回 null。
  ///
  /// [velocity] 为划走速度（视口高度/秒，取绝对值）。
  ImplicitFeedback? end({required SwipeDirection direction, required double velocity}) {
    final c = _current;
    if (c == null) {
      return null;
    }
    final dwell = currentDwellMs();
    _current = null;
    // 没有停留的卡片不算看过；已经看了答案的作答不能因为没有计时而丢失。
    if (dwell == 0 && !c.answered) return null;
    return ImplicitFeedback(
      eventId: _newEventId(),
      cardId: c.cardId,
      deliveryId: c.deliveryId,
      slot: c.slot,
      shownAt: c.shownAt,
      dwellTimeMs: dwell == 0 ? 1 : dwell,
      loopCount: c.loopCount,
      swipeVelocity: velocity.abs(),
      swipeDirection: direction,
      flipped: c.flipped,
      doubleTapped: c.doubleTapped,
      longPressed: c.longPressed,
      muted: c.muted,
      recallFailed: c.recallFailed,
    );
  }

  /// 将像素速度换算为“视口高度/秒”。
  static double viewportsPerSecond(double pixelsPerSecond, double viewportHeight) {
    if (viewportHeight <= 0) {
      return 0;
    }
    return (pixelsPerSecond / viewportHeight).abs();
  }
}
