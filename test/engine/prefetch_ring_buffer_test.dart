// 环形缓冲预加载测试：窗口、优先级、去重、逐出、命中统计与翻页触发。

import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/engine/prefetch/prefetch_ring_buffer.dart';

import '../support/fakes.dart';

void main() {
  for (final (field, changesContent) in [('revision', false), ('tts', true), ('attributes', true), ('reason', true)]) {
    test('retained delivery keeps active content when $field changes', () {
      final cachedPage = testPage(2);
      final original = cachedPage.items.first;
      final card = original.card.toJson();
      if (field != 'reason') {
        card[field] = switch (field) {
          'revision' => 2,
          'tts' => testCard('card0', tts: testAsset('new-track')).tts!.toJson(),
          _ => {'community_attribution': 'a' * 64},
        };
      }
      final live = FeedItem(
        slot: 0,
        reason: field == 'reason' ? FeedReason.surprise : original.reason,
        card: LearnCard.fromJson(card),
        deliveryId: 'live',
      );
      final ring = PrefetchRingBuffer(assets: FakeAssetRepository())..seedStartupPage(cachedPage);
      ring.setCurrentIndex(1);
      ring.setCurrentIndex(0);
      ring.appendStartupRefresh(
        FeedPage(
          sessionId: 'live',
          items: [live],
          nextCursor: 'next',
          prefetch: const PrefetchManifest(windowBefore: 0, windowAfter: 0, entries: []),
          generatedAt: cachedPage.generatedAt,
        ),
        lastSeen: 1,
        excludedCardIds: const {},
      );
      ring.setCurrentIndex(0);
      expect(ring.itemAt(0)!.deliveryId, changesContent ? original.deliveryId : 'live');
      ring.setCurrentIndex(1);
      expect(ring.itemAt(0), same(live));
      expect(ring.viewSlot(live), -1 - original.slot);
      ring.retire();
    });
  }

  test('excluded cards consume slots without installing items, manifests or downloads', () async {
    final assets = FakeAssetRepository();
    final ring = PrefetchRingBuffer(assets: assets);
    expect(ring.appendPage(testPage(3), excludedCardIds: {'card0', 'card2'}), 1);
    expect(ring.items.single.card.id, 'card1');
    expect(ring.manifestCount, 1);
    expect(ring.slotCount, 1);
    ring.setCurrentIndex(0);
    await Future<void>.delayed(Duration.zero);
    expect(assets.fetchOrder, ['sha1']);
    expect(ring.appendPage(testPage(3)), 0);
    expect(ring.items.single.card.id, 'card1');
    expect(ring.appendPage(testPage(1, firstSlot: 3), excludedCardIds: {'card3'}), 0);
    expect(ring.hasMore, isTrue);
    expect(ring.nextPageInFlight, isFalse);
    expect(ring.appendPage(testPage(1, firstSlot: 4)), 1);
    expect(ring.items.map((item) => item.slot), [1, 4]);
    ring.retire();
  });

  test('excluded cards retain manifest identity validation', () {
    final ring = PrefetchRingBuffer(assets: FakeAssetRepository());
    final malformed = testPage(1).toJson();
    final manifest = malformed['prefetch'] as Map<String, dynamic>;
    (manifest['entries'] as List<Map<String, dynamic>>).first['card_id'] = 'other';
    expect(() => ring.appendPage(FeedPage.fromJson(malformed), excludedCardIds: {'card0'}), throwsFormatException);
    expect(ring.items, isEmpty);
    expect(ring.manifestCount, 0);
    ring.retire();
  });

  test('window covers [i - before, i + after] and downloads current card first', () async {
    final assets = FakeAssetRepository(autoComplete: false);
    final ring = PrefetchRingBuffer(assets: assets, maxConcurrent: 1)..appendPage(testPage(12));
    final update = ring.setCurrentIndex(4);
    expect(update.start, 1);
    expect(update.end, 9);
    // 并发 1：当前卡最先下载，其后按向后距离排列，向前的卡排在最后
    expect(assets.fetchOrder, ['sha4']);
    expect(ring.pendingShas, ['sha5', 'sha6', 'sha7', 'sha8', 'sha9', 'sha3', 'sha2', 'sha1']);
    assets.completeFetch('sha4');
    await Future<void>.delayed(Duration.zero);
    expect(assets.fetchOrder, ['sha4', 'sha5']);
  });

  test('same sha256 is downloaded only once (dedupe across cards and windows)', () async {
    final shared = testAsset('shared-bgm', kind: 'bgm');
    final bgm = BgmBinding(
      track: BgmTrack(id: 'b', title: 'b', asset: shared, durationMs: 1000, bpm: 90, energy: 0.3, license: 'x'),
      themeKey: 't',
      baseVolume: 0.5,
    );
    final items = [
      for (var i = 0; i < 6; i++)
        FeedItem(
          slot: i,
          reason: FeedReason.new_,
          card: testCard('c$i', tts: testAsset('t$i'), bgm: bgm),
        ),
    ];
    final page = FeedPage(
      sessionId: 's',
      items: items,
      nextCursor: 'n',
      prefetch: const PrefetchManifest(windowBefore: 3, windowAfter: 5, entries: []),
      generatedAt: DateTime.utc(2026),
    );
    final assets = FakeAssetRepository();
    final ring = PrefetchRingBuffer(assets: assets, maxConcurrent: 8)..appendPage(page);
    ring.setCurrentIndex(0);
    await Future<void>.delayed(Duration.zero);
    ring.setCurrentIndex(1);
    ring.setCurrentIndex(2);
    await Future<void>.delayed(Duration.zero);
    expect(assets.fetchCounts['shared-bgm'], 1);
    expect(assets.fetchCounts.values.every((c) => c == 1), isTrue);
  });

  test('assets leaving the window are evicted and dropped from the queue', () {
    final assets = FakeAssetRepository(autoComplete: false);
    final ring = PrefetchRingBuffer(assets: assets, maxConcurrent: 1)..appendPage(testPage(20));
    ring.setCurrentIndex(0);
    expect(ring.residentShas, containsAll(['sha0', 'sha5']));
    final update = ring.setCurrentIndex(10);
    // 新窗口 [7, 15]
    expect(update.evicted, containsAll(['sha0', 'sha1', 'sha2', 'sha3', 'sha4', 'sha5']));
    expect(update.evicted, isNot(contains('sha7')));
    expect(ring.pendingShas, isNot(contains('sha1')));
    expect(ring.residentShas, containsAll(['sha7', 'sha15']));
    expect(ring.residentShas, isNot(contains('sha16')));
  });

  test('hit / miss accounting', () async {
    final assets = FakeAssetRepository(autoComplete: false, cached: {'sha0'});
    final ring = PrefetchRingBuffer(assets: assets)..appendPage(testPage(10));
    ring.setCurrentIndex(0);
    expect(ring.recordArrival(0), PrefetchOutcome.hit);
    expect(ring.recordArrival(1), PrefetchOutcome.miss);
    assets.completeFetch('sha1');
    await Future<void>.delayed(Duration.zero);
    expect(ring.isReady(1), isTrue);
    expect(ring.recordArrival(1), PrefetchOutcome.hit);
    expect(ring.stats.hits, 2);
    expect(ring.stats.misses, 1);
    expect(ring.stats.hitRate, closeTo(2 / 3, 1e-9));
  });

  test('ensureReady fetches immediately and times out when the network stalls', () async {
    final assets = FakeAssetRepository(autoComplete: false);
    final ring = PrefetchRingBuffer(assets: assets, maxConcurrent: 1)..appendPage(testPage(10));
    final ok = await ring.ensureReady(7, timeout: const Duration(milliseconds: 10));
    expect(ok, isFalse);
    expect(assets.pendingFetches, contains('sha7'));
    final later = ring.ensureReady(7, timeout: const Duration(seconds: 1));
    assets.completeFetch('sha7');
    expect(await later, isTrue);
  });

  test('cards without assets are always ready', () {
    final page = FeedPage(
      sessionId: 's',
      items: [FeedItem(slot: 0, reason: FeedReason.due, card: testCard('x'))],
      nextCursor: 'n',
      prefetch: const PrefetchManifest(windowBefore: 3, windowAfter: 5, entries: []),
      generatedAt: DateTime.utc(2026),
    );
    final ring = PrefetchRingBuffer(assets: FakeAssetRepository())..appendPage(page);
    expect(ring.recordArrival(0), PrefetchOutcome.hit);
  });

  test('next page is requested when remaining unseen <= window_after', () {
    final ring = PrefetchRingBuffer(assets: FakeAssetRepository())..appendPage(testPage(10));
    // 剩余未看 9 张、6 张：不翻页
    expect(ring.setCurrentIndex(0).needsNextPage, isFalse);
    expect(ring.setCurrentIndex(3).needsNextPage, isFalse);
    // 剩余 5 张 = window_after：触发翻页
    expect(ring.setCurrentIndex(4).needsNextPage, isTrue);
    ring.markNextPageRequested();
    // 请求在途时不重复触发
    expect(ring.setCurrentIndex(5).needsNextPage, isFalse);
    final added = ring.appendPage(testPage(10, firstSlot: 10));
    expect(added, 10);
    expect(ring.length, 20);
    expect(ring.setCurrentIndex(5).needsNextPage, isFalse);
    // 重复 slot 不会重复追加
    expect(ring.appendPage(testPage(3, firstSlot: 18)), 1);
  });

  test('empty page marks the feed as exhausted', () {
    final ring = PrefetchRingBuffer(assets: FakeAssetRepository())..appendPage(testPage(2));
    ring.markNextPageRequested();
    ring.appendPage(
      FeedPage(
        sessionId: 's',
        items: const [],
        nextCursor: 'n',
        prefetch: const PrefetchManifest(windowBefore: 3, windowAfter: 5, entries: []),
        generatedAt: DateTime.utc(2026),
      ),
    );
    expect(ring.hasMore, isFalse);
    expect(ring.setCurrentIndex(1).needsNextPage, isFalse);
  });

  test('uses window sizes from the server manifest', () {
    final ring = PrefetchRingBuffer(assets: FakeAssetRepository())
      ..appendPage(FeedPage.fromJson(loadFixture('feed-page.json')));
    expect(ring.windowBefore, 3);
    expect(ring.windowAfter, 5);
    // fixture slot 0 带 TTS + BGM 两个资产，slot 1 带 1 个图片资产
    expect(ring.assetsFor(0), hasLength(2));
    expect(ring.assetsFor(1), hasLength(1));
  });
}
