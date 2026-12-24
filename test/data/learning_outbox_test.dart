import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/data/storage/learning_cleanup.dart';
import 'package:memoswish/data/storage/learning_database.dart';
import 'package:memoswish/data/storage/learning_outbox.dart';
import 'package:memoswish/data/storage/legacy_feedback_migration.dart';
import 'package:memoswish/data/storage/prefs_stores.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/domain/ports/learning_store.dart';
import 'package:memoswish/engine/feedback/feedback_uploader.dart';
import 'package:memoswish/engine/library/library_coordinator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../support/fakes.dart';
import '../support/library_fakes.dart';

QueuedFeedback event(String id, {String card = 'card'}) => QueuedFeedback(
  sessionId: 'session',
  event: ImplicitFeedback(
    eventId: id,
    deliveryId: 'delivery-$id',
    cardId: card,
    slot: 1,
    shownAt: DateTime.utc(2026),
    dwellTimeMs: 10000,
    loopCount: 1,
    swipeVelocity: 0,
  ),
);
final scope = AccountScope(server: 'https://one.example/api', tenantId: 'tenant', userId: 'user');
void main() {
  late Directory directory;
  late LearningDatabase db;
  setUp(() async {
    sqfliteFfiInit();
    directory = await Directory.systemTemp.createTemp('p3-2-outbox-');
    db = await LearningDatabase.open('${directory.path}/learning.db', factory: databaseFactoryFfiNoIsolate);
  });
  tearDown(() async {
    await db.close();
    await directory.delete(recursive: true);
  });
  test('a retracted answer stays gone after a restart and only pending answers can be retracted', () async {
    final outbox = SqlLearningOutbox(db, scope);
    final kept = event('kept');
    final wrong = event('wrong');
    final sent = event('sent');
    for (final item in [kept, wrong, sent]) {
      await outbox.enqueue(item);
    }
    await outbox.settle([sent], const FeedbackAck(accepted: 1, duplicates: 0, rejected: []));
    expect(await outbox.retract(wrong), isTrue);
    expect(await outbox.retract(wrong), isFalse);
    expect(await outbox.retract(sent), isFalse);
    expect(await outbox.retract(event('unknown')), isFalse);

    final restarted = SqlLearningOutbox(db, scope);
    expect((await restarted.pendingBatch()).map((item) => item.eventId), ['kept']);
    expect((await restarted.deliveryStatus()).map((status) => status.eventId), ['sent', 'kept']);
  });
  test('unresolved favorite survives restart and freezes its revision before the first send', () async {
    final pending = SqlLearningOutbox(db, scope);
    final repo = LibraryFake();
    final coordinator = LibraryCoordinator(repository: repo, store: pending, newId: () => 'deferred-favorite');
    await coordinator.set('card', true, canResolve: () => false);
    expect(repo.reads, 0);
    expect((await pending.pendingFavorites()).single.resolvedCommand, isNull);
    coordinator.retire();
    await db.close();

    db = await LearningDatabase.open('${directory.path}/learning.db', factory: databaseFactoryFfiNoIsolate);
    final restored = SqlLearningOutbox(db, scope);
    final restoredCoordinator = LibraryCoordinator(repository: repo, store: restored, newId: () => 'unused');
    repo.writeFailure = const NetworkException('Response lost');
    await expectLater(restoredCoordinator.flush(), throwsA(isA<NetworkException>()));
    final resolved = (await restored.pendingFavorites()).single.resolvedCommand!;
    expect(resolved.operationId, 'deferred-favorite');
    expect(resolved.expectedRevision, 0);
    expect(repo.reads, 1);
    repo.writeFailure = null;
    await restoredCoordinator.flush();
    expect(repo.reads, 1);
    expect(repo.commands.map((command) => command.toJson()), [resolved.toJson(), resolved.toJson()]);
    expect(await restored.pendingFavorites(), isEmpty);
  });

  test('credential revocation preserves feedback and favorite replay across restart', () async {
    const error = ApiException(statusCode: 401, code: 'unauthorized', message: 'authentication required');
    final store = SqlLearningOutbox(db, scope);
    final original = event('revoked-feedback');
    const favorite = FavoriteCommand(operationId: 'revoked-favorite', desiredState: true, expectedRevision: 0);
    await store.enqueue(original);
    await store.enqueueFavorite('card', favorite);
    final clock = FakeClock();
    final repo = FakeFeedbackRepository()
      ..failuresRemaining = 1
      ..failure = error;
    final uploader = FeedbackUploader(
      repository: repo,
      store: store,
      clock: clock,
      scheduler: ManualScheduler(clock),
      clientId: 'revoked',
    );
    final result = await uploader.flush();
    expect(result.error, same(error));
    expect(result.sent, 0);
    expect(result.remaining, 1);
    final library = LibraryFake()..failure = error;
    final coordinator = LibraryCoordinator(repository: library, store: store, newId: () => 'unused');
    await expectLater(coordinator.flush(), throwsA(same(error)));
    expect((await store.load()).single.toJson(), original.toJson());
    expect((await store.pendingFavorites()).single.resolvedCommand!.toJson(), favorite.toJson());
    expect((await store.deliveryStatus()).map((s) => s.state), ['pending', 'pending']);
    coordinator.retire();
    await uploader.dispose();
    await db.close();
    db = await LearningDatabase.open('${directory.path}/learning.db', factory: databaseFactoryFfiNoIsolate);
    final restored = SqlLearningOutbox(db, scope);
    expect((await restored.load()).single.toJson(), original.toJson());
    expect((await restored.pendingFavorites()).single.resolvedCommand!.toJson(), favorite.toJson());
    final authorized = FakeFeedbackRepository();
    final retry = FeedbackUploader(
      repository: authorized,
      store: restored,
      clock: clock,
      scheduler: ManualScheduler(clock),
      clientId: 'reauthorized',
    );
    expect((await retry.flush()).ok, true);
    library.failure = null;
    await LibraryCoordinator(repository: library, store: restored, newId: () => 'unused').flush();
    expect(authorized.batches.single.events.single.eventId, original.eventId);
    expect(library.commands.map((c) => c.operationId), ['revoked-favorite', 'revoked-favorite']);
    expect(await restored.pendingFavorites(), isEmpty);
    expect(await restored.load(), isEmpty);
    await retry.dispose();
  });
  test('unpublished rejection persists terminal status across restart', () async {
    final store = SqlLearningOutbox(db, scope);
    final rejected = event('unpublished'), pending = event('pending');
    await store.enqueue(rejected);
    await store.enqueue(pending);
    await store.settle(
      [rejected],
      const FeedbackAck(
        accepted: 0,
        duplicates: 0,
        rejected: [RejectedEvent(eventId: 'unpublished', reason: 'card_not_found')],
      ),
    );
    await db.close();
    db = await LearningDatabase.open('${directory.path}/learning.db', factory: databaseFactoryFfiNoIsolate);
    final reopened = SqlLearningOutbox(db, scope);
    expect((await reopened.load()).single.eventId, 'pending');
    final status = (await reopened.deliveryStatus()).firstWhere((s) => s.eventId == 'unpublished');
    expect(status.state, 'rejected');
    expect(status.disposition, isNull);
  });
  test('incremental ACK and restart preserve new enqueue and original payload', () async {
    final store = SqlLearningOutbox(db, scope);
    final a = event('a'), b = event('b');
    await store.enqueue(a);
    await store.enqueue(b);
    await store.settle([a], const FeedbackAck(accepted: 1, duplicates: 0));
    await db.close();
    db = await LearningDatabase.open('${directory.path}/learning.db', factory: databaseFactoryFfiNoIsolate);
    final reopened = SqlLearningOutbox(db, scope);
    expect((await reopened.load()).single.toJson(), b.toJson());
    expect((await reopened.deliveryStatus()).firstWhere((r) => r.eventId == 'a').disposition, isNull);
  });
  test('bounded recovery pages preserve immutable order and scope after settlements', () async {
    final store = SqlLearningOutbox(db, scope);
    for (var n = 0; n < 405; n++) {
      await store.enqueue(event('e-$n'));
    }
    final first = await store.pendingBatch();
    expect(first.length, 200);
    expect(first.first.eventId, 'e-0');
    await store.settle([first.first], const FeedbackAck(accepted: 1, duplicates: 0));
    final second = await store.pendingBatch(afterEventId: first.last.eventId);
    expect(second.length, 200);
    expect(second.first.eventId, 'e-200');
    final third = await store.pendingBatch(afterEventId: second.last.eventId);
    expect(third.map((e) => e.eventId), List.generate(5, (n) => 'e-${n + 400}'));
    await expectLater(store.pendingBatch(limit: 201), throwsArgumentError);
    final foreign = SqlLearningOutbox(
      db,
      AccountScope(server: scope.server, tenantId: scope.tenantId, userId: 'foreign'),
    );
    await expectLater(foreign.pendingBatch(afterEventId: first.last.eventId), throwsA(isA<LearningStoreException>()));
    final clock = FakeClock();
    final uploader = FeedbackUploader(
      repository: FakeFeedbackRepository(),
      store: store,
      clock: clock,
      scheduler: ManualScheduler(clock),
      clientId: 'bounded',
    );
    await uploader.start();
    expect(uploader.pending.map((e) => e.eventId), List.generate(404, (n) => 'e-${n + 1}'));
    await uploader.dispose();
  });
  test('incomplete duplicate unknown and contradictory ACK cannot consume pending', () async {
    final store = SqlLearningOutbox(db, scope);
    final a = event('a');
    await store.enqueue(a);
    for (final ack in [
      const FeedbackAck(accepted: 0, duplicates: 0),
      const FeedbackAck(
        accepted: 0,
        duplicates: 0,
        rejected: [RejectedEvent(eventId: 'alien', reason: 'bad')],
      ),
      const FeedbackAck(accepted: 1, duplicates: 0, receipts: []),
      const FeedbackAck(
        accepted: 1,
        duplicates: 0,
        receipts: [FeedbackReceipt(eventId: 'a', outcome: 'future')],
      ),
    ]) {
      await expectLater(store.settle([a], ack), throwsFormatException);
      expect((await store.load()).single.eventId, 'a');
    }
    await store.enqueue(a);
    await expectLater(store.enqueue(event('a', card: 'different')), throwsA(isA<LearningStoreException>()));
  });
  test('capacity refuses new admission without dropping accepted or failed work', () async {
    final store = SqlLearningOutbox(db, scope, maxPending: 1);
    await store.enqueue(event('a'));
    await expectLater(store.enqueue(event('b')), throwsA(isA<LearningStoreException>()));
    await store.block([event('a')]);
    await expectLater(store.enqueue(event('b')), throwsA(isA<LearningStoreException>()));
    expect((await store.deliveryStatus()).single.state, 'failed');
    expect(await store.load(), isEmpty);
  });
  test('scope generation prevents old enqueue ACK and favorite after erasure', () async {
    final a = SqlLearningOutbox(db, scope);
    await a.enqueue(event('a'));
    final other = AccountScope(server: scope.server, tenantId: 'other', userId: scope.userId);
    final b = SqlLearningOutbox(db, other);
    await b.enqueue(event('a'));
    final third = SqlLearningOutbox(
      db,
      AccountScope(server: scope.server, tenantId: scope.tenantId, userId: 'other-user'),
    );
    await third.enqueue(event('a'));
    await db.eraseMatching(scope, workspaceWide: true);
    await db.finishExternalCleanup(scope, workspaceWide: true);
    expect((await b.load()).single.eventId, 'a');
    await expectLater(a.enqueue(event('late')), throwsA(isA<LearningStoreException>()));
    await expectLater(third.load(), throwsA(isA<LearningStoreException>()));
    final reopened = SqlLearningOutbox(db, scope);
    expect(await reopened.load(), isEmpty);
    await reopened.enqueue(event('new'));
    await db.eraseMatching(scope, accountWide: true);
    await expectLater(b.load(), throwsA(isA<LearningStoreException>()));
  });
  test('migration source resurrected after ACK or erasure cannot reimport', () async {
    final raw = jsonEncode({
      'scope': scope.encoding,
      'items': [event('old').toJson()],
    });
    final key = 'ltk.feedback_queue.v2.${scopeKey(scope)}';
    SharedPreferences.setMockInitialValues({key: raw});
    final prefs = await SharedPreferences.getInstance();
    var store = SqlLearningOutbox(db, scope, migrate: LegacyFeedbackMigration(prefs).migrate);
    expect((await store.load()).single.eventId, 'old');
    expect(prefs.containsKey(key), false);
    await store.settle([event('old')], const FeedbackAck(accepted: 1, duplicates: 0));
    await prefs.setString(key, raw);
    store = SqlLearningOutbox(db, scope, migrate: LegacyFeedbackMigration(prefs).migrate);
    expect(await store.load(), isEmpty);
    await db.eraseMatching(scope);
    await db.finishExternalCleanup(scope);
    await prefs.setString(key, raw);
    store = SqlLearningOutbox(db, scope, migrate: LegacyFeedbackMigration(prefs).migrate);
    expect(await store.load(), isEmpty);
  });
  test('corrupt foreign changed and overbudget migration stays intact and atomic', () async {
    final key = 'ltk.feedback_queue.v2.${scopeKey(scope)}';
    for (final raw in [
      'broken',
      jsonEncode({
        'scope': scope.encoding,
        'items': [
          {...event('future').toJson(), 'unknown_field': true},
        ],
      }),
      jsonEncode({
        'scope': 'foreign',
        'items': [event('x').toJson()],
      }),
      jsonEncode({
        'scope': scope.encoding,
        'items': [event('x').toJson(), event('x', card: 'conflict').toJson()],
      }),
    ]) {
      SharedPreferences.setMockInitialValues({key: raw});
      final prefs = await SharedPreferences.getInstance();
      final store = SqlLearningOutbox(db, scope, migrate: LegacyFeedbackMigration(prefs).migrate);
      await expectLater(store.load(), throwsA(anything));
      expect(prefs.getString(key), raw);
      expect(await (await db.database).query('outbox'), isEmpty);
    }
  });
  test('failed local ACK commit resends original ID after server accepted', () async {
    final store = SqlLearningOutbox(db, scope);
    final clock = FakeClock();
    final repo = FakeFeedbackRepository();
    final uploader = FeedbackUploader(
      repository: repo,
      store: store,
      clock: clock,
      scheduler: ManualScheduler(clock),
      clientId: 'client',
    );
    await uploader.enqueue('session', event('same-id').event);
    await (await db.database).execute(
      "CREATE TRIGGER fail_ack BEFORE UPDATE OF state ON outbox BEGIN SELECT RAISE(ABORT,'ack failure'); END",
    );
    expect((await uploader.flush()).ok, false);
    expect((await store.load()).single.eventId, 'same-id');
    await (await db.database).execute('DROP TRIGGER fail_ack');
    expect((await uploader.flush(force: true)).ok, true);
    expect(repo.batches.map((b) => b.events.single.eventId).toList(), ['same-id', 'same-id']);
    await uploader.dispose();
  });
  test('favorite replay does not roll back later offline unstar; conflict stays blocked', () async {
    final store = SqlLearningOutbox(db, scope);
    const first = FavoriteCommand(operationId: 'first', desiredState: true, expectedRevision: 0);
    const second = FavoriteCommand(operationId: 'second', desiredState: false, expectedRevision: 1);
    await store.enqueueFavorite('card', first);
    await store.enqueueFavorite('card', second);
    await store.enqueueFavorite('card', first);
    expect((await store.favorite('card'))!.starred, false);
    await store.settleFavorite(
      const QueuedFavorite('card', first),
      const FavoriteState(cardId: 'card', starred: true, revision: 1),
    );
    expect((await store.favorite('card'))!.starred, false);
    await store.conflictFavorite(const QueuedFavorite('card', second));
    expect(await store.pendingFavorites(), isEmpty);
    expect((await store.deliveryStatus()).first.state, 'conflict');
  });
  test('corrupt and newer schema fail closed without rebuilding files', () async {
    final corrupt = File('${directory.path}/corrupt.db');
    await corrupt.writeAsString('private-corrupt-sentinel');
    await expectLater(
      LearningDatabase.open(corrupt.path, factory: databaseFactoryFfiNoIsolate),
      throwsA(isA<LearningStoreException>()),
    );
    expect(await corrupt.readAsString(), 'private-corrupt-sentinel');
    final path = '${directory.path}/newer.db';
    final newer = await databaseFactoryFfiNoIsolate.openDatabase(path);
    await newer.execute('PRAGMA user_version=99');
    await newer.close();
    await expectLater(
      LearningDatabase.open(path, factory: databaseFactoryFfiNoIsolate),
      throwsA(isA<LearningStoreException>()),
    );
  });
  test('real SQLITE_FULL rejects new event and preserves committed pending', () async {
    final store = SqlLearningOutbox(db, scope);
    await store.enqueue(event('kept'));
    final sql = await db.database;
    final pages = (await sql.rawQuery('PRAGMA page_count')).single.values.single as int;
    await sql.rawQuery('PRAGMA max_page_count=$pages');
    await expectLater(
      store.enqueue(event('full', card: 'x' * 12000)),
      throwsA(isA<LearningStoreException>().having((e) => e.kind, 'kind', LearningStoreFailure.full)),
    );
    expect((await store.load()).single.eventId, 'kept');
  });
  test('real write contention and read-only connection cannot clear pending', () async {
    final store = SqlLearningOutbox(db, scope);
    await store.enqueue(event('kept'));
    final connection = await databaseFactoryFfiNoIsolate.openDatabase(
      '${directory.path}/learning.db',
      options: OpenDatabaseOptions(singleInstance: false),
    );
    final sql = await db.database;
    await sql.execute('PRAGMA busy_timeout=0');
    final reached = Completer<void>();
    final resume = Completer<void>();
    final locked = connection.transaction((tx) async {
      await tx.rawUpdate('UPDATE scopes SET closed=closed');
      reached.complete();
      await resume.future;
    });
    await reached.future;
    try {
      await expectLater(
        store.enqueue(event('busy')),
        throwsA(isA<LearningStoreException>().having((e) => e.kind, 'kind', LearningStoreFailure.busy)),
      );
    } finally {
      resume.complete();
      await locked;
      await connection.close();
    }
    expect((await store.load()).single.eventId, 'kept');
    final readOnly = await databaseFactoryFfiNoIsolate.openDatabase(
      '${directory.path}/learning.db',
      options: OpenDatabaseOptions(singleInstance: false, readOnly: true),
    );
    final ro = SqlLearningOutbox(LearningDatabase(readOnly), scope);
    await expectLater(
      ro.enqueue(event('readonly')),
      throwsA(isA<LearningStoreException>().having((e) => e.kind, 'kind', LearningStoreFailure.readOnly)),
    );
    await readOnly.close();
    expect((await store.load()).single.eventId, 'kept');
  });
  test('migration SQL failure rolls back whole source; postcommit cleanup failure resumes only cleanup', () async {
    final key = 'ltk.feedback_queue.v2.${scopeKey(scope)}';
    final raw = jsonEncode({
      'scope': scope.encoding,
      'items': [event('first').toJson(), event('second').toJson()],
    });
    SharedPreferences.setMockInitialValues({key: raw});
    final prefs = await SharedPreferences.getInstance();
    await (await db.database).execute(
      "CREATE TRIGGER fail_import BEFORE INSERT ON outbox WHEN NEW.event_id='second' BEGIN SELECT RAISE(ABORT,'import failure'); END",
    );
    var store = SqlLearningOutbox(db, scope, migrate: LegacyFeedbackMigration(prefs).migrate);
    await expectLater(store.load(), throwsA(anything));
    expect(await (await db.database).query('outbox'), isEmpty);
    expect(prefs.getString(key), raw);
    await (await db.database).execute('DROP TRIGGER fail_import');
    store = SqlLearningOutbox(db, scope, migrate: LegacyFeedbackMigration(prefs, remove: (_) async => false).migrate);
    await expectLater(store.load(), throwsA(isA<LearningStoreException>()));
    expect((await (await db.database).query('outbox')).length, 2);
    // 模拟 commit 后已结算但旧键删除失败，重启不重新导入。
    await (await db.database).update('outbox', {'state': 'delivered'});
    store = SqlLearningOutbox(db, scope, migrate: LegacyFeedbackMigration(prefs).migrate);
    expect(await store.load(), isEmpty);
    expect(prefs.containsKey(key), false);
  });
  test('cleanup failure keeps durable closed scope and restart resumes deletion', () async {
    final store = SqlLearningOutbox(db, scope);
    await store.enqueue(event('kept-until-delete'));
    await (await db.database).execute(
      "CREATE TRIGGER fail_cleanup BEFORE DELETE ON outbox BEGIN SELECT RAISE(ABORT,'cleanup failure'); END",
    );
    await expectLater(db.eraseMatching(scope), throwsA(anything));
    expect(await (await db.database).query('cleanup_targets'), hasLength(1));
    await expectLater(store.enqueue(event('late')), throwsA(isA<LearningStoreException>()));
    await (await db.database).execute('DROP TRIGGER fail_cleanup');
    await db.close();
    db = await LearningDatabase.open('${directory.path}/learning.db', factory: databaseFactoryFfiNoIsolate);
    expect(await (await db.database).query('outbox'), isEmpty);
    expect(await (await db.database).query('cleanup_targets'), isEmpty);
    await expectLater(SqlLearningOutbox(db, scope).load(), throwsA(isA<LearningStoreException>()));
    await db.finishExternalCleanup(scope);
    expect(await SqlLearningOutbox(db, scope).load(), isEmpty);
  });
  test('closed scope startup cleanup removes exact legacy cache assets and exports only', () async {
    final other = AccountScope(server: scope.server, tenantId: scope.tenantId, userId: 'adjacent');
    await SqlLearningOutbox(db, scope).enqueue(event('a'));
    await SqlLearningOutbox(db, other).enqueue(event('b'));
    await db.eraseMatching(scope);
    final keys = {
      for (final s in [scope, other])
        'ltk.feedback_queue.v2.${scopeKey(s)}': jsonEncode({
          'scope': s.encoding,
          'items': [event('leftover').toJson()],
        }),
    };
    SharedPreferences.setMockInitialValues(keys);
    final prefs = await SharedPreferences.getInstance();
    final assets = Directory('${directory.path}/assets');
    for (final s in [scope, other]) {
      await Directory('${assets.path}/scoped-v2/${scopeKey(s)}').create(recursive: true);
      await File('${directory.path}/${scopeKey(s)}.json').writeAsString('private');
    }
    await LearningCleanup(
      database: db,
      prefs: prefs,
      assets: assets,
      eraseExport: (s) => File('${directory.path}/${scopeKey(s)}.json').delete().then((_) {}),
    ).resume();
    expect(prefs.containsKey('ltk.feedback_queue.v2.${scopeKey(scope)}'), false);
    expect(prefs.containsKey('ltk.feedback_queue.v2.${scopeKey(other)}'), true);
    expect(await Directory('${assets.path}/scoped-v2/${scopeKey(scope)}').exists(), false);
    expect(await Directory('${assets.path}/scoped-v2/${scopeKey(other)}').exists(), true);
    expect(await File('${directory.path}/${scopeKey(scope)}.json').exists(), false);
    expect(await File('${directory.path}/${scopeKey(other)}.json').exists(), true);
    await File('${directory.path}/${scopeKey(scope)}.json').writeAsString('new-export-after-completed-cleanup');
    await LearningCleanup(
      database: db,
      prefs: prefs,
      assets: assets,
      eraseExport: (s) => File('${directory.path}/${scopeKey(s)}.json').delete().then((_) {}),
    ).resume();
    expect(
      await File('${directory.path}/${scopeKey(scope)}.json').readAsString(),
      'new-export-after-completed-cleanup',
    );
  });
  test('recorded cleanup survives retirement failure while admitted final exposure can drain', () async {
    final store = SqlLearningOutbox(db, scope);
    await store.enqueue(event('old'));
    await db.prepareCleanup(scope, closeAdmission: false);
    await store.enqueue(event('final-exposure'));
    await expectLater(SqlLearningOutbox(db, scope).load(), throwsA(isA<LearningStoreException>()));
    await db.close();
    db = await LearningDatabase.open('${directory.path}/learning.db', factory: databaseFactoryFfiNoIsolate);
    await expectLater(SqlLearningOutbox(db, scope).load(), throwsA(isA<LearningStoreException>()));
    await db.finishExternalCleanup(scope);
    expect(await SqlLearningOutbox(db, scope).load(), isEmpty);
  });
}
