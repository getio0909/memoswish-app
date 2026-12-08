import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/domain/domain.dart';

import '../../e2e/test_daemon.dart';

Future<String> startIsolatedLearningDaemon({
  String extraConfig = '',
  String rootConfig = 'mode = "single_user"',
}) async {
  final e2eUrl = Platform.environment['MEMOSWISH_E2E_URL'];
  if (e2eUrl == null || e2eUrl.trim().isEmpty) {
    throw StateError('Integration prerequisite missing: MEMOSWISH_E2E_URL');
  }
  final fixture = await Directory.systemTemp.createTemp('memoswish-learning-e2e-');
  addTearDown(() => fixture.delete(recursive: true));
  final config = File('${fixture.path}/test.toml');
  // 只准备学习场景所需的数据，启动时不生成演示卡组和发音。
  await config.writeAsString('''
$rootConfig
seed_demo = false
[tts]
default_engine = "placeholder"
auto_detect_espeak = false
$extraConfig
''');

  final process = await Process.start(
    testDaemonPath,
    [
      '--config',
      config.path,
      '--data-dir',
      '${fixture.path}/data',
      '--bind',
      '${InternetAddress.loopbackIPv4.address}:0',
      'serve',
    ],
    environment: {'NO_COLOR': '1', 'RUST_LOG': 'info,sqlx=warn,tower_http=warn'},
    includeParentEnvironment: false,
  );
  final ready = Completer<String>();
  final listening = RegExp(r'listening.*addr=([0-9.:]+)');
  final stderr = process.stderr.transform(utf8.decoder).transform(const LineSplitter()).listen((line) {
    final address = listening.firstMatch(line)?.group(1);
    if (address != null && !ready.isCompleted) ready.complete('http://$address');
  });
  final stdout = process.stdout.drain<void>();
  addTearDown(() async {
    process.kill();
    await process.exitCode;
    await stderr.cancel();
    await stdout;
  });
  // 等待监听事件或子进程退出，整个用例由测试框架的超时保护。
  return Future.any([
    ready.future,
    process.exitCode.then<String>((code) => throw StateError('Learning fixture exited before readiness: $code')),
  ]);
}

Future<FeedPage> issueFixtureCard(MemoswishApi api) async {
  final deck = await api.createContentDeck('Learning fixture', '', 'en');
  final card = await api.saveContentCard(
    CardSave(
      card: CardDraft(
        deckId: deck.id,
        front: const CardFace(title: 'Question'),
        back: const CardFace(title: 'Answer'),
      ),
      publish: true,
    ),
  );
  final page = await api.feed(deckId: deck.id, limit: 1);
  expect(page.items.single.card.id, card.id);
  return page;
}
