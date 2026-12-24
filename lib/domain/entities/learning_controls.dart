/// 学习控制的线模型；不在客户端运行调度器。
library;

import '../../core/json.dart';

class LearnerPreferences {
  const LearnerPreferences({
    required this.revision,
    this.desiredRetention,
    required this.effectiveRetention,
    this.recommendedRetention,
    this.newCardsPerDay,
    this.newCardsToday,
  });
  final int revision;
  final double? desiredRetention;
  final double effectiveRetention;

  /// 根据本人复习记录给出的建议，不自动生效；记录不足或旧服务端时为空。
  final double? recommendedRetention;

  /// 每天最多引入的新卡数，空值表示不限。
  final int? newCardsPerDay;
  final int? newCardsToday;
  factory LearnerPreferences.fromJson(JsonMap m) => LearnerPreferences(
    revision: m.reqInt('revision'),
    desiredRetention: (m['desired_retention'] as num?)?.toDouble(),
    effectiveRetention: (m['effective_retention'] as num).toDouble(),
    recommendedRetention: (m['recommended_retention'] as num?)?.toDouble(),
    newCardsPerDay: m['new_cards_per_day'] as int?,
    newCardsToday: m['new_cards_today'] as int?,
  );
  JsonMap toJson() => {
    'revision': revision,
    if (desiredRetention != null) 'desired_retention': desiredRetention,
    'effective_retention': effectiveRetention,
    'recommended_retention': ?recommendedRetention,
    'new_cards_per_day': ?newCardsPerDay,
    'new_cards_today': ?newCardsToday,
  };
}

/// 省略的字段保持不变，显式空值恢复默认，因此分别记录字段是否出现。
class RetentionCommand {
  const RetentionCommand({required this.expectedRevision, required this.desiredRetention})
    : hasDesiredRetention = true,
      newCardsPerDay = null,
      hasNewCardsPerDay = false,
      utcOffsetMinutes = null;
  const RetentionCommand.unchanged({required this.expectedRevision})
    : desiredRetention = null,
      hasDesiredRetention = false,
      newCardsPerDay = null,
      hasNewCardsPerDay = false,
      utcOffsetMinutes = null;

  /// 设置每日新卡上限；[utcOffsetMinutes] 决定名额在何时重置。
  const RetentionCommand.dailyLimit({
    required this.expectedRevision,
    required this.newCardsPerDay,
    required this.utcOffsetMinutes,
  }) : desiredRetention = null,
       hasDesiredRetention = false,
       hasNewCardsPerDay = true;
  RetentionCommand.fromJson(JsonMap m)
    : expectedRevision = m.reqInt('expected_revision'),
      desiredRetention = (m['desired_retention'] as num?)?.toDouble(),
      hasDesiredRetention = m.containsKey('desired_retention'),
      newCardsPerDay = m['new_cards_per_day'] as int?,
      hasNewCardsPerDay = m.containsKey('new_cards_per_day'),
      utcOffsetMinutes = m['utc_offset_minutes'] as int?;
  final int expectedRevision;
  final double? desiredRetention;
  final bool hasDesiredRetention;
  final int? newCardsPerDay;
  final bool hasNewCardsPerDay;
  final int? utcOffsetMinutes;
  JsonMap toJson() => {
    'expected_revision': expectedRevision,
    if (hasDesiredRetention) 'desired_retention': desiredRetention,
    if (hasNewCardsPerDay) 'new_cards_per_day': newCardsPerDay,
    'utc_offset_minutes': ?utcOffsetMinutes,
  };
}

/// 学习清单中的一个卡组；不在清单中的卡组仍可单独学习，进度不变。
class StudyDeck {
  const StudyDeck({
    required this.deckId,
    required this.title,
    required this.inStudyList,
    required this.revision,
    required this.totalCards,
    required this.dueCards,
    required this.newCards,
  });
  final String deckId;
  final String title;
  final bool inStudyList;
  final int revision;
  final int totalCards;
  final int dueCards;
  final int newCards;
  factory StudyDeck.fromJson(JsonMap m) => StudyDeck(
    deckId: m.reqString('deck_id'),
    title: m.reqString('title'),
    inStudyList: m.reqBool('in_study_list'),
    revision: m.reqInt('revision'),
    totalCards: m.reqInt('total_cards'),
    dueCards: m.reqInt('due_cards'),
    newCards: m.reqInt('new_cards'),
  );
  JsonMap toJson() => {
    'deck_id': deckId,
    'title': title,
    'in_study_list': inStudyList,
    'revision': revision,
    'total_cards': totalCards,
    'due_cards': dueCards,
    'new_cards': newCards,
  };
}

class StudyList {
  const StudyList({required this.decks});
  final List<StudyDeck> decks;
  factory StudyList.fromJson(JsonMap m) =>
      StudyList(decks: asJsonList(m['decks']).map((deck) => StudyDeck.fromJson(asJsonMap(deck))).toList());
  JsonMap toJson() => {'decks': decks.map((deck) => deck.toJson()).toList()};
}

class StudyDeckCommand {
  const StudyDeckCommand({required this.expectedRevision, required this.inStudyList});
  final int expectedRevision;
  final bool inStudyList;
  factory StudyDeckCommand.fromJson(JsonMap m) =>
      StudyDeckCommand(expectedRevision: m.reqInt('expected_revision'), inStudyList: m.reqBool('in_study_list'));
  JsonMap toJson() => {'expected_revision': expectedRevision, 'in_study_list': inStudyList};
}

class StudyDeckControl {
  const StudyDeckControl({required this.deckId, required this.revision, required this.inStudyList});
  final String deckId;
  final int revision;
  final bool inStudyList;
  factory StudyDeckControl.fromJson(JsonMap m) => StudyDeckControl(
    deckId: m.reqString('deck_id'),
    revision: m.reqInt('revision'),
    inStudyList: m.reqBool('in_study_list'),
  );
  JsonMap toJson() => {'deck_id': deckId, 'revision': revision, 'in_study_list': inStudyList};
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
  const LearnerCardControl({
    required this.cardId,
    required this.revision,
    required this.suspended,
    this.buriedUntil,
    this.cardTitle,
  });
  final String cardId;
  final int revision;
  final bool suspended;
  final DateTime? buriedUntil;

  /// 只在隐藏清单中返回；旧服务端省略。
  final String? cardTitle;
  factory LearnerCardControl.fromJson(JsonMap m) => LearnerCardControl(
    cardId: m.reqString('card_id'),
    revision: m.reqInt('revision'),
    suspended: m['suspended'] as bool,
    buriedUntil: m['buried_until'] == null ? null : DateTime.parse(m.reqString('buried_until')),
    cardTitle: m.optString('card_title'),
  );
  JsonMap toJson() => {
    'card_id': cardId,
    'revision': revision,
    'suspended': suspended,
    if (buriedUntil != null) 'buried_until': formatRfc3339(buriedUntil!),
    'card_title': ?cardTitle,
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
