/// 演示状态只存内存，不能写入真实账户数据库。
library;

import '../../domain/entities/feedback.dart';
import '../../domain/entities/session.dart';
import '../../domain/ports/learning_store.dart';

class MemoryLearningOutbox implements LearningOutbox {
  final _items = <QueuedFeedback>[];
  bool _closed = false;
  @override
  Future<List<QueuedFeedback>> load() async => List.of(_items);
  @override
  Future<void> enqueue(QueuedFeedback item) async {
    if (_closed) throw const LearningStoreException(LearningStoreFailure.retired);
    if (_items.length >= 5000) throw const LearningStoreException(LearningStoreFailure.capacity);
    if (!_items.any((e) => e.eventId == item.eventId)) _items.add(item);
  }

  @override
  Future<List<QueuedFeedback>> pendingBatch({String? afterEventId, int limit = 200}) async {
    if (_closed) throw const LearningStoreException(LearningStoreFailure.retired);
    if (limit < 1 || limit > 200) throw ArgumentError.value(limit, 'limit', 'Expected 1..200');
    final after = afterEventId == null ? -1 : _items.indexWhere((e) => e.eventId == afterEventId);
    if (afterEventId != null && after < 0) throw const LearningStoreException(LearningStoreFailure.conflict);
    return _items.skip(after + 1).take(limit).toList();
  }

  @override
  Future<void> save(List<QueuedFeedback> items) => throw UnsupportedError('Use enqueue');
  @override
  Future<void> settle(List<QueuedFeedback> items, FeedbackAck ack) async {
    validateFeedbackAck(items, ack);
    final ids = items.map((e) => e.eventId).toSet();
    _items.removeWhere((e) => ids.contains(e.eventId));
  }

  @override
  Future<void> block(List<QueuedFeedback> items) async {}
  @override
  Future<bool> retract(QueuedFeedback item) async {
    if (_closed) throw const LearningStoreException(LearningStoreFailure.retired);
    final before = _items.length;
    _items.removeWhere((e) => e.eventId == item.eventId);
    return _items.length < before;
  }

  @override
  Future<List<DeliveryStatus>> deliveryStatus() async =>
      _items.map((e) => DeliveryStatus(e.eventId, 'pending', null)).toList();
  @override
  Future<void> erase() async {
    _closed = true;
    _items.clear();
  }

  @override
  Future<void> retire() async {
    _closed = true;
  }
}
