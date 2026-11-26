/// 学习控制的线模型；不在客户端运行调度器。
library;

import '../../core/json.dart';

class LearnerPreferences {
  const LearnerPreferences({required this.revision, this.desiredRetention, required this.effectiveRetention});
  final int revision;
  final double? desiredRetention;
  final double effectiveRetention;
  factory LearnerPreferences.fromJson(JsonMap m) => LearnerPreferences(
    revision: m.reqInt('revision'),
    desiredRetention: (m['desired_retention'] as num?)?.toDouble(),
    effectiveRetention: (m['effective_retention'] as num).toDouble(),
  );
  JsonMap toJson() => {
    'revision': revision,
    if (desiredRetention != null) 'desired_retention': desiredRetention,
    'effective_retention': effectiveRetention,
  };
}

class RetentionCommand {
  const RetentionCommand({required this.expectedRevision, required this.desiredRetention}) : hasDesiredRetention = true;
  const RetentionCommand.unchanged({required this.expectedRevision})
    : desiredRetention = null,
      hasDesiredRetention = false;
  final int expectedRevision;
  final double? desiredRetention;
  final bool hasDesiredRetention;
  factory RetentionCommand.fromJson(JsonMap m) => m.containsKey('desired_retention')
      ? RetentionCommand(
          expectedRevision: m.reqInt('expected_revision'),
          desiredRetention: (m['desired_retention'] as num?)?.toDouble(),
        )
      : RetentionCommand.unchanged(expectedRevision: m.reqInt('expected_revision'));
  JsonMap toJson() => {
    'expected_revision': expectedRevision,
    if (hasDesiredRetention) 'desired_retention': desiredRetention,
  };
}

class CardControlCommand {
  const CardControlCommand({required this.expectedRevision, required this.action});
  final int expectedRevision;
  final String action;
  factory CardControlCommand.fromJson(JsonMap m) =>
      CardControlCommand(expectedRevision: m.reqInt('expected_revision'), action: m.reqString('action'));
  JsonMap toJson() => {'expected_revision': expectedRevision, 'action': action};
}

class LearnerCardControl {
  const LearnerCardControl({required this.cardId, required this.revision, required this.suspended, this.buriedUntil});
  final String cardId;
  final int revision;
  final bool suspended;
  final DateTime? buriedUntil;
  factory LearnerCardControl.fromJson(JsonMap m) => LearnerCardControl(
    cardId: m.reqString('card_id'),
    revision: m.reqInt('revision'),
    suspended: m['suspended'] as bool,
    buriedUntil: m['buried_until'] == null ? null : DateTime.parse(m.reqString('buried_until')),
  );
  JsonMap toJson() => {
    'card_id': cardId,
    'revision': revision,
    'suspended': suspended,
    if (buriedUntil != null) 'buried_until': formatRfc3339(buriedUntil!),
  };
}

class HiddenCardsPage {
  const HiddenCardsPage({required this.items, this.nextAfter});
  final List<LearnerCardControl> items;
  final String? nextAfter;
  factory HiddenCardsPage.fromJson(JsonMap m) => HiddenCardsPage(
    items: (m['items'] as List).map((v) => LearnerCardControl.fromJson(asJsonMap(v))).toList(),
    nextAfter: m.optString('next_after'),
  );
  JsonMap toJson() => {'items': items.map((v) => v.toJson()).toList(), if (nextAfter != null) 'next_after': nextAfter};
}
