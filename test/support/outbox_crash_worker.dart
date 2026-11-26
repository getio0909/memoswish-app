import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/data/storage/learning_database.dart';
import 'package:memoswish/data/storage/learning_outbox.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

// 父测试只在明确断点收到进程身份后强杀本测试引擎。
void main() {
  test('crash worker', () async {
    const path = String.fromEnvironment('CRASH_DATABASE');
    const marker = String.fromEnvironment('CRASH_MARKER');
    const before = bool.fromEnvironment('CRASH_BEFORE_COMMIT');
    // 原子发布完整进程身份，避免父进程在创建与写入之间读取空标记。
    Future<void> ready() async {
      final pending = File('$marker.pending');
      await pending.writeAsString('$pid', flush: true);
      await pending.rename(marker);
    }

    sqfliteFfiInit();
    final db = await LearningDatabase.open(path, factory: databaseFactoryFfiNoIsolate);
    final scope = AccountScope(server: 'https://crash.example', tenantId: 't', userId: 'u');
    final store = SqlLearningOutbox(db, scope);
    await store.initialize();
    final item = QueuedFeedback(
      sessionId: 'original-session',
      event: ImplicitFeedback(
        eventId: 'crash-event',
        deliveryId: 'original-delivery',
        cardId: 'card',
        slot: 1,
        shownAt: DateTime.utc(2026),
        dwellTimeMs: 1000,
        loopCount: 1,
        swipeVelocity: 0,
      ),
    );
    if (before) {
      await db.transaction((tx) async {
        await tx.insert('outbox', {
          'scope': scope.encoding,
          'event_id': 'uncommitted',
          'kind': 'feedback',
          'payload': '{}',
          'bytes': 2,
          'state': 'pending',
        });
        await ready();
        await Completer<void>().future;
      });
    } else {
      await store.enqueue(item);
      await ready();
      await Completer<void>().future;
    }
  }, timeout: const Timeout(Duration(minutes: 2)));
}
