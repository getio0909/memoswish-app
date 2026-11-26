/// 收藏投影以现有队列为依据，视觉历史压缩不影响待提交项。
library;

import '../../domain/domain.dart';

class PendingFavorites {
  PendingFavorites({required this.capacity});
  final int capacity;
  final Map<String, LearnCard> _cards = {};
  final Map<String, String> _admitting = {};
  String? _active;

  void beginExposure() => _active = null;

  /// 结束活动所有权，已准入但尚未落队的收藏仍由 admitting 保留。
  void endExposure() => _active = null;

  void mark(LearnCard card, List<QueuedFeedback> queue) {
    snapshot(queue);
    _active = card.id;
    _cards[card.id] = card;
  }

  void admit(ImplicitFeedback event) {
    if (!event.doubleTapped) return;
    _admitting[event.eventId] = event.cardId;
    while (_admitting.length > capacity) {
      _admitting.remove(_admitting.keys.first);
    }
  }

  void settled(String eventId) => _admitting.remove(eventId);

  /// ACK、拒绝及队列溢出的消费结果在读取时收敛，重启缺失正文时返回 null。
  Map<String, LearnCard?> snapshot(List<QueuedFeedback> queue) {
    final ids = <String>{
      for (final queued in queue)
        if (queued.event.doubleTapped) queued.event.cardId,
      ..._admitting.values,
    };
    while (ids.length > capacity) {
      ids.remove(ids.first);
    }
    final active = _active;
    if (active != null) ids.add(active);
    _cards.removeWhere((id, _) => !ids.contains(id));
    return {for (final id in ids) id: _cards[id]};
  }
}
