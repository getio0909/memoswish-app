/// 无感行为埋点协议模型（镜像 `memoswish-protocol/src/feedback.rs`）。
library;

import '../../core/json.dart';
import 'library.dart';

/// 卡片离开视口的方向。
enum SwipeDirection {
  /// 上滑到下一张。
  next,

  /// 下滑回到上一张。
  previous,

  /// 未滑动离开（切后台、会话结束等）。
  none;

  /// 协议字符串。
  String get wire => name;

  /// 从协议字符串解析；缺失或未知值回退为 [next]（与服务端 serde 默认值一致）。
  static SwipeDirection fromWire(String? value) =>
      SwipeDirection.values.firstWhere((e) => e.wire == value, orElse: () => SwipeDirection.next);
}

/// 单张卡片的一次曝光埋点。
class ImplicitFeedback {
  /// 构造埋点。
  const ImplicitFeedback({
    required this.eventId,
    this.deliveryId,
    required this.cardId,
    required this.slot,
    required this.shownAt,
    required this.dwellTimeMs,
    required this.loopCount,
    required this.swipeVelocity,
    this.swipeDirection = SwipeDirection.next,
    this.flipped = false,
    this.doubleTapped = false,
    this.longPressed = false,
    this.muted = false,
    this.recallFailed = false,
  });

  /// 从 JSON 解析。
  factory ImplicitFeedback.fromJson(JsonMap json) => ImplicitFeedback(
    eventId: json.reqString('event_id'),
    deliveryId: json.optString('delivery_id'),
    cardId: json.reqString('card_id'),
    slot: json.reqInt('slot'),
    shownAt: json.reqDateTime('shown_at'),
    dwellTimeMs: json.reqInt('dwell_time_ms'),
    loopCount: json.reqInt('loop_count'),
    swipeVelocity: json.reqDouble('swipe_velocity'),
    swipeDirection: SwipeDirection.fromWire(json.optString('swipe_direction')),
    flipped: json.boolOr('flipped', false),
    doubleTapped: json.boolOr('double_tapped', false),
    longPressed: json.boolOr('long_pressed', false),
    muted: json.boolOr('muted', false),
    recallFailed: json.boolOr('recall_failed', false),
  );

  /// 客户端生成的 UUID，服务端据此幂等去重。
  final String eventId;

  /// 原始投递身份，随队列持久化与重试保留。
  final String? deliveryId;

  /// 卡片 ID。
  final String cardId;

  /// 信息流 slot（原样回传）。
  final int slot;

  /// 卡片出现时间（UTC）。
  final DateTime shownAt;

  /// 停留时长（毫秒）。
  final int dwellTimeMs;

  /// TTS 完播循环次数。
  final int loopCount;

  /// 划走速度（视口高度/秒）。
  final double swipeVelocity;

  /// 划走方向。
  final SwipeDirection swipeDirection;

  /// 是否翻转查看背面。
  final bool flipped;

  /// 是否双击点赞。
  final bool doubleTapped;

  /// 是否长按呼出 AI 解析。
  final bool longPressed;

  /// 曝光期间是否静音。
  final bool muted;

  /// 学习者主动表示没记住；未标记时不写入，旧队列与旧服务端的载荷不变。
  final bool recallFailed;

  /// 序列化为 JSON。
  JsonMap toJson() => {
    'card_id': cardId,
    'double_tapped': doubleTapped,
    'dwell_time_ms': dwellTimeMs,
    'event_id': eventId,
    if (deliveryId != null) 'delivery_id': deliveryId,
    'flipped': flipped,
    'long_pressed': longPressed,
    'loop_count': loopCount,
    'muted': muted,
    if (recallFailed) 'recall_failed': true,
    'shown_at': formatRfc3339(shownAt),
    'slot': slot,
    'swipe_direction': swipeDirection.wire,
    'swipe_velocity': swipeVelocity,
  };
}

/// `POST /v1/feedback` 请求体。
class FeedbackBatch {
  /// 构造批次。
  const FeedbackBatch({required this.sessionId, required this.clientId, required this.sentAt, required this.events});

  /// 从 JSON 解析。
  factory FeedbackBatch.fromJson(JsonMap json) => FeedbackBatch(
    sessionId: json.reqString('session_id'),
    clientId: json.reqString('client_id'),
    sentAt: json.reqDateTime('sent_at'),
    events: json.objectList('events', ImplicitFeedback.fromJson),
  );

  /// 刷流会话 ID。
  final String sessionId;

  /// 客户端安装 ID。
  final String clientId;

  /// 发送时间。
  final DateTime sentAt;

  /// 埋点事件（≤200 条）。
  final List<ImplicitFeedback> events;

  /// 序列化为 JSON。
  JsonMap toJson() => {
    'client_id': clientId,
    'events': events.map((e) => e.toJson()).toList(),
    'sent_at': formatRfc3339(sentAt),
    'session_id': sessionId,
  };
}

/// 被服务端拒收的事件。
class RejectedEvent {
  /// 构造拒收记录。
  const RejectedEvent({required this.eventId, required this.reason});

  /// 从 JSON 解析。
  factory RejectedEvent.fromJson(JsonMap json) =>
      RejectedEvent(eventId: json.reqString('event_id'), reason: json.reqString('reason'));

  /// 事件 ID。
  final String eventId;

  /// 拒收原因。
  final String reason;

  /// 序列化为 JSON。
  JsonMap toJson() => {'event_id': eventId, 'reason': reason};
}

/// `POST /v1/feedback` 响应。
class FeedbackAck {
  /// 构造回执。
  const FeedbackAck({required this.accepted, required this.duplicates, this.rejected = const [], this.receipts});

  /// 从 JSON 解析。
  factory FeedbackAck.fromJson(JsonMap json) => FeedbackAck(
    receipts: json['receipts'] == null ? null : json.objectList('receipts', FeedbackReceipt.fromJson),
    accepted: json.reqInt('accepted'),
    duplicates: json.reqInt('duplicates'),
    rejected: json.objectList('rejected', RejectedEvent.fromJson),
  );

  /// 接收条数。
  final int accepted;

  /// 重复条数（幂等去重）。
  final int duplicates;

  /// 拒收列表。
  final List<RejectedEvent> rejected;
  final List<FeedbackReceipt>? receipts;

  /// 序列化为 JSON。
  JsonMap toJson() => {
    if (receipts != null) 'receipts': receipts!.map((r) => r.toJson()).toList(),
    'accepted': accepted,
    'duplicates': duplicates,
    'rejected': rejected.map((r) => r.toJson()).toList(),
  };
}
