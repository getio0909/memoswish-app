import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/data/storage/learning_database.dart';
import 'package:memoswish/data/storage/learning_outbox.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  for (final before in [true, false]) {
    test('SIGKILL at enqueue commit boundary before=$before', () async {
      final directory = await Directory.systemTemp.createTemp('outbox-crash-');
      final path = '${directory.path}/learning.db';
      final marker = File('${directory.path}/ready');
      final flutter = '${Platform.environment['HOME']}/.local/opt/flutter/bin/flutter';
      final child = await Process.start(flutter, [
        'test',
        '--no-pub',
        'test/support/outbox_crash_worker.dart',
        '--dart-define=CRASH_DATABASE=$path',
        '--dart-define=CRASH_MARKER=${marker.path}',
        '--dart-define=CRASH_BEFORE_COMMIT=$before',
      ]);
      final output = StringBuffer();
      final err = StringBuffer();
      final stdoutDone = child.stdout.transform(utf8.decoder).listen(output.write).asFuture<void>();
      final stderrDone = child.stderr.transform(utf8.decoder).listen(err.write).asFuture<void>();
      int? engine;
      try {
        await (() async {
          while (!await marker.exists()) {
            await Future<void>.delayed(const Duration(milliseconds: 30));
          }
        })().timeout(
          const Duration(seconds: 45),
          onTimeout: () => throw StateError('Crash worker not ready: $output $err'),
        );
        engine = int.parse(await marker.readAsString());
        expect(Process.killPid(engine, ProcessSignal.sigkill), true);
        expect(await child.exitCode, isNot(0));
        await Future.wait([stdoutDone, stderrDone]);
        sqfliteFfiInit();
        final db = await LearningDatabase.open(path, factory: databaseFactoryFfiNoIsolate);
        final store = SqlLearningOutbox(db, AccountScope(server: 'https://crash.example', tenantId: 't', userId: 'u'));
        final items = await store.load();
        if (before) {
          expect(items, isEmpty);
        } else {
          expect(items.single.eventId, 'crash-event');
          expect(items.single.sessionId, 'original-session');
          expect(items.single.event.deliveryId, 'original-delivery');
        }
        await db.close();
      } finally {
        if (engine != null) Process.killPid(engine, ProcessSignal.sigkill);
        child.kill(ProcessSignal.sigkill);
        await directory.delete(recursive: true);
      }
    }, timeout: const Timeout(Duration(minutes: 2)));
  }
}
