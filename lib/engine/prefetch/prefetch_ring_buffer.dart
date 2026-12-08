/// 环形缓冲预加载池（Ring-Buffer Pre-fetching）。
///
/// 以当前卡片为中心维护 `[index - windowBefore, index + windowAfter]` 窗口：
/// - 按“当前 → 向后 → 向前”的距离优先级、再按 manifest `priority` 排队下载资产；
/// - 同一 `sha256` 全局只下载一次（去重）；
/// - 窗口外的资产被逐出（取消排队、释放内存驻留）；
/// - 统计切卡时的命中 / 未命中；
/// - 剩余未看卡片 ≤ `windowAfter` 时提示拉取下一页。
///
/// 纯 Dart：只依赖领域层 [AssetRepository] 接口。
library;

import 'dart:async';
import 'dart:convert';

import '../../core/config.dart';
import '../../core/logging.dart';
import '../../domain/entities/card.dart';
import '../../domain/entities/community.dart';
import '../../domain/entities/community_feed_page.dart';
import '../../domain/entities/feed.dart';
import '../../domain/ports/audio_track_player.dart';
import '../../domain/repositories/repositories.dart';

/// 切卡时预加载结果。
enum PrefetchOutcome {
  /// 已校验文件在本地，播放器仍需完成加载和发声。
  hit,

  /// 文件尚未就绪，需要等待校验下载。
  miss,
}

/// 预加载统计。
class PrefetchStats {
  /// 构造统计。
  const PrefetchStats({this.hits = 0, this.misses = 0});

  /// 命中次数。
  final int hits;

  /// 未命中次数。
  final int misses;

  /// 命中率（无数据时为 1.0）。
  double get hitRate => hits + misses == 0 ? 1.0 : hits / (hits + misses);
}

/// 一次窗口移动的结果。
class WindowUpdate {
  /// 构造窗口更新结果。
  const WindowUpdate({
    required this.start,
    required this.end,
    required this.evicted,
    required this.scheduled,
    required this.needsNextPage,
  });

  /// 窗口起始下标（含）。
  final int start;

  /// 窗口结束下标（含）。
  final int end;

  /// 被逐出窗口的资产 sha256。
  final Set<String> evicted;

  /// 本次新加入下载队列的资产（按下载顺序）。
  final List<AssetRef> scheduled;

  /// 是否应发起下一页请求。
  final bool needsNextPage;
}

class _Pending {
  _Pending(this.asset, this.rank, this.priority, this.order);

  final AssetRef asset;
  final int rank;
  final int priority;
  final int order;
  Completer<String>? waiter;

  void cancel() => waiter?.completeError(StateError('Prefetch request retired'));
}

/// 环形缓冲预加载池。
class PrefetchRingBuffer {
  /// 构造预加载池。
  PrefetchRingBuffer({
    required AssetRepository assets,
    this.maxConcurrent = 3,
    this.capacity = AppConfig.retainedFeedItems,
    this.canFetch,
    int windowBefore = AppConfig.defaultWindowBefore,
    int windowAfter = AppConfig.defaultWindowAfter,
  }) : _assets = assets,
       _windowBefore = windowBefore,
       _windowAfter = windowAfter {
    if (capacity < AppConfig.feedPageLimit * 2 || maxConcurrent < 1 || windowBefore < 0 || windowAfter < 0) {
      throw ArgumentError('History must hold two pages, concurrency must be positive and windows nonnegative');
    }
  }

  static const _log = Logger('prefetch');

  /// 最大并发下载数。
  final int maxConcurrent;

  /// 保留卡片、slot 集合及 manifest 索引的共同上限。
  final int capacity;
  final bool Function()? canFetch;
  bool get _fetchAllowed => canFetch?.call() ?? true;

  final AssetRepository _assets;
  final List<MixedFeedItem> _items = [];
  final Map<int, PrefetchEntry> _entriesBySlot = {};
  final Set<int> _slots = {};
  final Map<FeedItem, PrefetchEntry?> _startupItems = {};
  final Map<FeedItem, int> _upgradedStartupSlots = {};
  ({FeedItem item, PrefetchEntry? manifest})? _deferredStartupUpgrade;
  final Map<String, Future<String>> _inFlight = {};
  List<_Pending> _pending = [];
  Set<String> _resident = {};
  int _windowBefore;
  int _windowAfter;
  int _currentIndex = 0;
  int _hits = 0;
  int _misses = 0;
  bool _hasMore = true;
  bool _nextPageInFlight = false;
  bool _retired = false;
  int _baseOffset = 0;
  int _lastSlot = -1;

  /// 保留列表首项的稳定逻辑位置。
  int get baseOffset => _baseOffset;

  /// 当前可接纳的新卡数量。
  int get available => capacity - length;

  /// 有界索引的观测值，供长会话回归使用。
  int get manifestCount => _entriesBySlot.length;
  int get slotCount => _slots.length;

  /// 按稳定逻辑位置读取卡片。
  FeedItem? itemAt(int index) {
    final local = index - _baseOffset;
    return local >= 0 && local < length && _items[local] is MixedLearningItem
        ? (_items[local] as MixedLearningItem).learning
        : null;
  }

  bool isStartupItem(FeedItem item) => _startupItems.containsKey(item);

  int? startupSlotOf(FeedItem item) => _upgradedStartupSlots[item] ?? (isStartupItem(item) ? item.slot : null);

  int viewSlot(FeedItem item) {
    final startupSlot = startupSlotOf(item);
    return startupSlot == null ? item.slot : -1 - startupSlot;
  }

  /// 启动快照与实时投递拥有独立的 slot 空间，保留快照的原始反馈身份。
  void seedStartupPage(FeedPage page) {
    if (_items.isNotEmpty || _retired) return;
    final cached = PrefetchRingBuffer(assets: _assets, capacity: capacity);
    cached.appendPage(page);
    _items.addAll(cached._items);
    for (final item in cached.items) {
      _startupItems[item] = cached._entriesBySlot[item.slot];
    }
  }

  /// 保留看到过的快照页；实时页原样追加，避免改写服务端序号。
  void appendStartupRefresh(FeedPage page, {required int lastSeen, required Set<String> excludedCardIds}) {
    final retained = lastSeen - _baseOffset + 1;
    final seenIds = _items.take(retained).whereType<MixedLearningItem>().map((entry) => entry.learning.card.id);
    final excluded = {...excludedCardIds, ...seenIds};
    final cachedTail = _items.sublist(retained);
    _items.removeRange(retained, _items.length);
    try {
      appendPage(page, excludedCardIds: excluded);
    } catch (_) {
      _items.addAll(cachedTail);
      rethrow;
    }
    for (final entry in cachedTail.whereType<MixedLearningItem>()) {
      _startupItems.remove(entry.learning);
    }

    final liveById = <String, FeedItem>{};
    for (final item in page.items) {
      if (!excludedCardIds.contains(item.card.id)) liveById.putIfAbsent(item.card.id, () => item);
    }
    final manifestBySlot = {for (final entry in page.prefetch.entries) entry.slot: entry};
    // 只在内容相同或卡片已离开视口时替换。当前曝光的反馈仍使用原投递。
    for (var index = 0; index < retained; index++) {
      final cached = (_items[index] as MixedLearningItem).learning;
      final live = liveById.remove(cached.card.id);
      if (live == null) continue;
      final manifest = manifestBySlot[live.slot];
      if (index + _baseOffset == _currentIndex &&
          (cached.reason != live.reason || !_sameContent(cached.card, live.card))) {
        _deferredStartupUpgrade = (item: live, manifest: manifest);
      } else {
        _upgradeStartupItem(index, live, manifest);
      }
    }
  }

  static bool _sameContent(LearnCard cached, LearnCard live) {
    // 比较渲染、播放和署名使用的字段，忽略版本号及时间戳。
    const metadata = {'revision', 'created_at', 'updated_at'};
    final cachedContent = cached.toJson()..removeWhere((key, _) => metadata.contains(key));
    final liveContent = live.toJson()..removeWhere((key, _) => metadata.contains(key));
    return jsonEncode(cachedContent) == jsonEncode(liveContent);
  }

  void _upgradeStartupItem(int index, FeedItem live, PrefetchEntry? manifest) {
    final cached = (_items[index] as MixedLearningItem).learning;
    _items[index] = MixedLearningItem(live);
    _startupItems.remove(cached);
    _upgradedStartupSlots[live] = cached.slot;
    _slots.add(live.slot);
    if (manifest != null) _entriesBySlot[live.slot] = manifest;
  }

  /// 仅在吸附后为下一页腾出空间，保留当前卡及全部未读卡。
  void compactForNextPage() {
    if (available >= AppConfig.feedPageLimit) return;
    final remove = (_currentIndex - _baseOffset - _windowBefore).clamp(0, length);
    for (final entry in _items.take(remove).whereType<MixedLearningItem>()) {
      final item = entry.learning;
      if (_startupItems.containsKey(item)) {
        _startupItems.remove(item);
        continue;
      }
      _upgradedStartupSlots.remove(item);
      _slots.remove(item.slot);
      _entriesBySlot.remove(item.slot);
    }
    _items.removeRange(0, remove);
    _baseOffset += remove;
  }

  /// 同步关闭旧池，迟到下载仅完成其已有 Future，不再派发下载或更新钉住集合。
  void retire() {
    if (_retired) return;
    _retired = true;
    for (final pending in _pending) {
      pending.cancel();
    }
    _pending.clear();
    _resident.clear();
    _assets.setPinned(const []);
    _items.clear();
    _slots.clear();
    _entriesBySlot.clear();
    _startupItems.clear();
    _upgradedStartupSlots.clear();
    _deferredStartupUpgrade = null;
  }

  /// 当前保留的信息流项，列表下标与逻辑位置相差 baseOffset。
  List<MixedFeedItem> get entries => List.unmodifiable(_items);
  List<FeedItem> get items => [for (final item in _items.whereType<MixedLearningItem>()) item.learning];

  /// 卡片总数。
  int get length => _items.length;

  /// 当前下标。
  int get currentIndex => _currentIndex;

  /// 向前窗口大小。
  int get windowBefore => _windowBefore;

  /// 向后窗口大小。
  int get windowAfter => _windowAfter;

  /// 当前窗口内驻留的资产 sha256。
  Set<String> get residentShas => Set.unmodifiable(_resident);

  /// 等待下载的资产 sha256（按顺序）。
  List<String> get pendingShas => _pending.map((p) => p.asset.sha256).toList(growable: false);

  /// 正在下载的资产 sha256。
  Set<String> get inFlightShas => _inFlight.keys.toSet();

  /// 统计信息。
  PrefetchStats get stats => PrefetchStats(hits: _hits, misses: _misses);

  /// 服务端是否可能还有更多卡片。
  bool get hasMore => _hasMore;

  /// 下一页请求是否进行中。
  bool get nextPageInFlight => _nextPageInFlight;

  /// 当前卡之后剩余未看的卡片数。
  int get remainingAfterCurrent => _items.isEmpty ? 0 : _baseOffset + _items.length - 1 - _currentIndex;

  /// 是否应发起下一页请求（剩余 ≤ windowAfter、还有更多、且没有请求在途）。
  bool get needsNextPage =>
      !_retired &&
      available >= AppConfig.feedPageLimit &&
      _hasMore &&
      !_nextPageInFlight &&
      remainingAfterCurrent <= _windowAfter;

  /// 追加一页数据（按 slot 去重），并采用服务端建议的窗口大小。返回实际新增条数。
  int appendPage(FeedPage page, {Set<String> excludedCardIds = const {}}) {
    if (_retired) return 0;
    var previous = -1;
    for (final item in page.items) {
      if (item.slot <= previous) throw const FormatException('Feed slots must be strictly increasing');
      previous = item.slot;
    }
    final fresh = page.items.where((item) => item.slot > _lastSlot).toList();
    final Iterable<MixedFeedItem> source = page is CommunityFeedPage
        ? page.entries
        : page.items.map(MixedLearningItem.new);
    final admitted = source
        .where(
          (entry) => switch (entry) {
            MixedLearningItem(:final learning) =>
              learning.slot > _lastSlot && !excludedCardIds.contains(learning.card.id),
            MixedCommunityPreview() => true,
          },
        )
        .toList();
    if (admitted.length > available) throw const FormatException('Feed page exceeds retained capacity');
    final freshBySlot = {for (final item in fresh) item.slot: item};
    for (final entry in page.prefetch.entries) {
      final item = freshBySlot[entry.slot];
      if (item != null && entry.cardId != item.card.id) {
        throw const FormatException('Prefetch manifest card does not match feed item');
      }
    }
    _nextPageInFlight = false;
    _items.addAll(admitted);
    _slots.addAll(admitted.whereType<MixedLearningItem>().map((entry) => entry.learning.slot));
    for (final e in page.prefetch.entries) {
      if (freshBySlot.containsKey(e.slot) && _slots.contains(e.slot)) _entriesBySlot[e.slot] = e;
    }
    // 被隐藏项仍消费原始 slot，防止回执重放将其重新放入窗口。
    if (page.items.isNotEmpty && page.items.last.slot > _lastSlot) _lastSlot = page.items.last.slot;
    if (page.prefetch.windowBefore > 0 || page.prefetch.windowAfter > 0) {
      _windowBefore = page.prefetch.windowBefore.clamp(0, capacity ~/ 4);
      _windowAfter = page.prefetch.windowAfter.clamp(0, capacity ~/ 4);
    }
    // 空页说明服务端暂时没有更多卡片
    if (source.isEmpty) {
      _hasMore = false;
    }
    return admitted.length;
  }

  /// 标记下一页请求已发出。
  void markNextPageRequested() => _nextPageInFlight = true;

  /// 标记下一页请求失败（允许稍后重试）。
  void markNextPageFailed() => _nextPageInFlight = false;

  /// 重新允许拉取更多（例如下拉刷新）。
  void resetHasMore() => _hasMore = true;

  /// 某张卡需要的全部资产：manifest 下发的 ∪ 卡片自身引用的，按 sha256 去重。
  List<AssetRef> assetsFor(int index) {
    final item = itemAt(index);
    if (item == null) {
      return const [];
    }
    final seen = <String>{};
    final out = <AssetRef>[];
    final fromManifest = _manifestFor(item)?.assets ?? const <AssetRef>[];
    for (final a in [...fromManifest, ...item.card.assets]) {
      if (seen.add(a.sha256)) {
        out.add(a);
      }
    }
    return out;
  }

  /// 资产是否已在本地。
  bool isAssetReady(String sha256) {
    return !_retired && _assets.cachedPath(sha256) != null;
  }

  AudioReadiness? assetReadiness(String digest) {
    if (_retired) return AudioReadiness.retired;
    if (isAssetReady(digest)) return AudioReadiness.verified;
    if (_assets is AssetReadinessSource &&
        (_assets as AssetReadinessSource).assetStage(digest) == AudioReadiness.downloaded) {
      return AudioReadiness.downloaded;
    }
    return null;
  }

  /// 某张卡的资产是否全部就绪（无资产的卡视为就绪）。
  bool isReady(int index) =>
      !_retired &&
      index >= _baseOffset &&
      index < _baseOffset + length &&
      assetsFor(index).every((a) => isAssetReady(a.sha256));

  /// 用户划到 [index] 时调用：记录命中 / 未命中。
  PrefetchOutcome recordArrival(int index) {
    if (isReady(index)) {
      _hits++;
      return PrefetchOutcome.hit;
    }
    _misses++;
    return PrefetchOutcome.miss;
  }

  /// 移动窗口中心到 [index]，重排下载队列并逐出窗口外资产。
  WindowUpdate setCurrentIndex(int index) {
    if (_retired || _items.isEmpty) {
      _currentIndex = 0;
      return const WindowUpdate(start: 0, end: -1, evicted: {}, scheduled: [], needsNextPage: true);
    }
    final nextIndex = index.clamp(_baseOffset, _baseOffset + _items.length - 1);
    final deferred = _deferredStartupUpgrade;
    // 尾页共用最后一张卡的预取窗口，但已离开该卡的曝光。
    if (deferred != null && index != _currentIndex) {
      _upgradeStartupItem(_currentIndex - _baseOffset, deferred.item, deferred.manifest);
      _deferredStartupUpgrade = null;
    }
    _currentIndex = nextIndex;
    final start = (_currentIndex - _windowBefore).clamp(_baseOffset, _baseOffset + _items.length - 1);
    final end = (_currentIndex + _windowAfter).clamp(_baseOffset, _baseOffset + _items.length - 1);

    // 按距离计算优先级：当前卡 0，向后第 k 张为 k，向前第 k 张排在全部向后卡之后
    final ranked = <_Pending>[];
    final newResident = <String>{};
    var order = 0;
    for (var i = start; i <= end; i++) {
      final d = i - _currentIndex;
      final rank = d >= 0 ? d : _windowAfter + (-d);
      final entryPriority = _manifestFor(itemAt(i))?.priority ?? 255;
      for (final a in assetsFor(i)) {
        newResident.add(a.sha256);
        ranked.add(_Pending(a, rank, entryPriority, order++));
      }
    }
    ranked.sort((a, b) {
      final r = a.rank.compareTo(b.rank);
      if (r != 0) {
        return r;
      }
      final p = a.priority.compareTo(b.priority);
      return p != 0 ? p : a.order.compareTo(b.order);
    });

    final evicted = _resident.difference(newResident);
    _resident = newResident;
    _assets.setPinned(_resident);

    // 重建等待队列：只保留窗口内、未就绪、未在下载中的资产，按 sha256 去重
    final seen = <String>{};
    final nextPending = <_Pending>[];
    for (final p in ranked) {
      final sha = p.asset.sha256;
      if (!seen.add(sha) || isAssetReady(sha) || _inFlight.containsKey(sha)) {
        continue;
      }
      nextPending.add(p);
    }
    final previous = {for (final pending in _pending) pending.asset.sha256: pending};
    final previouslyPending = previous.keys.toSet();
    _pending = [for (final pending in nextPending) pending..waiter = previous.remove(pending.asset.sha256)?.waiter];
    for (final pending in previous.values) {
      pending.cancel();
    }
    final scheduled = nextPending
        .where((p) => !previouslyPending.contains(p.asset.sha256))
        .map((p) => p.asset)
        .toList();
    _pump();

    return WindowUpdate(start: start, end: end, evicted: evicted, scheduled: scheduled, needsNextPage: needsNextPage);
  }

  PrefetchEntry? _manifestFor(FeedItem? item) =>
      item == null ? null : (_startupItems.containsKey(item) ? _startupItems[item] : _entriesBySlot[item.slot]);

  /// 立即以最高优先级获取某张卡的全部资产；在 [timeout] 内全部就绪返回 true。
  Future<bool> ensureReady(int index, {Duration timeout = AppConfig.prefetchMissTimeout}) async {
    if (_retired || itemAt(index) == null) return false;
    setCurrentIndex(index);
    if (!_fetchAllowed) return isReady(index);
    final futures = <Future<String>>[];
    for (final a in assetsFor(index)) {
      if (isAssetReady(a.sha256)) {
        continue;
      }
      final running = _inFlight[a.sha256];
      if (running != null) {
        futures.add(running);
      } else {
        final pending = _pending.firstWhere((pending) => pending.asset.sha256 == a.sha256);
        futures.add((pending.waiter ??= Completer<String>()).future);
      }
    }
    if (futures.isEmpty) {
      return true;
    }
    try {
      await Future.wait(futures).timeout(timeout);
      return isReady(index);
    } on TimeoutException {
      return false;
    } catch (_) {
      return false;
    }
  }

  /// 资产本地路径（已就绪时）。
  String? localPath(String sha256) => _assets.cachedPath(sha256);

  void _pump() {
    while (!_retired && _fetchAllowed && _inFlight.length < maxConcurrent && _pending.isNotEmpty) {
      final next = _pending.removeAt(0);
      unawaited(
        _start(next.asset).then(
          (path) {
            next.waiter?.complete(path);
          },
          onError: (Object error, StackTrace stack) {
            next.waiter?.completeError(error, stack);
          },
        ),
      );
    }
  }

  Future<String> _start(AssetRef asset) {
    final existing = _inFlight[asset.sha256];
    if (existing != null) {
      return existing;
    }
    final future = _assets
        .fetch(asset)
        .then(
          (path) {
            return path;
          },
          onError: (Object e, StackTrace st) {
            _log.warning('Prefetch failed for ${asset.key}', e, st);
            Error.throwWithStackTrace(e, st);
          },
        )
        .whenComplete(() {
          _inFlight.remove(asset.sha256);
          _pump();
        });
    _inFlight[asset.sha256] = future;
    return future;
  }
}
