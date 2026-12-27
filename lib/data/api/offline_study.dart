/// 把今天要学的卡片连同音频和图片提前存到手机上。
library;

import 'dart:math' as math;

import 'package:uuid/uuid.dart';

import '../../core/clock.dart';
import '../../core/config.dart';
import '../../core/logging.dart';
import '../../domain/domain.dart';
import '../storage/prefs_stores.dart';
import 'memoswish_api.dart';

/// 单独开一个学习会话取卡，不推进正在进行的会话。已投放但还没学的新卡重复投放不占用当天的新卡名额。
class OfflineStudyPack implements OfflineStudy {
  OfflineStudyPack({
    required MemoswishApi api,
    required ScopedFeedStore store,
    required AssetRepository assets,
    required Clock clock,
    int? Function()? reviewLimit,
  }) : _api = api,
       _store = store,
       _assets = assets,
       _clock = clock,
       _reviewLimit = reviewLimit;

  static const _log = Logger('offline');

  /// 最多保存的卡片数，不超过服务端单页上限和学习页保留的卡片数。
  static final maxCards = math.min(50, AppConfig.retainedFeedItems);

  /// 其中没学过的卡片上限，避免提前占用太多新卡名额。
  static const maxNewCards = 12;

  /// 一次最多下载的音频和图片总量；已经在缓存里的不计。
  static const maxMediaBytes = 10 * 1024 * 1024;

  /// 没有新的作答时，这段时间内不重复取卡。
  static const _freshFor = Duration(minutes: 30);

  final MemoswishApi _api;
  final ScopedFeedStore _store;
  final AssetRepository _assets;
  final Clock _clock;
  final int? Function()? _reviewLimit;
  Future<void>? _saving;
  DateTime? _savedAt;

  /// 自己保存后的写入次数；学习页随后存下的普通一页会把它换掉。
  int? _savedWrite;
  bool _changed = true;

  @override
  void mark(String cardId, {required bool answered}) {
    _changed = true;
    _store.markAnswered(cardId, _clock.nowUtc(), answered: answered);
  }

  @override
  Future<void> save() => _saving ??= _save().whenComplete(() => _saving = null);

  Future<void> _save() async {
    final startedAt = _clock.nowUtc();
    final untouched = !_changed && _savedWrite == _store.studyPageWrites;
    if (_savedAt case final last? when untouched && startedAt.difference(last) < _freshFor) return;
    final generation = _store.generation;
    _changed = false;
    try {
      final page = await _collect();
      if (page == null || _store.isRetired || generation != _store.generation) return;
      await _store.saveCachedFeedPage(page, acquiredAt: startedAt, limit: AppConfig.feedPageLimit);
      _savedAt = startedAt;
      _savedWrite = _store.studyPageWrites;
      await _downloadMedia(page);
    } catch (error, stack) {
      // 联网学习不受影响，下次打开或离开时再试。
      _changed = true;
      _log.warning('Failed to save cards for offline study', error, stack);
    }
  }

  Future<FeedPage?> _collect() async {
    final reviews = _reviewLimit?.call();
    var page = await _api.studyFeed(FeedQuery(requestId: const Uuid().v4(), limit: maxCards, reviewLimit: reviews));
    final first = page;
    final items = [...page.items];
    final entries = [...page.prefetch.entries];
    bool wanted() {
      final left = page.progress;
      final fresh = items.where((item) => item.reason == FeedReason.new_).length;
      return left != null && left.due + left.fresh > 0 && items.length < maxCards && fresh < maxNewCards;
    }

    while (page.items.isNotEmpty && wanted()) {
      page = await _api.studyFeed(
        FeedQuery(sessionId: first.sessionId, cursor: page.nextCursor, limit: maxCards, reviewLimit: reviews),
      );
      items.addAll(page.items);
      entries.addAll(page.prefetch.entries);
    }
    if (items.isEmpty) return null;
    return first.withItems(items.sublist(0, math.min(items.length, maxCards)), entries: entries);
  }

  Future<void> _downloadMedia(FeedPage page) async {
    var budget = maxMediaBytes;
    final wanted = <String, AssetRef>{
      for (final entry in page.prefetch.entries)
        for (final asset in entry.assets) asset.sha256: asset,
      // 预取清单可以省略卡片自带的文件，与学习页的读取一致。
      for (final item in page.items)
        for (final asset in item.card.assets) asset.sha256: asset,
    };
    for (final asset in wanted.values) {
      if (_store.isRetired) return;
      // 放不下的文件只跳过它自己，后面较小的仍然下载。
      if (_assets.cachedPath(asset.sha256) != null || budget < asset.bytes) continue;
      budget -= asset.bytes;
      try {
        await _assets.fetch(asset);
      } on Exception catch (error, stack) {
        _log.warning('Failed to download offline media', error, stack);
      }
    }
  }
}
