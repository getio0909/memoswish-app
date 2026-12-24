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
