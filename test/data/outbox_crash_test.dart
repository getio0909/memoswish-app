import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/data/storage/learning_database.dart';
import 'package:memoswish/data/storage/learning_outbox.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<Process> _startFlutter(
  List<String> arguments, {
  required String? root,
  required bool windows,
  Future<Process> Function(String, List<String>) start = Process.start,
}) async {
  final executable = windows ? 'flutter.bat' : 'flutter';
  final separator = windows ? '\\' : '/';
  for (final candidate in [
    if (root != null && root.isNotEmpty) '$root${separator}bin$separator$executable',
    executable,
  ]) {
    try {
      return await start(candidate, arguments);
    } on ProcessException {
      // 由操作系统判断候选项能否启动，包括文件存在但不可执行的情况。
    }
  }
  throw StateError('Cannot start Flutter from FLUTTER_ROOT/bin or PATH. Set FLUTTER_ROOT or add Flutter to PATH.');
}

class _FakeProcess implements Process {
  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  for (final (root, windows, available, attempts) in <(String?, bool, String?, List<String>)>[
    ('/sdk with spaces', false, '/sdk with spaces/bin/flutter', ['/sdk with spaces/bin/flutter']),
    (r'C:\SDK', true, r'C:\SDK\bin\flutter.bat', [r'C:\SDK\bin\flutter.bat']),
    ('/unusable-sdk', false, 'flutter', ['/unusable-sdk/bin/flutter', 'flutter']),
    (null, true, 'flutter.bat', ['flutter.bat']),
    ('', false, null, ['flutter']),
  ]) {
    test('Flutter worker launch with root=$root and windows=$windows', () async {
      final actual = <String>[];
      final process = _FakeProcess();
      final launch = _startFlutter(
        const ['test', '--no-pub'],
        root: root,
        windows: windows,
        start: (executable, arguments) async {
          actual.add(executable);
          expect(arguments, ['test', '--no-pub']);
          if (executable == available) return process;
          throw ProcessException(executable, arguments, 'Cannot execute test fixture');
        },
      );
      if (available == null) {
        await expectLater(
          launch,
          throwsA(isA<StateError>().having((error) => error.message, 'message', contains('FLUTTER_ROOT/bin or PATH'))),
        );
      } else {
        expect(await launch, same(process));
      }
      expect(actual, attempts);
    });
  }

  for (final before in [true, false]) {
    test('SIGKILL at enqueue commit boundary before=$before', () async {
      final directory = await Directory.systemTemp.createTemp('outbox-crash-');
      addTearDown(() => directory.delete(recursive: true));
      final path = '${directory.path}/learning.db';
      final marker = File('${directory.path}/ready');
      final child = await _startFlutter(
        [
          'test',
          '--no-pub',
          'test/support/outbox_crash_worker.dart',
          '--dart-define=CRASH_DATABASE=$path',
          '--dart-define=CRASH_MARKER=${marker.path}',
          '--dart-define=CRASH_BEFORE_COMMIT=$before',
        ],
        root: Platform.environment['FLUTTER_ROOT'],
        windows: Platform.isWindows,
      );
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
      }
    }, timeout: const Timeout(Duration(minutes: 2)));
  }
}
