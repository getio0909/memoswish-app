// 资产磁盘缓存 LRU 容量淘汰、钉住保护与离线信息流快照恢复单元测试。

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/data/api/api_repositories.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/data/cache/asset_disk_cache.dart';
import 'package:memoswish/data/storage/prefs_stores.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/engine/prefetch/prefetch_ring_buffer.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fakes.dart';

class _StubDownloadApi extends MemoswishApi {
  _StubDownloadApi() : super(baseUrl: 'http://127.0.0.1:8787');

  bool offline = false;
  final Map<String, Uint8List> payloads = {};

  AssetRef registerPayload(String label, int byteCount) {
    final bytes = Uint8List.fromList(List<int>.generate(byteCount, (i) => (i + label.codeUnitAt(0)) & 0xFF));
    final sha = crypto.sha256.convert(bytes).toString();
    payloads[sha] = bytes;
    return AssetRef(
      key: 'tenants/local/tts/$sha.wav',
      url: '/assets/tenants/local/tts/$sha.wav',
      mime: 'audio/wav',
      bytes: byteCount,
      sha256: sha,
    );
  }

  @override
  Future<void> download(Uri url, String savePath, {int? expectedBytes}) async {
    final seg = url.pathSegments.last;
    final sha = seg.split('.').first;
    final bytes = payloads[sha];
    if (bytes == null) {
      throw NetworkException('missing stub payload for $sha');
    }
    await File(savePath).writeAsBytes(bytes, flush: true);
  }

  @override
  Future<FeedPage> feed({String? sessionId, String? cursor, String? requestId, int? limit, String? deckId}) async {
    if (offline) {
      throw const NetworkException('offline');
    }
    return FeedPage.fromJson(loadFixture('feed-page.json'));
  }
}

class _DelayedFeedApi extends MemoswishApi {
  _DelayedFeedApi() : super(baseUrl: 'https://learn.example');
  final pendingPages = <Completer<FeedPage>>[];
  @override
  Future<FeedPage> feed({String? sessionId, String? cursor, String? requestId, int? limit, String? deckId}) {
    final pending = Completer<FeedPage>();
    pendingPages.add(pending);
    return pending.future;
  }
}

void main() {
  group('AssetDiskCache LRU eviction and pinning', () {
    test('retained feed readiness follows real LRU eviction and failed refetch', () async {
      final dir = await Directory.systemTemp.createTemp('ltk-s25-readiness-');
      addTearDown(() => dir.delete(recursive: true));
      final api = _StubDownloadApi();
      addTearDown(api.close);
      final first = api.registerPayload('first', 1000);
      final next = api.registerPayload('next', 1000);
      final cache = AssetDiskCache(api: api, directory: dir, maxBytes: 1000);
      await cache.init();
      final ring = PrefetchRingBuffer(assets: cache, windowBefore: 0, windowAfter: 0);
      ring.appendPage(
        FeedPage(
          sessionId: 's',
          nextCursor: 'next',
          items: [
            FeedItem(
              slot: 0,
              reason: FeedReason.new_,
              card: testCard('a', tts: first),
            ),
            FeedItem(
              slot: 1,
              reason: FeedReason.new_,
              card: testCard('b', tts: next),
            ),
          ],
          prefetch: const PrefetchManifest(windowBefore: 0, windowAfter: 0, entries: []),
          generatedAt: DateTime.utc(2026),
        ),
      );
      expect(await ring.ensureReady(0), isTrue);
      expect(await ring.ensureReady(1), isTrue);
      expect(cache.cachedPath(first.sha256), isNull);
      expect(ring.isReady(0), isFalse);
      expect(await ring.ensureReady(0), isTrue);
      expect(await ring.ensureReady(1), isTrue);
      api.payloads.remove(first.sha256);
      expect(await ring.ensureReady(0), isFalse);
      expect(ring.isReady(0), isFalse);
      ring.retire();
    });

    test('evicts least-recently-used unpinned files when totalBytes exceeds maxBytes', () async {
      final dir = await Directory.systemTemp.createTemp('ltk-lru-test-');
      addTearDown(() => dir.delete(recursive: true));

      final api = _StubDownloadApi();
      final a1 = api.registerPayload('a', 1000);
      final a2 = api.registerPayload('b', 1000);
      final a3 = api.registerPayload('c', 1000);

      final cache = AssetDiskCache(api: api, directory: dir, maxBytes: 2500);
      await cache.init();

      final p1 = await cache.fetch(a1);
      final p2 = await cache.fetch(a2);
      expect(cache.totalBytes, 2000);
      expect(File(p1).existsSync(), isTrue);
      expect(File(p2).existsSync(), isTrue);

      // 访问 a1 使其变为最近使用，此时 a2 成为最久未使用（LRU）
      expect(cache.cachedPath(a1.sha256), p1);

      // 下载 a3 后总大小达到 3000 > 2500，应自动驱逐 a2 并保留 a1、a3
      final p3 = await cache.fetch(a3);
      expect(cache.totalBytes, 2000);
      expect(cache.cachedPath(a2.sha256), isNull);
      expect(File(p2).existsSync(), isFalse);
      expect(cache.cachedPath(a1.sha256), p1);
      expect(cache.cachedPath(a3.sha256), p3);
    });

    test('pinnedSha256s protects active window files from LRU eviction', () async {
      final dir = await Directory.systemTemp.createTemp('ltk-pin-test-');
      addTearDown(() => dir.delete(recursive: true));

      final api = _StubDownloadApi();
      final a1 = api.registerPayload('1', 1000);
      final a2 = api.registerPayload('2', 1000);
      final a3 = api.registerPayload('3', 1000);

      // 钉住 a1，即使它是更早写入的也不应被淘汰
      final cache = AssetDiskCache(api: api, directory: dir, maxBytes: 2200, pinnedSha256s: {a1.sha256});
      await cache.init();

      final p1 = await cache.fetch(a1);
      final p2 = await cache.fetch(a2);
      final p3 = await cache.fetch(a3);

      expect(cache.pinnedSha256s, contains(a1.sha256));
      expect(cache.cachedPath(a1.sha256), p1);
      expect(cache.cachedPath(a2.sha256), isNull);
      expect(File(p2).existsSync(), isFalse);
      expect(cache.cachedPath(a3.sha256), p3);

      // 当全部文件都被钉住时，允许暂时超出上限而不误删正在播放的文件
      cache.setPinned({a1.sha256, a2.sha256, a3.sha256});
      await cache.fetch(a2);
      expect(cache.totalBytes, 3000);

      // 解除钉住后立即回落到容量上限以内
      cache.setPinned({a3.sha256});
      expect(cache.totalBytes, lessThanOrEqualTo(2200));
      expect(cache.cachedPath(a3.sha256), p3);
    });
  });

  group('Offline FeedPage snapshot cache', () {
    test('PrefsSessionStore persists and restores cached FeedPage and ApiFeedRepository falls back offline', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final store = PrefsSessionStore(prefs);
      final api = _StubDownloadApi();
      final scoped = ScopedFeedStore(store, AccountScope(server: api.baseUrl, tenantId: 'local', userId: 'local'));
      final repo = ApiFeedRepository(api, sessionStore: scoped, clock: FakeClock());

      // 在线拉取首页时自动写入本地快照
      final onlinePage = await repo.fetchPage();
      expect(onlinePage.requireValue().sessionId, 'sess_0192f3a0');
      expect(scoped.loadCachedFeedPage()?.page.sessionId, 'sess_0192f3a0');

      // 断网启动时优先恢复上次缓存的 FeedPage
      api.offline = true;
      final restoredPage = await repo.fetchPage();
      expect(restoredPage.requireValue().sessionId, 'sess_0192f3a0');
      expect(restoredPage.requireValue().items, hasLength(2));

      // 无可信快照时返回失败，禁止伪造演示成功
      SharedPreferences.setMockInitialValues({});
      final emptyPrefs = await SharedPreferences.getInstance();
      final emptyRepo = ApiFeedRepository(
        api,
        clock: FakeClock(),
        sessionStore: ScopedFeedStore(
          PrefsSessionStore(emptyPrefs),
          AccountScope(server: api.baseUrl, tenantId: 'local', userId: 'local'),
        ),
      );
      final demoFallback = await emptyRepo.fetchPage();
      expect(demoFallback, isA<Failed<FeedPage>>());
    });
  });
  test('late first page cannot overwrite a newer same-deck snapshot or retired scope', () async {
    final storage = MemorySessionStore();
    final scope = AccountScope(server: 'https://learn.example', tenantId: 't', userId: 'u');
    final snapshots = ScopedFeedStore(storage, scope);
    final api = _DelayedFeedApi();
    final repository = ApiFeedRepository(api, sessionStore: snapshots, clock: FakeClock());
    final old = repository.fetchPage(deckId: 'deck');
    final fresh = repository.fetchPage(deckId: 'deck');
    final page = FeedPage.fromJson(loadFixture('feed-page.json'));
    api.pendingPages[1].complete(FeedPage.fromJson({...page.toJson(), 'session_id': 'fresh'}));
    await fresh;
    api.pendingPages[0].complete(page);
    await old;
    expect(snapshots.loadCachedFeedPage(deckId: 'deck')!.page.sessionId, 'fresh');
    final late = repository.fetchPage(deckId: 'deck');
    await snapshots.retire();
    api.pendingPages[2].complete(page);
    await late;
    expect(storage.loadCachedFeedPage(scope: scope, deckId: 'deck')!.page.sessionId, 'fresh');
  });
}
