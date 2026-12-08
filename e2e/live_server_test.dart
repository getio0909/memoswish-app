// 集成层端到端冒烟测试：对真实运行的 memoswishd 走一遍客户端主链路。
//
// 快速层按 tag 排除；集成层必须设置环境变量：
//   MEMOSWISH_E2E_URL=http://127.0.0.1:8787 flutter test e2e/live_server_test.dart
//
// 覆盖：server-info → feed 首页 + 翻页 → 资产下载与 sha256 校验 → 埋点上报（含幂等去重）。
// 多租户服务器需额外提供 MEMOSWISH_E2E_TOKEN（JWT 或 ltk_ API Token）。

@Tags(['integration'])
@Timeout(Duration(seconds: 60))
library;

import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/config.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/data/api/api_repositories.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/data/cache/asset_disk_cache.dart';
import 'package:memoswish/data/storage/prefs_stores.dart';
import 'package:memoswish/domain/domain.dart';

import '../test/support/fakes.dart';
import '../test/support/legacy_environment.dart';

void main() {
  rejectLegacyEnvironment(Platform.environment);
  final url = Platform.environment['MEMOSWISH_E2E_URL'];
  final token = Platform.environment['MEMOSWISH_E2E_TOKEN'];

  group('live memoswishd', () {
    late MemoswishApi api;

    setUpAll(() {
      if (url == null || url.trim().isEmpty) {
        throw StateError('Integration prerequisite missing: MEMOSWISH_E2E_URL');
      }
      api = MemoswishApi(baseUrl: url, accessToken: token);
    });

    test('server-info is protocol-compatible', () async {
      final info = await api.serverInfo();
      expect(info.protocolMajor, AppConfig.supportedProtocolMajor);
    });

    test(
      'anonymous concept search returns card evidence from the seeded public snapshot',
      () async {
        final anonymous = MemoswishApi(baseUrl: api.baseUrl);
        addTearDown(anonymous.close);
        final community = CommunityRepository(anonymous);
        final page = await community.search('doubles', language: 'en', tag: 'starter');
        final deck = page.items.single;
        expect(deck.publicDeckId, 'starter-paper-folds');
        expect(deck.title, isNot(contains('doubles')));
        expect(deck.searchMatch?.matchingCardCount, 1);
        expect(deck.searchMatch?.snippets, contains(contains('Each fold doubles the previous stack')));
        expect((await community.search('doubles', language: 'zh', tag: 'starter')).items, isEmpty);
        await expectLater(
          community.detail(deck.publicDeckId),
          throwsA(isA<ApiException>().having((error) => error.statusCode, 'status', 401)),
        );
      },
      skip: Platform.environment['MEMOSWISH_E2E_COMMUNITY_STARTERS'] != '1'
          ? 'Requires the community starter fixture from make e2e-local'
          : false,
    );

    test('S6 scoped exports and confirmation errors round-trip through live HTTP', () async {
      final info = await api.serverInfo();
      expect(info.supportsLifecycle, true);
      final workspace = await api.exportWorkspace();
      expect(workspace.data.containsKey('cards'), true);
      expect(workspace.data.containsKey('users'), false);
      if (!info.requiresLogin) {
        final personal = await api.exportPersonalAccount();
        expect(personal.account.userId, 'usr_local');
        expect(personal.workspaces.single.tenantId, 'local');
        expect(personal.workspaces.single.exclusive, true);
        await expectLater(
          api.closeAccount(const CloseAccountRequest(confirmedUserId: 'usr_local', confirmedExclusiveWorkspaces: [])),
          throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 409)),
        );
      }
      await expectLater(
        api.deleteWorkspace(const WorkspaceConfirmation(confirmedTenantId: 'foreign')),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 400)),
      );
    });

    test('repository provenance stays live for all operations against actual HTTP', () async {
      final info = await api.serverInfo();
      final session = Session(
        mode: ConnectionMode.selfHosted,
        baseUrl: api.baseUrl,
        serverInfo: info,
        accessToken: token,
        user: info.requiresLogin ? await api.me() : null,
      );
      final scope = AccountScope.fromSession(session);
      final repository = ApiFeedRepository(
        api,
        sessionStore: ScopedFeedStore(MemorySessionStore(), scope),
        clock: FakeClock(),
      );
      final feed = await repository.fetchPage(limit: 5);
      expect(feed, isA<Live<FeedPage>>());
      expect((feed as Live<FeedPage>).scope, scope);
      final card = feed.value.items.first.card;
      final decks = await repository.fetchDecks();
      final results = <RepositoryResult<Object?>>[
        decks,
        await repository.fetchStats(),
        await repository.fetchStarredCards(),
        await repository.explainCard(card),
        await repository.exportDeck(decks.requireValue().first.id),
      ];
      for (final result in results) {
        expect(result, isA<Live<Object?>>());
        expect((result as Live<Object?>).scope, scope);
        expect(result.persistenceFailure, isNull);
      }
    });

    test('identified first pages and continuation receipts replay through live HTTP', () async {
      final requestId = 'e2e-${DateTime.now().microsecondsSinceEpoch}';
      final first = await api.feed(requestId: requestId, limit: 2);
      expect((await api.feed(requestId: requestId, limit: 2)).toJson(), first.toJson());
      final next = await api.feed(sessionId: first.sessionId, cursor: first.nextCursor, limit: 2);
      final replay = await api.feed(sessionId: first.sessionId, cursor: first.nextCursor, limit: 2);
      expect(replay.toJson(), next.toJson());
      expect(next.items.first.slot, first.items.last.slot + 1);
      await expectLater(
        api.feed(sessionId: first.sessionId, cursor: first.nextCursor, limit: 3),
        throwsA(isA<ApiException>()),
      );
    });

    test('feed pages, assets and feedback round-trip', () async {
      final first = await api.feed(limit: 5);
      expect(first.mode, 'learning');
      expect(first.policyVersion, isNotEmpty);
      expect(first.items.map((item) => item.deliveryId).toSet().length, first.items.length);
      expect(first.items.every((item) => item.deliveryId != null), isTrue);
      expect(FeedPage.fromJson(first.toJson()).toJson(), first.toJson());
      expect(first.items, isNotEmpty, reason: 'seed the server first (memoswishd seed)');
      expect(first.prefetch.windowAfter, greaterThan(0));

      final next = await api.feed(sessionId: first.sessionId, cursor: first.nextCursor, limit: 5);
      expect(next.sessionId, first.sessionId);

      // 下载第一张带 TTS 的卡片音频并校验 sha256
      final withTts = first.items.where((i) => i.card.tts != null).toList();
      if (withTts.isNotEmpty) {
        final dir = await Directory.systemTemp.createTemp('ltk-e2e-assets');
        addTearDown(() => dir.delete(recursive: true));
        final cache = AssetDiskCache(api: api, directory: dir);
        final asset = withTts.first.card.tts!.audio;
        final path = await cache.fetch(asset);
        final digest = crypto.sha256.convert(await File(path).readAsBytes()).toString();
        expect(digest, asset.sha256.toLowerCase());
        expect(cache.cachedPath(asset.sha256), path);
      }

      final item = first.items.first;
      final event = ImplicitFeedback(
        eventId: 'e2e-${DateTime.now().microsecondsSinceEpoch}',
        cardId: item.card.id,
        deliveryId: item.deliveryId,
        slot: item.slot,
        shownAt: DateTime.now().toUtc(),
        dwellTimeMs: 4200,
        loopCount: 1,
        swipeVelocity: 1.2,
        doubleTapped: true,
      );
      final batch = FeedbackBatch(
        sessionId: first.sessionId,
        clientId: 'client_e2e',
        sentAt: DateTime.now().toUtc(),
        events: [event],
      );
      final ack = await api.submitFeedback(batch);
      expect(ack.accepted + ack.duplicates, 1);
      // 同一 event_id 再发一次应被幂等去重
      final again = await api.submitFeedback(batch);
      expect(again.duplicates, 1);

      // 验证学习统计、重点记忆库、AI 深度解析与卡组导出
      final stats = await api.stats();
      expect(stats.totalCards, greaterThan(0));
      expect(stats.seenCards, greaterThanOrEqualTo(1));
      expect(stats.starredCards, greaterThanOrEqualTo(1));

      final starred = await api.starredCards();
      expect(starred.any((c) => c.id == item.card.id), isTrue);

      final explanation = await api.explainCard(item.card.id, question: 'Why is this important?');
      expect(explanation.cardId, item.card.id);
      expect(explanation.summary, isNotEmpty);

      final decks = await api.decks();
      expect(decks, isNotEmpty);
      final pack = await api.exportDeck(decks.first.id);
      expect(pack.deck.id, decks.first.id);
      expect(pack.cards, isNotEmpty);

      // 验证用量快照与 GDPR 账户全量数据导出
      final usage = await api.fetchUsage();
      expect(usage['plan'], isNotEmpty);
      final exported = await api.exportAccountData();
      expect(exported['decks'], isA<List<Object?>>());
      expect(exported['user'], isA<Map<String, Object?>>());
    });
  });
}
