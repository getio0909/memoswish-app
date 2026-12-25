/// 个人资料库线模型；未知处置保留字符串，不能升级为已应用证明。
library;

import '../../core/json.dart';
import 'card.dart';
import 'learning_controls.dart';

class FavoriteCommand {
  const FavoriteCommand({required this.operationId, required this.desiredState, required this.expectedRevision});
  factory FavoriteCommand.fromJson(JsonMap j) => FavoriteCommand(
    operationId: j.reqString('operation_id'),
    desiredState: j.reqBool('desired_state'),
    expectedRevision: j.reqInt('expected_revision'),
  );
  final String operationId;
  final bool desiredState;
  final int expectedRevision;
  JsonMap toJson() => {
    'operation_id': operationId,
    'desired_state': desiredState,
    'expected_revision': expectedRevision,
  };
}

class FavoriteState {
  const FavoriteState({required this.cardId, required this.starred, required this.revision});
  factory FavoriteState.fromJson(JsonMap j) =>
      FavoriteState(cardId: j.reqString('card_id'), starred: j.reqBool('starred'), revision: j.reqInt('revision'));
  final String cardId;
  final bool starred;
  final int revision;
  JsonMap toJson() => {'card_id': cardId, 'starred': starred, 'revision': revision};
}

class LibraryQuery {
  const LibraryQuery({this.cardId, this.query, this.starred, this.cursor, this.limit});
  factory LibraryQuery.fromJson(JsonMap j) => LibraryQuery(
    cardId: j.optString('card_id'),
    query: j.optString('query'),
    starred: j['starred'] as bool?,
    cursor: j.optString('cursor'),
    limit: j['limit'] as int?,
  );
  final String? cardId;
  final String? query;
  final bool? starred;
  final String? cursor;
  final int? limit;
  JsonMap toJson() => {
    if (cardId != null) 'card_id': cardId,
    if (query != null) 'query': query,
    if (starred != null) 'starred': starred,
    if (cursor != null) 'cursor': cursor,
    if (limit != null) 'limit': limit,
  };
}

class LibraryEntry {
  const LibraryEntry({required this.card, required this.favorite, this.control});
  factory LibraryEntry.fromJson(JsonMap j) => LibraryEntry(
    card: j.reqObject('card', LearnCard.fromJson),
    favorite: j.reqObject('favorite', FavoriteState.fromJson),
    control: j.optObject('control', LearnerCardControl.fromJson),
  );
  final LearnCard card;
  final FavoriteState favorite;
  final LearnerCardControl? control;
  JsonMap toJson() => {
    'card': card.toJson(),
    'favorite': favorite.toJson(),
    if (control != null) 'control': control!.toJson(),
  };
}

class LibraryPage {
  const LibraryPage({required this.items, this.nextCursor});
  factory LibraryPage.fromJson(JsonMap j) =>
      LibraryPage(items: j.objectList('items', LibraryEntry.fromJson), nextCursor: j.optString('next_cursor'));
  final List<LibraryEntry> items;
  final String? nextCursor;
  JsonMap toJson() => {
    'items': items.map((e) => e.toJson()).toList(),
    if (nextCursor != null) 'next_cursor': nextCursor,
  };
}

class ReviewHistoryEntry {
  const ReviewHistoryEntry({
    required this.eventId,
    required this.cardId,
    this.cardTitle,
    required this.receivedAt,
    required this.disposition,
    required this.archived,
    this.rating,
    this.control,
  });
  factory ReviewHistoryEntry.fromJson(JsonMap j) => ReviewHistoryEntry(
    eventId: j.reqString('event_id'),
    cardId: j.reqString('card_id'),
    cardTitle: j.optString('card_title'),
    receivedAt: j.reqDateTime('received_at'),
    disposition: j.reqString('disposition'),
    archived: j.reqBool('archived'),
    rating: j['rating'] as int?,
    control: j.optObject('control', LearnerCardControl.fromJson),
  );
  final String eventId;
  final String cardId;

  /// 卡片当前标题；已删除的卡片和旧服务端没有标题。
  final String? cardTitle;
  final DateTime receivedAt;
  final String disposition;
  final bool archived;
  final int? rating;
  final LearnerCardControl? control;
  JsonMap toJson() => {
    'event_id': eventId,
    'card_id': cardId,
    'card_title': ?cardTitle,
    'received_at': receivedAt.toUtc().toIso8601String().replaceFirst('.000Z', 'Z'),
    'disposition': disposition,
    'archived': archived,
    if (rating != null) 'rating': rating,
    if (control != null) 'control': control!.toJson(),
  };
}

class ReviewHistoryPage {
  const ReviewHistoryPage({required this.items, this.nextCursor});
  factory ReviewHistoryPage.fromJson(JsonMap j) => ReviewHistoryPage(
    items: j.objectList('items', ReviewHistoryEntry.fromJson),
    nextCursor: j.optString('next_cursor'),
  );
  final List<ReviewHistoryEntry> items;
  final String? nextCursor;
  JsonMap toJson() => {
    'items': items.map((e) => e.toJson()).toList(),
    if (nextCursor != null) 'next_cursor': nextCursor,
  };
}

class FeedbackReceipt {
  const FeedbackReceipt({required this.eventId, required this.outcome, this.disposition});
  factory FeedbackReceipt.fromJson(JsonMap j) => FeedbackReceipt(
    eventId: j.reqString('event_id'),
    outcome: j.reqString('outcome'),
    disposition: j.optString('disposition'),
  );
  final String eventId;
  final String outcome;
  final String? disposition;
  JsonMap toJson() => {'event_id': eventId, 'outcome': outcome, if (disposition != null) 'disposition': disposition};
}

/// 一张卡片的学习进度；复习过之后才有间隔、难度和日期。
class CardProgress {
  const CardProgress({
    required this.cardId,
    this.position,
    this.stability = 0,
    this.difficulty = 0,
    this.reps = 0,
    this.lapses = 0,
    this.exposures = 0,
    this.lastReview,
    this.due,
    this.lastRating,
    this.starred = false,
    this.suspended = false,
  });
  factory CardProgress.fromJson(JsonMap j) => CardProgress(
    cardId: j.reqString('card_id'),
    position: j['position'] as int?,
    stability: (j['stability'] as num?)?.toDouble() ?? 0,
    difficulty: (j['difficulty'] as num?)?.toDouble() ?? 0,
    reps: j['reps'] as int? ?? 0,
    lapses: j['lapses'] as int? ?? 0,
    exposures: j['exposures'] as int? ?? 0,
    lastReview: j.optString('last_review'),
    due: j.optString('due'),
    lastRating: j['last_rating'] as int?,
    starred: j['starred'] as bool? ?? false,
    suspended: j['suspended'] as bool? ?? false,
  );
  final String cardId;

  /// 同一卡组的可移植内容包中从 0 起的卡片序号。
  final int? position;
  final double stability, difficulty;
  final int reps, lapses, exposures;

  /// 时间原样保留服务端的文本，不经过本机时区。
  final String? lastReview, due;
  final int? lastRating;
  final bool starred, suspended;

  CardProgress withId(String id) => CardProgress(
    cardId: id,
    stability: stability,
    difficulty: difficulty,
    reps: reps,
    lapses: lapses,
    exposures: exposures,
    lastReview: lastReview,
    due: due,
    lastRating: lastRating,
    starred: starred,
    suspended: suspended,
  );
  JsonMap toJson() => {
    'card_id': cardId,
    if (position != null) 'position': position,
    'stability': stability,
    'difficulty': difficulty,
    'reps': reps,
    'lapses': lapses,
    'exposures': exposures,
    if (lastReview != null) 'last_review': lastReview,
    if (due != null) 'due': due,
    if (lastRating != null) 'last_rating': lastRating,
    'starred': starred,
    'suspended': suspended,
  };
}

/// 本人在一个卡组中的进度，没有进度的卡片省略。
class DeckProgress {
  const DeckProgress({this.cardCount, required this.cards});
  factory DeckProgress.fromJson(JsonMap j) =>
      DeckProgress(cardCount: j['card_count'] as int?, cards: j.objectList('cards', CardProgress.fromJson));
  final int? cardCount;
  final List<CardProgress> cards;
  JsonMap toJson() => {
    if (cardCount != null) 'card_count': cardCount,
    'cards': cards.map((card) => card.toJson()).toList(),
  };
}

class DeckProgressReceipt {
  const DeckProgressReceipt({required this.restored, required this.skipped});
  factory DeckProgressReceipt.fromJson(JsonMap j) =>
      DeckProgressReceipt(restored: j.reqInt('restored'), skipped: j.reqInt('skipped'));
  final int restored, skipped;
  JsonMap toJson() => {'restored': restored, 'skipped': skipped};
}
