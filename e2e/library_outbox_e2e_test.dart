@Tags(['integration'])
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/data/api/api_repositories.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/data/storage/learning_database.dart';
import 'package:memoswish/data/storage/learning_outbox.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/engine/feedback/feedback_uploader.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:uuid/uuid.dart';

import '../test/support/fakes.dart';
import '../test/support/legacy_environment.dart';
import 'test_daemon.dart';

class LostResponse implements FeedbackRepository {
  LostResponse(this.repository);
  final FeedbackRepository repository;
  @override
  Future<FeedbackAck> submit(FeedbackBatch batch) async {
    await repository.submit(batch);
    throw const NetworkException('Response lost after server commit');
  }
}

void main() {
  rejectLegacyEnvironment(Platform.environment);
  for (final action in ['suspend', 'bury']) {
    test('real daemon $action preserves durable feedback across lost response and local restart', () async {
      final url = Platform.environment['MEMOSWISH_E2E_URL'];
      if (url == null || url.trim().isEmpty) throw StateError('Integration prerequisite missing: MEMOSWISH_E2E_URL');
      final fixture = await Directory.systemTemp.createTemp('p3-2-isolated-daemon-');
      final config = File('${fixture.path}/test.toml');
      await config.writeAsString('mode = "single_user"\nseed_demo = true\n');
      final environment = Map<String, String>.of(Platform.environment)
        ..removeWhere((key, _) => key.startsWith('MEMOSWISH_') || key == 'DATABASE_URL');
      environment['NO_COLOR'] = '1';
      environment['RUST_LOG'] = 'info,sqlx=warn';
      final process = await Process.start(
        File(testDaemonPath).absolute.path,
        ['--config', config.path, '--data-dir', fixture.path, '--bind', '127.0.0.1:0', 'serve'],
        environment: environment,
        includeParentEnvironment: false,
      );
      final ready = Completer<String>();
      final logs = process.stderr.transform(utf8.decoder).transform(const LineSplitter()).listen((line) {
        final address = RegExp(r'addr=([0-9.:]+)').firstMatch(line)?.group(1);
        if (address != null && !ready.isCompleted) ready.complete('http://$address');
      });
      final errors = process.stdout.drain<void>();
      unawaited(
        process.exitCode.then((code) {
          if (!ready.isCompleted) ready.completeError(StateError('Isolated daemon exited before readiness: $code'));
        }),
      );
      addTearDown(() async {
        process.kill();
        await process.exitCode;
        await logs.cancel();
        await errors;
        await fixture.delete(recursive: true);
      });
      final isolatedUrl = await ready.future.timeout(const Duration(seconds: 20));
      final api = MemoswishApi(baseUrl: isolatedUrl);
      final info = await api.serverInfo();
      expect(info.supportsLibrary, true);
      final page = await api.feed(limit: 1);
      final item = page.items.first;
      final favorite = (await api.library(LibraryQuery(cardId: item.card.id, limit: 1))).items.single.favorite;
      await api.setFavorite(
        item.card.id,
        FavoriteCommand(operationId: const Uuid().v4(), desiredState: false, expectedRevision: favorite.revision),
      );
      final directory = await Directory.systemTemp.createTemp('p3-2-live-');
      sqfliteFfiInit();
      var db = await LearningDatabase.open('${directory.path}/learning.db', factory: databaseFactoryFfiNoIsolate);
      final scope = AccountScope.fromSession(
        Session(mode: ConnectionMode.selfHosted, baseUrl: isolatedUrl, serverInfo: info),
      );
      final clock = FakeClock(start: page.generatedAt);
      final repo = ApiFeedbackRepository(api);
      final event = ImplicitFeedback(
        eventId: const Uuid().v4(),
        deliveryId: item.deliveryId,
        cardId: item.card.id,
        slot: item.slot,
        shownAt: page.generatedAt,
        dwellTimeMs: 9000,
        loopCount: 1,
        swipeVelocity: 0,
        doubleTapped: true,
      );
      var uploader = FeedbackUploader(
        repository: LostResponse(repo),
        store: SqlLearningOutbox(db, scope),
        clock: clock,
        scheduler: ManualScheduler(clock),
        clientId: 'p3-2-live',
      );
      try {
        await uploader.enqueue(page.sessionId, event);
        final control = await api.setCardControl(item.card.id, CardControlCommand(expectedRevision: 0, action: action));
        expect(
          (await api.library(LibraryQuery(cardId: item.card.id))).items.single.control!.toJson(),
          control.toJson(),
        );
        expect((await uploader.flush()).ok, false);
        expect(uploader.pending.single.eventId, event.eventId);
        await uploader.dispose();
        await db.close();
        db = await LearningDatabase.open('${directory.path}/learning.db', factory: databaseFactoryFfiNoIsolate);
        uploader = FeedbackUploader(
          repository: repo,
          store: SqlLearningOutbox(db, scope),
          clock: clock,
          scheduler: ManualScheduler(clock),
          clientId: 'p3-2-live',
        );
        await uploader.start();
        expect(uploader.pending.single.event.toJson(), event.toJson());
        expect((await uploader.flush()).ok, true);
        final history = await api.reviewHistory(const LibraryQuery(limit: 100));
        final accepted = history.items.where((e) => e.eventId == event.eventId).single;
        expect(accepted.control!.toJson(), control.toJson());
        expect(accepted.disposition, 'scheduled');
        expect((await api.library(LibraryQuery(cardId: item.card.id, limit: 1))).items.single.favorite.starred, false);
      } finally {
        await uploader.dispose();
        await db.close();
        api.close();
        await directory.delete(recursive: true);
      }
    });
  }
}
