import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/engine/prefetch/prefetch_ring_buffer.dart';

import '../support/fakes.dart';

void main() {
  test('10000 swipes bound items, slots, manifests and download bookkeeping', () async {
    final assets = FakeAssetRepository();
    final ring = PrefetchRingBuffer(assets: assets)..appendPage(testPage(10));
    var next = 10;
    for (var position = 0; position < 10000; position++) {
      ring.setCurrentIndex(position);
      ring.compactForNextPage();
      if (ring.needsNextPage) {
        final count = ring.available.clamp(1, 10);
        ring.appendPage(testPage(count, firstSlot: next));
        next += count;
      }
      await Future<void>.delayed(Duration.zero);
      expect(ring.length, lessThanOrEqualTo(64));
      expect(ring.slotCount, ring.length);
      expect(ring.manifestCount, ring.length);
      expect(ring.itemAt(position)!.slot, position);
      expect(ring.inFlightShas.length, lessThanOrEqualTo(3));
      expect(ring.pendingShas.length, lessThanOrEqualTo(9));
      // 模拟磁盘有界 LRU，测试假仓储自身也不保留历史文件。
      assets.cached.removeWhere((sha) => !ring.residentShas.contains(sha));
    }
    expect(ring.baseOffset, greaterThan(9900));
    expect(ring.itemAt(ring.baseOffset - 1), isNull);
  });
  test('evicted replay cannot return, malformed and oversized pages are atomic failures', () {
    final ring = PrefetchRingBuffer(assets: FakeAssetRepository())..appendPage(testPage(64));
    ring.setCurrentIndex(59);
    ring.compactForNextPage();
    final base = ring.baseOffset;
    final slots = ring.items.map((item) => item.slot).toList();
    expect(ring.appendPage(testPage(10)), 0);
    expect(ring.items.map((item) => item.slot), slots);
    final page = testPage(2, firstSlot: 64);
    final malformed = FeedPage(
      sessionId: page.sessionId,
      items: page.items.reversed.toList(),
      nextCursor: 'bad',
      prefetch: page.prefetch,
      generatedAt: page.generatedAt,
    );
    expect(() => ring.appendPage(malformed), throwsFormatException);
    expect(() => ring.appendPage(testPage(65, firstSlot: 64)), throwsFormatException);
    expect(ring.items.map((item) => item.slot), slots);
    expect(ring.baseOffset, base);
    expect(ring.appendPage(testPage(10, firstSlot: 60)), 6);
  });
  test('repository eviction clears readiness and a retained card downloads again', () async {
    final assets = FakeAssetRepository();
    final ring = PrefetchRingBuffer(assets: assets)..appendPage(testPage(10));
    expect(await ring.ensureReady(0), isTrue);
    assets.cached.clear();
    expect(ring.isReady(0), isFalse);
    expect(await ring.ensureReady(0), isTrue);
    expect(assets.fetchCounts['sha0'], 2);
  });
  test('retired download cannot restart pump or overwrite a new ring pin set', () async {
    final assets = FakeAssetRepository(autoComplete: false);
    final old = PrefetchRingBuffer(assets: assets, maxConcurrent: 1)..appendPage(testPage(10));
    old.setCurrentIndex(0);
    old.retire();
    final next = PrefetchRingBuffer(assets: assets, maxConcurrent: 1)..appendPage(testPage(10, firstSlot: 100));
    next.setCurrentIndex(0);
    final pins = Set.of(assets.pinned);
    assets.completeFetch('sha0');
    await Future<void>.delayed(Duration.zero);
    expect(assets.fetchOrder, ['sha0', 'sha100']);
    expect(assets.pinned, pins);
    expect(old.length, 0);
    expect(old.isReady(0), isFalse);
    expect(await old.ensureReady(0), isFalse);
  });
  test('server window hints are clamped and invalid capacity rejected', () {
    expect(() => PrefetchRingBuffer(assets: FakeAssetRepository(), capacity: 19), throwsArgumentError);
    final page = testPage(10);
    final ring = PrefetchRingBuffer(assets: FakeAssetRepository())
      ..appendPage(
        FeedPage(
          sessionId: page.sessionId,
          items: page.items,
          nextCursor: 'n',
          generatedAt: page.generatedAt,
          prefetch: const PrefetchManifest(windowBefore: 100000, windowAfter: 100000, entries: []),
        ),
      );
    expect(ring.windowBefore, 16);
    expect(ring.windowAfter, 16);
  });
}
