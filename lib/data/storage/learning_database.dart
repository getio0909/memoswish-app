/// 本地学习数据库；范围、迁移标记及待办通过同一事务 API 管理。
library;

import 'dart:io';

import 'package:sqflite/sqflite.dart' as native;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../domain/entities/account_scope.dart';
import '../../domain/ports/learning_store.dart';

class LearningDatabase {
  // 保留原主包的数据库文件名以就地恢复待发操作。
  static const storageFileName = 'learntok-community-learning.sqlite';

  LearningDatabase(Database database) : _database = Future.value(database);
  LearningDatabase.lazy(Future<LearningDatabase> Function() open) : _open = open;
  Future<LearningDatabase> Function()? _open;
  Future<Database>? _database;
  Future<Database> get database => _database ??= _open!().then((db) => db.database);
  static Future<LearningDatabase> open(String path, {DatabaseFactory? factory}) async {
    try {
      if (factory == null && (Platform.isLinux || Platform.isWindows)) {
        sqfliteFfiInit();
        factory = databaseFactoryFfi;
      }
      final db = await (factory ?? native.databaseFactory).openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 1,
          onConfigure: (db) async {
            final mode = (await db.rawQuery('PRAGMA journal_mode=WAL')).first.values.first.toString().toLowerCase();
            await db.execute(mode == 'wal' ? 'PRAGMA synchronous=FULL' : 'PRAGMA synchronous=EXTRA');
            final sync = (await db.rawQuery('PRAGMA synchronous')).first.values.first;
            if (sync != (mode == 'wal' ? 2 : 3)) {
              throw const LearningStoreException(LearningStoreFailure.unavailable);
            }
            await db.execute('PRAGMA foreign_keys=ON');
          },
          onCreate: (db, version) async {
            await db.execute(
              'CREATE TABLE scopes(scope TEXT PRIMARY KEY, server TEXT NOT NULL, kind TEXT NOT NULL, tenant TEXT NOT NULL, user TEXT NOT NULL, generation INTEGER NOT NULL DEFAULT 0, closed INTEGER NOT NULL DEFAULT 0, legacy_closed INTEGER NOT NULL DEFAULT 0,external_cleanup INTEGER NOT NULL DEFAULT 0)',
            );
            await db.execute(
              'CREATE TABLE outbox(seq INTEGER PRIMARY KEY AUTOINCREMENT,scope TEXT NOT NULL REFERENCES scopes(scope),event_id TEXT NOT NULL,kind TEXT NOT NULL,payload TEXT NOT NULL,bytes INTEGER NOT NULL,state TEXT NOT NULL,disposition TEXT,UNIQUE(scope,event_id))',
            );
            await db.execute('CREATE TABLE cleanup_targets(scope TEXT PRIMARY KEY REFERENCES scopes(scope))');
            await db.execute('CREATE INDEX outbox_scope_state ON outbox(scope,state,seq)');
            await db.execute(
              'CREATE TABLE favorites(scope TEXT NOT NULL REFERENCES scopes(scope),card_id TEXT NOT NULL,starred INTEGER NOT NULL,revision INTEGER NOT NULL,PRIMARY KEY(scope,card_id))',
            );
            await db.execute(
              'CREATE TABLE legacy_migrations(scope TEXT NOT NULL REFERENCES scopes(scope),source_key TEXT NOT NULL,digest TEXT NOT NULL,PRIMARY KEY(scope,source_key))',
            );
          },
          onDowngrade: (db, oldVersion, newVersion) async =>
              throw const LearningStoreException(LearningStoreFailure.schema),
        ),
      );
      final learning = LearningDatabase(db);
      try {
        await learning.resumeCleanup();
      } catch (_) {
        await db.close();
        rethrow;
      }
      return learning;
    } catch (e) {
      throw mapFailure(e);
    }
  }

  Future<int> admit(AccountScope scope) => transaction((tx) async {
    await tx.insert('scopes', {
      'scope': scope.encoding,
      'server': scope.server,
      'kind': scope.kind,
      'tenant': scope.tenantId,
      'user': scope.userId,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
    if ((await tx.query('cleanup_targets', where: 'scope=?', whereArgs: [scope.encoding])).isNotEmpty) {
      throw const LearningStoreException(LearningStoreFailure.retired);
    }
    if ((await tx.query('scopes', where: 'scope=? AND external_cleanup=1', whereArgs: [scope.encoding])).isNotEmpty) {
      throw const LearningStoreException(LearningStoreFailure.retired);
    }
    // 只有新组装的句柄可以重新开放已完成清理的范围；旧句柄持有旧代际。
    await tx.rawUpdate('UPDATE scopes SET closed=0 WHERE scope=?', [scope.encoding]);
    return (await tx.query(
          'scopes',
          columns: ['generation'],
          where: 'scope=?',
          whereArgs: [scope.encoding],
        )).single['generation']
        as int;
  });
  Future<T> transaction<T>(Future<T> Function(Transaction) action) async {
    try {
      return await (await database).transaction(action);
    } on DatabaseException catch (e) {
      throw mapFailure(e);
    }
  }

  Future<void> prepareCleanup(
    AccountScope scope, {
    bool accountWide = false,
    bool workspaceWide = false,
    Iterable<AccountScope> additionalScopes = const [],
    bool closeAdmission = true,
  }) async {
    await transaction((tx) async {
      await tx.insert('scopes', {
        'scope': scope.encoding,
        'server': scope.server,
        'kind': scope.kind,
        'tenant': scope.tenantId,
        'user': scope.userId,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
      for (final known in additionalScopes) {
        await tx.insert('scopes', {
          'scope': known.encoding,
          'server': known.server,
          'kind': known.kind,
          'tenant': known.tenantId,
          'user': known.userId,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
      }
      final rows = await tx.query('scopes');
      for (final row in rows) {
        final known = AccountScope.fromEncoding(row['scope'] as String);
        if (known == scope ||
            (accountWide && known.sameAccount(scope)) ||
            (workspaceWide && known.server == scope.server && known.tenantId == scope.tenantId)) {
          // 持久关闭先提交；清理失败或强杀后由启动恢复，旧句柄仍受代际屏障约束。
          if (closeAdmission) {
            await tx.rawUpdate('UPDATE scopes SET closed=1,legacy_closed=1,generation=generation+1 WHERE scope=?', [
              known.encoding,
            ]);
          }
          await tx.rawUpdate('UPDATE scopes SET external_cleanup=1 WHERE scope=?', [known.encoding]);
          await tx.insert('cleanup_targets', {'scope': known.encoding}, conflictAlgorithm: ConflictAlgorithm.ignore);
        }
      }
    });
  }

  Future<void> eraseMatching(
    AccountScope scope, {
    bool accountWide = false,
    bool workspaceWide = false,
    Iterable<AccountScope> additionalScopes = const [],
  }) async {
    await prepareCleanup(
      scope,
      accountWide: accountWide,
      workspaceWide: workspaceWide,
      additionalScopes: additionalScopes,
    );
    await resumeCleanup();
  }

  Future<void> resumeCleanup() => transaction((tx) async {
    final targets = await tx.query('cleanup_targets');
    for (final target in targets) {
      final scope = target['scope'];
      await tx.rawUpdate('UPDATE scopes SET closed=1,legacy_closed=1,generation=generation+1 WHERE scope=?', [scope]);
      for (final table in ['outbox', 'favorites']) {
        await tx.delete(table, where: 'scope=?', whereArgs: [scope]);
      }
      // 来源墓碑保留；删除完成标记与数据在同一事务提交。
      await tx.delete('cleanup_targets', where: 'scope=?', whereArgs: [scope]);
    }
  });
  Future<void> finishExternalCleanup(AccountScope scope, {bool accountWide = false, bool workspaceWide = false}) =>
      transaction((tx) async {
        for (final row in await tx.query('scopes', where: 'closed=1 AND external_cleanup=1')) {
          final known = AccountScope.fromEncoding(row['scope'] as String);
          if (known == scope ||
              (accountWide && known.sameAccount(scope)) ||
              (workspaceWide && known.server == scope.server && known.tenantId == scope.tenantId)) {
            if ((await tx.query('cleanup_targets', where: 'scope=?', whereArgs: [known.encoding])).isNotEmpty) {
              throw const LearningStoreException(LearningStoreFailure.retired);
            }
            await tx.rawUpdate('UPDATE scopes SET external_cleanup=0 WHERE scope=?', [known.encoding]);
          }
        }
      });
  Future<void> close() async {
    final opened = _database;
    if (opened != null) await (await opened).close();
  }
}

LearningStoreException mapFailure(Object e) {
  if (e is LearningStoreException) return e;
  final code = e is DatabaseException ? e.getResultCode() : null;
  final primary = code == null ? null : code & 255;
  final kind = e is DatabaseException && e.isReadOnlyError()
      ? LearningStoreFailure.readOnly
      : switch (primary) {
          5 || 6 => LearningStoreFailure.busy,
          8 => LearningStoreFailure.readOnly,
          13 => LearningStoreFailure.full,
          11 || 26 => LearningStoreFailure.corrupt,
          _ => LearningStoreFailure.unavailable,
        };
  return LearningStoreException(kind);
}
