/// 增量事务待办；ACK 只结算捕获的事件，永不回写整份队列。
library;

import 'dart:convert';

import 'package:collection/collection.dart';
import 'package:sqflite_common/sqlite_api.dart';

import '../../core/json.dart';
import '../../domain/entities/account_scope.dart';
import '../../domain/entities/feedback.dart';
import '../../domain/entities/library.dart';
import '../../domain/entities/session.dart';
import '../../domain/ports/learning_store.dart';
import 'learning_database.dart';

class SqlLearningOutbox implements LearningOutbox, FavoriteStore {
  SqlLearningOutbox(
    this.db,
    this.scope, {
    this.maxPending = 5000,
    this.maxEventBytes = 16384,
    this.scopeBytes = 64 * 1024 * 1024,
    this.installationBytes = 256 * 1024 * 1024,
    Future<void> Function(SqlLearningOutbox)? migrate,
  }) : _migrate = migrate;
  final LearningDatabase db;
  final AccountScope scope;
  final int maxPending, maxEventBytes, scopeBytes, installationBytes;
  final Future<void> Function(SqlLearningOutbox)? _migrate;
  Future<void>? _ready;
  int? _generation;
  bool _retired = false;
  Future<void> initialize() => _ready ??= () async {
    if (_retired) throw const LearningStoreException(LearningStoreFailure.retired);
    _generation = await db.admit(scope);
    await _migrate?.call(this);
  }();
  Future<void> check(Transaction tx) async {
    if (_retired) throw const LearningStoreException(LearningStoreFailure.retired);
    final rows = await tx.query(
      'scopes',
      where: 'scope=? AND generation=? AND closed=0',
      whereArgs: [scope.encoding, _generation],
    );
    if (rows.length != 1) throw const LearningStoreException(LearningStoreFailure.retired);
  }

  Future<T> _run<T>(Future<T> Function(Transaction) action) async {
    await initialize();
    return db.transaction((tx) async {
      await check(tx);
      return action(tx);
    });
  }

  Future<void> insert(Transaction tx, String id, String kind, String payload) async {
    final bytes = utf8.encode(payload).length;
    final old = await tx.query('outbox', where: 'scope=? AND event_id=?', whereArgs: [scope.encoding, id]);
    if (old.isNotEmpty) {
      if (old.single['payload'] != payload || old.single['kind'] != kind) {
        throw const LearningStoreException(LearningStoreFailure.conflict);
      }
      return;
    }
    if (id.isEmpty || bytes > maxEventBytes) throw const LearningStoreException(LearningStoreFailure.capacity);
    final total = (await tx.rawQuery(
      "SELECT COUNT(*) AS n,COALESCE(SUM(bytes),0) AS bytes FROM outbox WHERE scope=? AND state NOT IN ('delivered','rejected')",
      [scope.encoding],
    )).single;
    final global =
        (await tx.rawQuery(
              "SELECT COALESCE(SUM(bytes),0) AS bytes FROM outbox WHERE state NOT IN ('delivered','rejected')",
            )).single['bytes']
            as int;
    if ((total['n'] as int) >= maxPending ||
        (total['bytes'] as int) + bytes > scopeBytes ||
        global + bytes > installationBytes) {
      throw const LearningStoreException(LearningStoreFailure.capacity);
    }
    await tx.insert('outbox', {
      'scope': scope.encoding,
      'event_id': id,
      'kind': kind,
      'payload': payload,
      'bytes': bytes,
      'state': 'pending',
    });
  }

  @override
  Future<void> enqueue(QueuedFeedback item) =>
      _run((tx) => insert(tx, item.eventId, 'feedback', jsonEncode(item.toJson())));
  @override
  Future<List<QueuedFeedback>> pendingBatch({String? afterEventId, int limit = 200}) => _run((tx) async {
    if (limit < 1 || limit > 200) throw ArgumentError.value(limit, 'limit', 'Expected 1..200');
    var after = 0;
    if (afterEventId != null) {
      final rows = await tx.query(
        'outbox',
        columns: ['seq'],
        where: 'scope=? AND event_id=?',
        whereArgs: [scope.encoding, afterEventId],
      );
      if (rows.length != 1) throw const LearningStoreException(LearningStoreFailure.conflict);
      after = rows.single['seq'] as int;
    }
    return (await tx.query(
      'outbox',
      where: "scope=? AND kind='feedback' AND state='pending' AND seq>?",
      whereArgs: [scope.encoding, after],
      orderBy: 'seq',
      limit: limit,
    )).map((r) => decodeStoredFeedback(asJsonMap(jsonDecode(r['payload'] as String)))).toList();
  });
  @override
  Future<List<QueuedFeedback>> load() => _run(
    (tx) async => (await tx.query(
      'outbox',
      where: "scope=? AND kind='feedback' AND state='pending'",
      whereArgs: [scope.encoding],
      orderBy: 'seq',
    )).map((r) => decodeStoredFeedback(asJsonMap(jsonDecode(r['payload'] as String)))).toList(),
  );
  @override
  Future<void> save(List<QueuedFeedback> items) => throw UnsupportedError('Use incremental learning outbox commands');
  @override
  Future<void> settle(List<QueuedFeedback> items, FeedbackAck ack) => _run((tx) async {
    validateFeedbackAck(items, ack);
    final rejected = ack.rejected.map((r) => r.eventId).toSet();
    for (final item in items) {
      final receipt = ack.receipts?.where((r) => r.eventId == item.eventId).firstOrNull;
      await tx.update(
        'outbox',
        {'state': rejected.contains(item.eventId) ? 'rejected' : 'delivered', 'disposition': receipt?.disposition},
        where: "scope=? AND event_id=? AND payload=? AND state='pending'",
        whereArgs: [scope.encoding, item.eventId, jsonEncode(item.toJson())],
      );
    }
    await _prune(tx);
  });
  Future<void> _prune(Transaction tx) => tx.rawDelete(
    "DELETE FROM outbox WHERE scope=? AND state IN ('delivered','rejected') AND seq NOT IN (SELECT seq FROM outbox WHERE scope=? AND state IN ('delivered','rejected') ORDER BY seq DESC LIMIT 500)",
    [scope.encoding, scope.encoding],
  );
  @override
  Future<void> block(List<QueuedFeedback> items) => _run((tx) async {
    for (final item in items) {
      await tx.update(
        'outbox',
        {'state': 'failed'},
        where: "scope=? AND event_id=? AND state='pending'",
        whereArgs: [scope.encoding, item.eventId],
      );
    }
  });
  @override
  Future<List<DeliveryStatus>> deliveryStatus() => _run(
    (tx) async => (await tx.query(
      'outbox',
      columns: ['event_id', 'state', 'disposition'],
      where: 'scope=?',
      whereArgs: [scope.encoding],
      orderBy: 'seq DESC',
      limit: 100,
    )).map((r) => DeliveryStatus(r['event_id'] as String, r['state'] as String, r['disposition'] as String?)).toList(),
  );
  @override
  Future<void> retire() async {
    _retired = true;
  }

  @override
  Future<void> erase() async {
    _retired = true;
    try {
      await _ready;
    } catch (_) {
      // 授权擦除可继续清理失败的迁移，但不能绕过数据库自身错误。
    }
    await db.eraseMatching(scope);
  }

  @override
  Future<FavoriteState?> favorite(String cardId) => _run((tx) async {
    final rows = await tx.query('favorites', where: 'scope=? AND card_id=?', whereArgs: [scope.encoding, cardId]);
    return rows.isEmpty
        ? null
        : FavoriteState(cardId: cardId, starred: rows.single['starred'] == 1, revision: rows.single['revision'] as int);
  });
  Future<void> _cache(Transaction tx, FavoriteState state) async {
    await tx.rawInsert(
      'INSERT INTO favorites(scope,card_id,starred,revision) VALUES(?,?,?,?) ON CONFLICT(scope,card_id) DO UPDATE SET starred=excluded.starred,revision=excluded.revision WHERE excluded.revision>=favorites.revision',
      [scope.encoding, state.cardId, state.starred ? 1 : 0, state.revision],
    );
  }

  @override
  Future<void> cacheFavorite(FavoriteState state) => _run((tx) async {
    final pending = await tx.query(
      'outbox',
      where: "scope=? AND kind='favorite' AND state IN ('pending','conflict')",
      whereArgs: [scope.encoding],
    );
    if (pending.any((r) => asJsonMap(jsonDecode(r['payload'] as String))['card_id'] == state.cardId)) return;
    await _cache(tx, state);
  });
  @override
  Future<void> enqueueFavorite(String cardId, FavoriteCommand command) => _run((tx) async {
    final conflicts = await tx.query(
      'outbox',
      where: "scope=? AND kind='favorite' AND state='conflict'",
      whereArgs: [scope.encoding],
    );
    if (conflicts.any((r) => asJsonMap(jsonDecode(r['payload'] as String))['card_id'] == cardId)) {
      throw const LearningStoreException(LearningStoreFailure.conflict);
    }
    final existing = await tx.query(
      'outbox',
      columns: ['event_id'],
      where: 'scope=? AND event_id=?',
      whereArgs: [scope.encoding, command.operationId],
    );
    await insert(tx, command.operationId, 'favorite', jsonEncode({'card_id': cardId, 'command': command.toJson()}));
    if (existing.isEmpty) {
      await _cache(
        tx,
        FavoriteState(cardId: cardId, starred: command.desiredState, revision: command.expectedRevision + 1),
      );
    }
  });
  @override
  Future<List<QueuedFavorite>> pendingFavorites() => _run((tx) async {
    final rows = await tx.query(
      'outbox',
      where: "scope=? AND kind='favorite' AND state IN ('pending','conflict')",
      whereArgs: [scope.encoding],
      orderBy: 'seq',
    );
    final blocked = <String>{};
    final result = <QueuedFavorite>[];
    for (final row in rows) {
      final data = asJsonMap(jsonDecode(row['payload'] as String));
      final card = data.reqString('card_id');
      if (row['state'] == 'conflict') blocked.add(card);
      if (!blocked.contains(card)) {
        result.add(QueuedFavorite(card, FavoriteCommand.fromJson(asJsonMap(data['command']))));
      }
    }
    return result;
  });
  @override
  Future<void> settleFavorite(QueuedFavorite item, FavoriteState state) => _run((tx) async {
    if (state.cardId != item.cardId ||
        state.starred != item.command.desiredState ||
        state.revision != item.command.expectedRevision + 1) {
      throw const LearningStoreException(LearningStoreFailure.conflict);
    }
    await tx.update(
      'outbox',
      {'state': 'delivered'},
      where: "scope=? AND event_id=? AND state='pending'",
      whereArgs: [scope.encoding, item.command.operationId],
    );
    // 后续离线决定已经在缓存中，旧回执不能回滚最新意图。
    final remaining = await tx.query(
      'outbox',
      where: "scope=? AND kind='favorite' AND state IN ('pending','conflict')",
      whereArgs: [scope.encoding],
    );
    if (!remaining.any((r) => asJsonMap(jsonDecode(r['payload'] as String))['card_id'] == item.cardId)) {
      await _cache(tx, state);
    }
    await _prune(tx);
  });
  @override
  Future<void> conflictFavorite(QueuedFavorite item) => _run((tx) async {
    await tx.update(
      'outbox',
      {'state': 'conflict'},
      where: "scope=? AND event_id=? AND state='pending'",
      whereArgs: [scope.encoding, item.command.operationId],
    );
  });
}

// 旧 writer 或未来版本的未知字段不能在恢复时被悄悄裁掉。
QueuedFeedback decodeStoredFeedback(Map<String, dynamic> raw) {
  final item = QueuedFeedback.fromJson(raw);
  if (!const DeepCollectionEquality().equals(raw, item.toJson())) {
    throw const FormatException('Stored feedback payload cannot be preserved');
  }
  return item;
}
