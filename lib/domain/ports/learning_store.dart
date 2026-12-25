/// 事务学习待办；成功只表示本机提交，不能推断服务端调度。
library;

import '../entities/feedback.dart';
import '../entities/library.dart';
import '../entities/session.dart';
import '../repositories/repositories.dart';

enum LearningStoreFailure { capacity, conflict, busy, full, readOnly, corrupt, schema, unavailable, retired }

class LearningStoreException implements Exception {
  const LearningStoreException(this.kind);
  final LearningStoreFailure kind;
  @override
  String toString() => 'Learning storage failure: ${kind.name}';
}

class DeliveryStatus {
  const DeliveryStatus(this.eventId, this.state, this.disposition);
  final String eventId;
  final String state;
  final String? disposition;
}

abstract interface class LearningOutbox implements FeedbackQueueStore {
  Future<void> enqueue(QueuedFeedback item);
  Future<List<QueuedFeedback>> pendingBatch({String? afterEventId, int limit = 200});
  Future<void> settle(List<QueuedFeedback> items, FeedbackAck ack);
  Future<void> block(List<QueuedFeedback> items);

  /// 删除一条从未上传的答案；已经不在待上传状态时返回 false。
  Future<bool> retract(QueuedFeedback item);
  Future<List<DeliveryStatus>> deliveryStatus();
  Future<void> erase();
  Future<void> retire();
}

class QueuedFavorite {
  const QueuedFavorite(this.cardId, FavoriteCommand command)
    : resolvedCommand = command,
      _operationId = null,
      _desiredState = null;
  const QueuedFavorite.intent(this.cardId, String operationId, bool desiredState)
    : resolvedCommand = null,
      _operationId = operationId,
      _desiredState = desiredState;

  final String cardId;
  final FavoriteCommand? resolvedCommand;
  final String? _operationId;
  final bool? _desiredState;

  String get operationId => resolvedCommand?.operationId ?? _operationId!;
  bool get desiredState => resolvedCommand?.desiredState ?? _desiredState!;
}

abstract interface class FavoriteStore {
  Future<FavoriteState?> favorite(String cardId);
  Future<void> cacheFavorite(FavoriteState state);
  Future<void> enqueueFavorite(String cardId, FavoriteCommand command);
  Future<void> enqueueFavoriteIntent(QueuedFavorite item);
  Future<void> resolveFavorite(QueuedFavorite item, FavoriteCommand command);
  Future<List<QueuedFavorite>> pendingFavorites();
  Future<void> settleFavorite(QueuedFavorite item, FavoriteState state);
  Future<void> conflictFavorite(QueuedFavorite item);
}

/// 旧汇总回执仅证明投递；完整性校验失败时一条待办也不能消费。
void validateFeedbackAck(List<QueuedFeedback> items, FeedbackAck ack) {
  final ids = items.map((i) => i.eventId).toSet();
  final rejected = ack.rejected.map((r) => r.eventId).toSet();
  if (ids.length != items.length ||
      ack.accepted < 0 ||
      ack.duplicates < 0 ||
      ack.accepted + ack.duplicates + ack.rejected.length != items.length ||
      rejected.length != ack.rejected.length ||
      !ids.containsAll(rejected)) {
    throw const FormatException('Incomplete feedback acknowledgement');
  }
  final receipts = ack.receipts;
  if (receipts != null) {
    final received = receipts.map((r) => r.eventId).toSet();
    if (received.length != receipts.length ||
        received.intersection(rejected).isNotEmpty ||
        !ids.containsAll(received) ||
        received.length + rejected.length != ids.length ||
        receipts.any((r) => r.outcome != 'delivered')) {
      throw const FormatException('Invalid feedback receipts');
    }
  }
}
