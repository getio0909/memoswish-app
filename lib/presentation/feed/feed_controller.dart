/// 信息流控制器：驱动 [reduceFeed] 状态机并执行副作用。
///
/// 职责边界：
/// - 只做“事件 → 纯函数转移 → 执行副作用”的处理，
/// - 业务算法全部在 `lib/engine`（预加载、混音闪避、埋点、状态机），这里不写算法。
library;

import 'dart:async';
import 'dart:collection';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/clock.dart';
import '../../core/config.dart';
import '../../core/errors.dart';
import '../../core/logging.dart';
import '../../domain/domain.dart';
import '../../engine/audio/audio_coordinator.dart';
import '../../engine/audio/dual_track_mixer.dart';
import '../../engine/feedback/feedback_uploader.dart';
import '../../engine/feedback/implicit_feedback_tracker.dart';
import '../../engine/feedback/pending_favorites.dart';
import '../../engine/lifecycle/feed_lifecycle.dart';
import '../../engine/prefetch/prefetch_ring_buffer.dart';
import '../privacy/local_recovery_access.dart';
import '../privacy/privacy_controller.dart';
import '../providers.dart';

/// 当前信息流的来源。
enum FeedSource {
  /// 到期的卡片和新卡，学完即止。
  study,

  /// 提前练习还没到期的卡片。
  practice,

  /// 浏览社区预览，不产生学习记录。
  discover,
}

/// 还在手机上、可以撤回的最后一次作答。
typedef AnswerUndo = ({String eventId, int index, ImplicitFeedback answer});

/// 信息流页面状态。
class FeedViewState {
  /// 构造。
  const FeedViewState({
    this.entries = const [],
    this.decks = const [],
    this.selectedDeckId,
    this.source = FeedSource.study,
    this.progress,
    this.undo,
    this.provenance,
    this.decksError,
    this.decksLoading = false,
    this.lifecycle = const FeedIdle(),
    this.currentIndex = 0,
    this.baseOffset = 0,
    this.favorites = const {},
    this.loadingMore = false,
    this.prefetchHasMore = true,
    this.error,
    this.audioInterrupted = false,
    this.stats = const PrefetchStats(),
    this.emittedFeedback = 0,
  });

  /// 已加载卡片。
  final List<MixedFeedItem> entries;
  List<FeedItem> get items => [for (final entry in entries.whereType<MixedLearningItem>()) entry.learning];

  /// 可选卡组列表。
  final List<Deck> decks;

  /// 当前过滤的卡组 ID（为空表示全部卡组）。
  final String? selectedDeckId;

  /// 正在浏览社区预览，而不是学习自己的卡片。
  bool get discovering => source == FeedSource.discover;
  final FeedSource source;

  /// 最近一页之后还剩多少可学；旧服务端没有终点，始终为空。
  final StudyProgress? progress;

  /// 刚离开的卡片可以撤回答案；答案开始上传后立即为空。
  final AnswerUndo? undo;

  /// 包括当前卡片在内，今天还剩多少张；没有终点的来源为空。
  int? get studyLeft {
    final progress = this.progress;
    if (source != FeedSource.study) return null;
    // 断网时只知道手机上还有几张。
    if (offlineMode) return endIndex - currentIndex;
    if (progress == null) return null;
    return progress.due + progress.fresh + endIndex - currentIndex;
  }

  /// 是否处于离线缓存恢复模式。
  final RepositoryData<FeedPage>? provenance;
  bool get offlineMode => provenance is Cached<FeedPage>;
  bool get demoMode => provenance is Demo<FeedPage>;
  final Object? decksError;
  final bool decksLoading;

  /// 生命周期状态。
  final FeedState lifecycle;

  /// 当前页码。
  final int currentIndex;

  /// 列表首项的逻辑位置，生命周期下标始终使用稳定逻辑位置。
  final int baseOffset;

  /// 已双击收藏的 slot。
  final Set<int> favorites;

  /// 是否正在加载下一页。
  final bool loadingMore;

  /// 预加载池是否仍有后续卡片可拉取。
  final bool prefetchHasMore;

  bool get hasEndCard => entries.isNotEmpty;
  int get endIndex => baseOffset + entries.length;
  bool get isSettlingFromEnd => switch (lifecycle) {
    FeedSettling(resumeTo: FeedEnd()) => true,
    _ => false,
  };

  /// 原始类型化错误仅在展示时翻译。
  final Object? error;
  final bool audioInterrupted;

  /// 预加载统计。
  final PrefetchStats stats;

  /// 已产出的埋点条数（调试面板 / 测试观察）。
  final int emittedFeedback;

  /// 当前选中卡组的展示名称；未选、或名称还没有取到时为空。
  String? get selectedDeckTitle {
    if (selectedDeckId == null) {
      return null;
    }
    for (final d in decks) {
      if (d.id == selectedDeckId) {
        return d.title;
      }
    }
    return null;
  }

  /// TTS 是否正在发声（用于字幕高亮与 UI 动效）。
  bool get speaking => switch (lifecycle) {
    FeedPlaying(:final speaking) => speaking,
    FeedSettling(resumeTo: FeedPlaying(:final speaking)) => speaking,
    _ => false,
  };

  /// 当前卡是否处于缓冲（预加载未命中）。
  bool get buffering => lifecycle is FeedBuffering;

  /// 复制并修改。
  FeedViewState copyWith({
    List<MixedFeedItem>? entries,
    List<Deck>? decks,
    String? selectedDeckId,
    bool clearSelectedDeck = false,
    FeedSource? source,
    StudyProgress? progress,
    AnswerUndo? undo,
    bool clearUndo = false,
    RepositoryData<FeedPage>? provenance,
    bool clearProvenance = false,
    Object? decksError,
    bool clearDecksError = false,
    bool? decksLoading,
    FeedState? lifecycle,
    int? currentIndex,
    int? baseOffset,
    Set<int>? favorites,
    bool? loadingMore,
    bool? prefetchHasMore,
    Object? error,
    bool? audioInterrupted,
    bool clearError = false,
    PrefetchStats? stats,
    int? emittedFeedback,
  }) => FeedViewState(
    entries: entries ?? this.entries,
    decks: decks ?? this.decks,
    selectedDeckId: clearSelectedDeck ? null : (selectedDeckId ?? this.selectedDeckId),
    source: source ?? this.source,
    progress: clearProvenance ? null : (progress ?? this.progress),
    undo: clearUndo ? null : (undo ?? this.undo),
    provenance: clearProvenance ? null : (provenance ?? this.provenance),
    decksError: clearDecksError ? null : (decksError ?? this.decksError),
    decksLoading: decksLoading ?? this.decksLoading,
    lifecycle: lifecycle ?? this.lifecycle,
    currentIndex: currentIndex ?? this.currentIndex,
    baseOffset: baseOffset ?? this.baseOffset,
    favorites: favorites ?? this.favorites,
    loadingMore: loadingMore ?? this.loadingMore,
    prefetchHasMore: prefetchHasMore ?? this.prefetchHasMore,
    error: clearError ? null : (error ?? this.error),
    audioInterrupted: clearError || error != null ? false : (audioInterrupted ?? this.audioInterrupted),
    stats: stats ?? this.stats,
    emittedFeedback: emittedFeedback ?? this.emittedFeedback,
  );
}

/// 信息流控制器 Provider。
///
/// 使用 autoDispose：离开信息流页面（登出 / 切换服务器）后立即释放播放器与定时器。
final feedControllerProvider = NotifierProvider.autoDispose<FeedController, FeedViewState>(FeedController.new);

/// 信息流控制器。
class FeedController extends Notifier<FeedViewState> {
  static const _log = Logger('feed');

  /// 撤销入口的停留时间；读屏和切换控制需要更久。
  static const undoWindow = Duration(seconds: 6);
  static const accessibleUndoWindow = Duration(seconds: 20);

  /// 离开这么久再回来时重新取卡，其他设备上学过的不再出现。
  static const longAbsence = Duration(minutes: 10);
  // 进程内统一分配，控制器重建和播放重试都不会复用曝光样本身份。
  static int _nextExposureId = 0;
  int? _exposureId;
  int? _pendingFeedbackIndex;

  late FeedRepository _feedRepo;
  late FeedbackUploader _uploader;
  late PrefetchRingBuffer _ring;
  late DualTrackMixer _mixer;
  late ImplicitFeedbackTracker _tracker;
  late AudioCoordinator _audio;
  OfflineStudy? _offline;
  // 回调捕获固定持有者，重试替换池时仍能退役本世代最后使用的池。
  late List<PrefetchRingBuffer> _ringOwner;
  final Queue<FeedEvent> _pendingEvents = Queue<FeedEvent>();
  final Map<int, int> _tokenToIndex = {};
  late PendingFavorites _favoritesProjection;

  /// 独立于视觉历史的待提交收藏，队列恢复后缺少正文时仍保留 ID。
  Map<String, LearnCard?> get pendingFavorites => _favoritesProjection.snapshot(_uploader.pending);

  AudioPreparationStats? get audioPreparationStats => _mixer.preparation?.stats;

  String _preparationIdentity(FeedItem item) => '$_generation/${item.deliveryId}/${item.slot}/${item.card.cacheKey}';

  /// 当前播放事件身份的有界观测值。
  int get playbackIdentityCount => _tokenToIndex.length;

  bool _dispatching = false;
  bool _controlPending = false;
  // 确认隐藏的卡跨页面世代排除；仅服务端确认恢复或到期后解除。
  Map<String, LearnerCardControl> _hiddenCards = {};
  bool _disposed = false;
  Object _audioOwner = Object();
  int _readers = 0;
  String? _sessionId;
  String? _exposureSessionId;
  FeedSnapshot? _startupSnapshot;
  bool _awaitingStartupPage = false;
  bool _fetchingStartupPage = false;
  int _lastSeenStartupIndex = 0;
  String? _finishedStartupCard;
  bool _endChecked = false;
  int? _exposureIndex;
  DateTime? _awaySince;
  bool _stale = false;
  Live<FeedPage>? _refreshedPage;
  bool _undoableSwipe = false;

  /// 本页面已作答的投放，值为当时是否看过答案；往回翻看不再多记一次复习。
  final Map<String, bool> _answered = {};
  AnswerUndo? _undoCandidate;
  ImplicitFeedback? _undone;
  Cancelable? _undoTimer;

  /// 走到末尾时答案没能上传，还不能算学完。
  bool _endUploadFailed = false;
  Live<FeedPage>? _settledStartupRefresh;
  String? _nextCursor;
  String? _firstRequestId;
  int _generation = 0;

  /// 主动停下以后，要等明确重新开始；内容改动引起的重建不算停下。
  bool stopped = false;
  // 卡组列表独立于信息流重试；重建、退役或更新的卡组请求使旧响应失效。
  int _decksGeneration = 0;

  @override
  FeedViewState build() {
    _disposed = stopped = false;
    final owner = _audioOwner = Object();
    _readers = 0;
    final generation = ++_generation;
    _decksGeneration++;
    _sessionId = null;
    _resetStartup();
    _nextCursor = null;
    _firstRequestId = ref.read(feedRequestIdGeneratorProvider)();
    _pendingEvents.clear();
    _hiddenCards = {};
    _exposureId = null;
    _awaySince = null;
    _stale = false;
    _refreshedPage = null;
    _pendingFeedbackIndex = null;
    _tokenToIndex.clear();
    _feedRepo = ref.watch(feedRepositoryProvider);
    _uploader = ref.watch(feedbackUploaderProvider);
    _favoritesProjection = PendingFavorites(capacity: _uploader.maxQueueLength);
    _answered.clear();
    _offline = ref.watch(offlineStudyProvider);
    _clearUndo(updateState: false);
    final undoOffers = _uploader.enqueuedStream.listen(_offerUndo);
    final undoEnds = _uploader.releasedStream.listen((id) {
      if (!_disposed && state.undo?.eventId == id) _clearUndo();
    });
    ref.onDispose(() {
      unawaited(undoOffers.cancel());
      unawaited(undoEnds.cancel());
      _undoTimer?.cancel();
      _offlineTimer?.cancel();
    });
    final assets = ref.watch(assetRepositoryProvider);
    final clock = ref.watch(clockProvider);
    final scheduler = ref.watch(schedulerProvider);
    final settings = ref.read(settingsProvider);

    _ring = PrefetchRingBuffer(assets: assets, canFetch: _workspaceConfirmed);
    _ringOwner = [_ring];
    _tracker = ImplicitFeedbackTracker(clock: clock, newEventId: ref.watch(eventIdGeneratorProvider))
      ..setMuted(settings.muted);
    _mixer = DualTrackMixer(
      playerFactory: ref.watch(audioPlayerFactoryProvider)(),
      clock: clock,
      scheduler: scheduler,
      observe: ref.watch(audioTimingObserverProvider),
      resolveSource: (asset, {durationHint}) async => AudioSourceSpec(
        uri: assets.resolveUrl(asset),
        localPath: assets.cachedPath(asset.sha256) ?? await assets.fetch(asset),
        durationHint: durationHint,
        debugLabel: asset.key,
        assetDigest: asset.sha256,
      ),
    );
    _audio = AudioCoordinator(
      session: ref.watch(audioSessionProvider),
      onBlocked: (blocked) {
        if (_disposed || !identical(_audioOwner, owner)) return;
        dispatch(blocked ? const AppPaused() : const AppResumed());
        _syncAttention();
        if (blocked) {
          _runAudio(_mixer.pause());
        } else {
          _resumeSound();
          _commitStartupRefresh();
        }
      },
      onFailure: (error) {
        _log.warning('Audio session failed', error);
        if (!_disposed && identical(_audioOwner, owner)) state = state.copyWith(audioInterrupted: true);
      },
    );
    _runAudio(_mixer.pause());
    _runAudio(_mixer.setMuted(settings.muted));
    _mixer.setUserBgmVolume(settings.bgmVolume);
    final mixer = _mixer;
    final mixerSub = mixer.events.listen((event) {
      if (!_disposed && identical(_audioOwner, owner)) _onMixerEvent(event);
    });
    final preparation = _mixer.preparation;
    final invalidations = assets is AssetReadinessSource
        ? (assets as AssetReadinessSource).invalidatedAssets.listen((digest) {
            // 请求重试不替换资源；只有账户退役或资源重建才撤销此订阅。
            if (preparation == null || _disposed || !identical(_mixer, mixer)) return;
            preparation.invalidateAsset(digest);
          })
        : null;

    ref.listen<AppSettings>(settingsProvider, (prev, next) {
      // 恢复声音时先等焦点，再放开音量。
      _syncSound(_itemAt(state.currentIndex));
      _runAudio(_mixer.setMuted(next.muted));
      _mixer.setUserBgmVolume(next.bgmVolume);
      _tracker.setMuted(next.muted);
    });
    ref.listen(studyAccessProvider, (_, next) {
      if (next == StudyAccess.confirmed) _hydrateCard(_itemAt(state.currentIndex));
    });

    final resources = ref.read(sessionResourcesProvider);
    final ringOwner = _ringOwner;
    final audio = _audio;
    final tracker = _tracker;
    final uploader = _uploader;
    final favorites = _favoritesProjection;
    final offline = _offline;
    Future<void>? closing;
    Future<void> close() {
      if (closing != null) return closing!;
      final sessionId = _exposureSessionId;
      final ended = tracker.end(direction: SwipeDirection.none, velocity: 0);
      final feedback = sessionId != null && ended != null && _isNewAnswer(sessionId, ended) ? ended : null;
      if (sessionId != null && feedback != null) {
        favorites.admit(feedback);
      }
      favorites.endExposure();
      _disposed = true;
      ringOwner.single.retire();
      _generation++;
      _decksGeneration++;
      final saved = sessionId == null || feedback == null
          ? Future<void>.value()
          : uploader
                .enqueue(sessionId, feedback)
                .then((_) => offline?.mark(feedback.cardId, answered: !feedback.recallFailed))
                .whenComplete(() {
                  favorites.settled(feedback.eventId);
                  favorites.snapshot(uploader.pending);
                });
      return closing = Future.wait<void>([
        saved,
        mixerSub.cancel(),
        if (invalidations != null) invalidations.cancel(),
        audio.dispose(),
        mixer.dispose(),
      ]);
    }

    resources.register(close);
    ref.onDispose(() {
      resources.unregister(close);
      if (_generation == generation) _disposed = true;
      unawaited(
        close().catchError((Object error, StackTrace stack) {
          _log.warning('Failed to retire feed', error, stack);
        }),
      );
    });

    return const FeedViewState();
  }

  // ───────────── 对外 API（由 UI 调用） ─────────────

  /// 混音器 TTS 位置流（卡拉 OK 字幕订阅）。
  Stream<Duration> get ttsPositionStream => _mixer.ttsPositionStream;

  /// 当前 TTS 位置。
  Duration get ttsPosition => _mixer.ttsPosition;

  /// 预加载池（只读用途）。
  PrefetchRingBuffer get prefetch => _ring;
  int get viewportGeneration => _generation;

  /// 混音器（只读用途：调试 / 测试）。
  DualTrackMixer get mixer => _mixer;

  /// 埋点采集器（只读用途：调试 / 测试）。
  ImplicitFeedbackTracker get tracker => _tracker;

  /// 进入信息流页面时调用。
  void start() {
    stopped = false;
    dispatch(const FeedRequested());
    unawaited(loadDecks());
  }

  void beginStartup({required bool allowCache}) {
    final session = ref.read(sessionProvider);
    final snapshot = allowCache && session != null && session.mode != ConnectionMode.demo
        ? ref.read(feedSnapshotStoreProvider).loadCachedFeedPage(limit: AppConfig.feedPageLimit)
        : null;
    if (snapshot != null && snapshot.page.items.isNotEmpty) {
      try {
        _ring.seedStartupPage(snapshot.page);
        _startupSnapshot = snapshot;
      } on FormatException catch (error, stack) {
        _log.warning('Ignored invalid startup snapshot', error, stack);
      }
    }
    _awaitingStartupPage = true;
    state = state.copyWith(entries: _ring.entries, prefetchHasMore: false);
    dispatch(StartupRequested(_ring.length));
  }

  void loadStartupPage() {
    if (!_awaitingStartupPage || _fetchingStartupPage || _settledStartupRefresh != null || !_workspaceConfirmed()) {
      return;
    }
    if (state.lifecycle is FeedError) {
      state = state.copyWith(lifecycle: const FeedLoading(), clearError: true);
    }
    if (ref.read(libraryCoordinatorProvider) != null) {
      unawaited(
        _uploader.flush().then<void>(
          (_) {},
          onError: (Object error, StackTrace stack) {
            _log.warning('Failed to restore pending learning actions', error, stack);
          },
        ),
      );
    }
    // 阅读器暂停时也准备当前卡，音频准入仍由协调器控制。
    if (state.lifecycle case FeedPlaying() || FeedPaused(resumeTo: FeedPlaying()) when _tokenToIndex.isEmpty) {
      _run(StartPlayback(state.currentIndex));
    }
    _fetchingStartupPage = true;
    final generation = _generation;
    unawaited(
      _fetchFirstPage().whenComplete(() {
        if (!_disposed && _generation == generation) _fetchingStartupPage = false;
      }),
    );
    unawaited(loadDecks());
  }

  void _resetStartup() {
    _finishedStartupCard = null;
    _exposureSessionId = null;
    _startupSnapshot = null;
    _awaitingStartupPage = false;
    _fetchingStartupPage = false;
    _lastSeenStartupIndex = 0;
    _settledStartupRefresh = null;
  }

  bool isStartupItem(FeedItem item) => _ring.isStartupItem(item);
  DateTime? get currentSnapshotDate {
    final item = _itemAt(state.currentIndex);
    return item != null && _ring.startupSlotOf(item) != null ? _startupSnapshot?.acquiredAt : null;
  }

  int favoriteSlot(FeedItem item) => _ring.viewSlot(item);

  bool _workspaceConfirmed() => ref.mounted && ref.read(studyAccessProvider) == StudyAccess.confirmed;

  bool _readingAllowed() {
    final access = ref.read(studyAccessProvider);
    if (access == StudyAccess.confirmed) return true;
    if (access != StudyAccess.checking && access != StudyAccess.offline) return false;
    final session = ref.read(cachedReadingSessionProvider);
    if (session != null && localRecoveryCredentialsValid(session, ref.read(clockProvider).nowUtc())) return true;
    ref.invalidate(cachedReadingSessionProvider);
    return false;
  }

  /// 重试首屏加载或刷完后重新洗牌。
  void retry() {
    if (_awaitingStartupPage) {
      loadStartupPage();
      return;
    }
    _generation++;
    if (state.lifecycle is FeedEmpty || state.lifecycle is FeedError) {
      if (state.lifecycle is FeedEmpty) _firstRequestId = ref.read(feedRequestIdGeneratorProvider)();
      _ring.retire();
      _ring = PrefetchRingBuffer(assets: ref.read(assetRepositoryProvider));
      _ringOwner[0] = _ring;
      state = state.copyWith(
        entries: const [],
        clearProvenance: true,
        prefetchHasMore: true,
        loadingMore: false,
        clearError: true,
      );
      dispatch(const RetryRequested());
      return;
    }
    dispatch(const FeedStopped());
    _resetStartup();
    _sessionId = null;
    _nextCursor = null;
    _firstRequestId = ref.read(feedRequestIdGeneratorProvider)();
    _tokenToIndex.clear();
    _ring.retire();
    _ring = PrefetchRingBuffer(assets: ref.read(assetRepositoryProvider));
    _ringOwner[0] = _ring;
    state = state.copyWith(
      entries: const [],
      clearProvenance: true,
      currentIndex: 0,
      baseOffset: 0,
      favorites: const {},
      prefetchHasMore: true,
      loadingMore: false,
      clearError: true,
    );
    dispatch(const FeedRequested());
  }

  /// 隐藏只修改服务端控制；成功后退役当前曝光与预取页，不伪造复习。
  Future<void> hideCard(String cardId, String action, {required int generation}) async {
    if (_controlPending ||
        _disposed ||
        generation != _generation ||
        !_workspaceConfirmed() ||
        state.offlineMode ||
        state.demoMode) {
      throw const NetworkException('Learning controls unavailable');
    }
    final api = ref.read(apiProvider);
    if (api == null) throw const NetworkException('Learning controls unavailable');
    final snapshots = ref.read(feedSnapshotStoreProvider);
    final hiddenCards = _hiddenCards;
    _controlPending = true;
    try {
      final control = await api.cardControl(cardId);
      if (_disposed || generation != _generation || !_workspaceConfirmed()) return;
      final confirmed = await api.setCardControl(
        cardId,
        CardControlCommand(expectedRevision: control.revision, action: action),
      );
      final invalidating = snapshots.invalidateCachedPages();
      // POST 成功对当前账户的所有页面生效，切卡组不能取消已提交的隐藏。
      if (!_disposed && identical(hiddenCards, _hiddenCards)) {
        hiddenCards[cardId] = confirmed;
        if (_tracker.currentCardId == cardId) _tracker.discard();
        // 离开信息流后的确认只更新排除与缓存，显式 start 才能恢复加载和播放。
        if (state.lifecycle is! FeedIdle) {
          _awaitingStartupPage = false;
          retry();
        }
      }
      await invalidating;
    } finally {
      _controlPending = false;
    }
  }

  /// 用户手指开始拖动。
  void onSwipeStarted({int? generation}) {
    if ((generation != null && generation != _generation) || !_readingAllowed()) return;
    dispatch(const SwipeStarted());
  }

  /// 页面吸附完成（[velocity] 单位：视口高度/秒）。
  void onSwipeSettled(int toIndex, double velocity, {int? generation}) {
    if (generation != null && generation != _generation) return;
    final atEnd = state.hasEndCard && toIndex == state.endIndex;
    if ((!_hasEntry(toIndex) && !atEnd) || !_readingAllowed()) return;
    // 学完时要立即上传最后的答案，不提供撤销。
    _undoableSwipe = !atEnd && toIndex == state.currentIndex + 1;
    dispatch(SwipeSettled(toIndex: toIndex, velocity: velocity, atEnd: atEnd));
    _undoableSwipe = false;
    _commitStartupRefresh();
    if (state.lifecycle is FeedEnd) unawaited(_confirmEnd());
  }

  /// 最后几张的答案上传后再问一次，让刚才没记住的卡片有机会回来。
  Future<void> _confirmEnd() async {
    final finite = !state.discovering && state.progress != null && state.provenance is Live<FeedPage>;
    final failed = state.error != null && !_endUploadFailed;
    if (_endChecked || !finite || failed || state.prefetchHasMore || state.loadingMore) return;
    _endChecked = true;
    _endUploadFailed = false;
    final generation = _generation;
    state = state.copyWith(loadingMore: true, clearError: true);
    final error = await _uploadAnswers();
    if (_disposed || generation != _generation) return;
    if (error != null) {
      // 服务器还不知道哪些卡片没记住，不能宣布学完；由用户重试。
      _endChecked = false;
      _endUploadFailed = true;
      state = state.copyWith(loadingMore: false, error: error);
      return;
    }
    _ring.resetHasMore();
    state = state.copyWith(prefetchHasMore: true, loadingMore: false);
    await _loadMore();
  }

  /// 上传全部待交答案，返回失败原因。
  Future<Object?> _uploadAnswers() async {
    try {
      // 正在进行的上传可能不含最后一条答案，最多再传一次。
      for (var attempt = 0; attempt < 2; attempt++) {
        final result = await _uploader.flush(force: true);
        if (result.error != null || _uploader.pendingCount == 0) return result.error;
      }
      return const NetworkException('Answers are still waiting to upload');
    } catch (error, stack) {
      _log.warning('Failed to upload answers', error, stack);
      return error;
    }
  }

  /// 只有可见视口报告实际吸附的卡片后，才开始反馈计时。
  void onStudyPageVisible(int index, MixedFeedItem entry, {required int generation}) {
    if (_disposed ||
        generation != _generation ||
        _audio.blockers.contains(PlaybackBlocker.background) ||
        !_readingAllowed() ||
        index != state.currentIndex ||
        !identical(state.entries.elementAtOrNull(index - state.baseOffset), entry)) {
      return;
    }
    // 续页可原位替换尾页，仍须等视口绘制并确认吸附。
    if (state.lifecycle is FeedEnd) onSwipeSettled(index, 0, generation: generation);
    if (entry is! MixedLearningItem || _pendingFeedbackIndex != index) return;
    _pendingFeedbackIndex = null;
    final item = entry.learning;
    _exposureSessionId = isStartupItem(item) ? _startupSnapshot!.page.sessionId : _sessionId;
    _tracker.beginItem(entry);
    _exposureIndex = index;
    final undone = _undone;
    _undone = null;
    if (undone != null) _tracker.resumeAnswer(undone);
    _syncAttention();
  }

  /// 显式控件拒绝已退役或已替换卡片的旧回调。
  bool canInteract(int index, {required int generation}) =>
      !_disposed &&
      generation == _generation &&
      index == state.currentIndex &&
      !state.isSettlingFromEnd &&
      _hasEntry(index) &&
      _readingAllowed();

  /// 双击：点赞 / 加入重点记忆库。
  void onDoubleTap(int index, {int? generation}) {
    if (generation != null && generation != _generation) return;
    final item = _itemAt(index);
    if (index != state.currentIndex || item == null) {
      return;
    }
    final library = ref.read(libraryCoordinatorProvider);
    if (library != null) {
      final known = ref.read(favoriteStatesProvider)[item.card.id];
      final desired = !(known?.starred ?? false);
      final currentGeneration = _generation;
      unawaited(() async {
        try {
          final favorite = await library.set(item.card.id, desired, canResolve: _workspaceConfirmed);
          if (_disposed || currentGeneration != _generation) return;
          ref.read(favoriteStatesProvider.notifier).put(favorite);
          final result = await _uploader.flush(force: true);
          if (result.error != null && !_disposed && currentGeneration == _generation) {
            state = state.copyWith(error: result.error);
          }
        } catch (e) {
          if (!_disposed && currentGeneration == _generation) state = state.copyWith(error: e);
        }
      }());
      return;
    }
    // 旧服务端的收藏随这张卡片的答案上传；撤销会丢弃当前记录，所以先收起撤销入口。
    _clearUndo();
    _tracker.markDoubleTapped();
    _favoritesProjection.mark(item.card, _uploader.pending);
    state = state.copyWith(favorites: {...state.favorites, favoriteSlot(item)});
  }

  /// 翻转到背面。
  void onFlipped(int index, {required bool toBack, int? generation}) {
    if (generation != null && generation != _generation) return;
    if (index == state.currentIndex && toBack) {
      _tracker.markFlipped();
      // 看了答案就离开也算今天学过，不必再提醒。
      if (ref.read(studyReminderProvider) case final reminder?) unawaited(reminder.studied());
    }
  }

  /// 长按呼出 AI 解析抽屉。
  void onLongPress(int index, {int? generation}) {
    if (generation != null && generation != _generation) return;
    if (index == state.currentIndex) {
      _tracker.markLongPressed();
    }
  }

  /// 学习者在背面标记或撤销「没记住」，随本次浏览的反馈一并上报。
  bool onRecallFailed(int index, bool failed, {int? generation}) {
    if (generation != null && generation != _generation) return false;
    return index == state.currentIndex && _tracker.markRecallFailed(failed);
  }

  /// 撤回刚才的作答，返回要回到的卡片；答案已经开始上传，或撤回期间又滑动了时返回 null。
  Future<int?> undoAnswer({required int generation}) async {
    final undo = state.undo;
    if (undo == null ||
        generation != _generation ||
        state.currentIndex != undo.index + 1 ||
        !_hasEntry(undo.index) ||
        !_readingAllowed()) {
      return null;
    }
    _clearUndo(release: false);
    // 撤回和返回要么都完成，要么都不发生：期间滑走或刷新时保留原来的作答。
    bool canReturn() =>
        !_disposed &&
        generation == _generation &&
        state.currentIndex == undo.index + 1 &&
        state.lifecycle is! FeedSettling;
    final bool retracted;
    try {
      retracted = await _uploader.retract(undo.eventId, stillWanted: canReturn);
    } catch (error, stack) {
      _log.warning('Failed to retract the last answer', error, stack);
      if (!_disposed && generation == _generation) state = state.copyWith(error: error);
      return null;
    }
    if (!retracted || !canReturn()) return null;
    // 误滑到的这张还没有作答，回去时不为它记录一次复习。
    _tracker.discard();
    _undone = undo.answer;
    _offline?.mark(undo.answer.cardId, answered: false);
    _answered.removeWhere((key, _) => key == undo.answer.deliveryId || key.endsWith('/${undo.answer.slot}'));
    state = state.copyWith(emittedFeedback: state.emittedFeedback - 1);
    return undo.index;
  }

  void _offerUndo(ImplicitFeedback event) {
    final candidate = _undoCandidate;
    if (_disposed || candidate == null || candidate.eventId != event.eventId) return;
    _undoCandidate = null;
    if (_uploader.heldEventId != event.eventId) return;
    if (state.currentIndex != candidate.index + 1) return _uploader.release();
    state = state.copyWith(undo: candidate);
    final accessible = PlatformDispatcher.instance.accessibilityFeatures.accessibleNavigation;
    _undoTimer = ref.read(schedulerProvider).schedule(accessible ? accessibleUndoWindow : undoWindow, _clearUndo);
  }

  void _clearUndo({bool release = true, bool updateState = true}) {
    _undoTimer?.cancel();
    _undoTimer = null;
    _undoCandidate = null;
    if (release) _uploader.release();
    if (updateState && !_disposed && state.undo != null) state = state.copyWith(clearUndo: true);
  }

  int? get pronunciationVisit => _exposureId;

  Future<void> pronounce(int index, int generation, Future<void> Function() speak) async {
    if (!canInteract(index, generation: generation) ||
        state.lifecycle is! FeedPlaying ||
        ref.read(settingsProvider).muted) {
      return;
    }
    if (_workspaceConfirmed() && !_audio.blocked) await _mixer.withPronunciation(speak);
  }

  /// 重播当前卡发音。
  Future<void> replay() async {
    _audio.resumeExplicitly();
    await _mixer.replay();
  }

  /// 路由丢失或未知中断结束后，由用户明确恢复。
  void resumeAudio() {
    final retryPlayback = state.audioInterrupted;
    state = state.copyWith(clearError: true);
    _audio.resumeExplicitly();
    if (retryPlayback && _itemAt(state.currentIndex) != null) {
      _run(StartPlayback(state.currentIndex));
    }
  }

  /// 学习页正被别的页面盖住，不出声也不计时。
  bool get covered => _readers > 0;

  /// 阅读器绑定资源所有者，普通刷新保留阻塞，关闭回调只释放一次。
  void Function() openReader() {
    if (_disposed) return () {};
    final audio = _audio;
    _readers++;
    audio.setReader(true);
    _syncAttention();
    var closed = false;
    return () {
      if (closed) return;
      closed = true;
      if (_disposed || !identical(audio, _audio)) return;
      _readers--;
      if (_readers > 0) return;
      audio.setReader(false);
      _syncAttention();
      unawaited(_refreshAfterAbsence());
    };
  }

  /// App 生命周期：进入后台。
  void onAppPaused() {
    _audio.setBackground(true);
    _syncAttention();
    _awaySince ??= ref.read(clockProvider).nowUtc();
    final offline = _offline;
    final online = state.provenance is Live<FeedPage> && _workspaceConfirmed();
    unawaited(
      _uploader.onAppPaused().then((_) async {
        // 答案上传后再取卡，保存的才是离开后要学的卡片。
        if (offline != null && online && !_disposed) await offline.save();
      }),
    );
  }

  Cancelable? _offlineTimer;

  /// 学习页可用几秒后，把接下来的卡片存到手机上。
  void _saveForOffline() {
    final offline = _offline;
    if (offline == null || state.source != FeedSource.study || state.provenance is! Live<FeedPage>) return;
    _offlineTimer?.cancel();
    _offlineTimer = ref.read(schedulerProvider).schedule(const Duration(seconds: 5), () {
      if (!_disposed && _workspaceConfirmed()) unawaited(offline.save());
    });
  }

  /// App 生命周期：回到前台。
  void onAppResumed() {
    _audio.setBackground(false);
    _syncAttention();
    final awaySince = _awaySince;
    _awaySince = null;
    if (awaySince != null && ref.read(clockProvider).nowUtc().difference(awaySince) >= longAbsence) _stale = true;
    final finished = state.lifecycle is FeedEmpty || (state.hasEndCard && state.currentIndex == state.endIndex);
    final due = state.progress?.nextDueAt;
    if (!finished) return unawaited(_refreshAfterAbsence());
    if (state.source != FeedSource.study || due == null || !_workspaceConfirmed()) return;
    // 停在“已学完”时离开，回来后已有卡片到期就直接开始新一轮。
    if (!due.isAfter(ref.read(clockProvider).nowUtc())) retry();
  }

  /// 离开较久后，剩下的卡片可能已经在另一台设备上学过；取到新的一轮才替换，断网时保留原来的卡片。
  Future<void> _refreshAfterAbsence() async {
    if (!_stale || _readers > 0 || state.source != FeedSource.study || state.provenance is! Live<FeedPage>) return;
    if (_awaitingStartupPage || !_workspaceConfirmed()) return;
    _stale = false;
    final generation = _generation;
    final exposureId = _exposureId;
    // 已经看了答案或翻到别的卡片时不打断。
    bool untouched() =>
        !_disposed &&
        generation == _generation &&
        exposureId == _exposureId &&
        !_tracker.answerSeen &&
        _readers == 0 &&
        state.lifecycle is! FeedSettling &&
        !_audio.blockers.contains(PlaybackBlocker.background);
    if (!untouched()) return;
    try {
      if (_uploader.pendingCount > 0) {
        final error = await _uploadAnswers();
        if (error != null) {
          // 回来时还没有网络，下次回到学习页再取。
          if (!_disposed && generation == _generation) _stale = true;
          return;
        }
      }
      if (!untouched()) return;
      final page = await _fetchPage(requestId: ref.read(feedRequestIdGeneratorProvider)());
      if (page is! Live<FeedPage>) {
        // 断网时仓库返回本机旧页或失败，不抛出错误。
        if (!_disposed && generation == _generation) _stale = true;
        return;
      }
      if (!untouched()) return;
      _tracker.discard();
      _refreshedPage = page;
      retry();
    } catch (error, stack) {
      _log.warning('Failed to refresh study after a long absence', error, stack);
      if (!_disposed && generation == _generation) _stale = true;
    }
  }

  /// 离开信息流（登出前调用）。
  void stop() {
    stopped = true;
    _generation++;
    _undone = null;
    _decksGeneration++;
    dispatch(const FeedStopped());
    _resetStartup();
    _ring.retire();
    _ring = PrefetchRingBuffer(assets: ref.read(assetRepositoryProvider));
    _ringOwner[0] = _ring;
    _sessionId = null;
    _nextCursor = null;
    _firstRequestId = ref.read(feedRequestIdGeneratorProvider)();
    state = state.copyWith(entries: const [], currentIndex: 0, baseOffset: 0, favorites: const {}, loadingMore: false);
  }

  /// 切换卡组过滤并重新拉取首屏信息流（[deckId] 为 null 表示全部卡组）。
  void selectDeck(String? deckId) {
    _selectSource(deckId: deckId);
    // 刚建好的卡组还不在列表里，重新读取才有名称。
    if (deckId != null && !state.decksLoading && state.decks.every((deck) => deck.id != deckId)) {
      unawaited(loadDecks());
    }
  }

  /// 逐张浏览社区预览；加入卡组前不产生任何学习记录。
  void browseCommunity() => _selectSource(source: FeedSource.discover);

  /// 学完后提前练习当前范围内未到期的卡片，每张只出现一遍。
  void practise() => _selectSource(deckId: state.selectedDeckId, source: FeedSource.practice);

  void _selectSource({String? deckId, FeedSource source = FeedSource.study}) {
    if (deckId == state.selectedDeckId && source == state.source) {
      return;
    }
    _generation++;
    _undone = null;
    dispatch(const FeedStopped());
    _resetStartup();
    _sessionId = null;
    _nextCursor = null;
    _firstRequestId = ref.read(feedRequestIdGeneratorProvider)();
    _tokenToIndex.clear();
    _ring.retire();
    _ring = PrefetchRingBuffer(assets: ref.read(assetRepositoryProvider));
    _ringOwner[0] = _ring;
    state = state.copyWith(
      selectedDeckId: deckId,
      clearSelectedDeck: deckId == null,
      source: source,
      entries: const [],
      clearProvenance: true,
      loadingMore: false,
      currentIndex: 0,
      baseOffset: 0,
      favorites: const {},
      prefetchHasMore: true,
      clearError: true,
    );
    dispatch(const FeedRequested());
  }

  /// 派发事件（可重入：嵌套派发会排队，保证副作用按顺序执行）。
  void dispatch(FeedEvent event) {
    if (_disposed) {
      return;
    }
    _pendingEvents.add(event);
    if (_dispatching) {
      return;
    }
    _dispatching = true;
    try {
      while (_pendingEvents.isNotEmpty) {
        final e = _pendingEvents.removeFirst();
        final t = reduceFeed(state.lifecycle, e);
        if (t.state != state.lifecycle) {
          _log.debug('${e.runtimeType}: ${state.lifecycle} -> ${t.state}');
          state = state.copyWith(lifecycle: t.state, currentIndex: e is SwipeSettled ? t.state.index : null);
        }
        for (final effect in t.effects) {
          _run(effect);
        }
      }
    } finally {
      _dispatching = false;
    }
  }

  void _hydrateCard(FeedItem? item) {
    if (item == null || _disposed || !_workspaceConfirmed()) return;
    final cardId = item.card.id;
    final library = ref.read(libraryCoordinatorProvider);
    if (library == null) return;
    final generation = _generation;
    final previous = ref.read(favoriteStatesProvider)[cardId];
    unawaited(
      library
          .hydrate(cardId)
          .then((value) {
            if (value != null &&
                !_disposed &&
                generation == _generation &&
                _workspaceConfirmed() &&
                identical(ref.read(favoriteStatesProvider)[cardId], previous)) {
              ref.read(favoriteStatesProvider.notifier).put(value);
            }
          })
          .catchError((Object _) {}),
    );
  }

  // ───────────── 副作用执行 ─────────────

  void _run(FeedEffect effect) {
    switch (effect) {
      case FetchFirstPage():
        unawaited(_fetchFirstPage());
      case EndExposure(:final direction, :final velocity):
        _pendingFeedbackIndex = null;
        _clearUndo();
        _emitFeedback(_tracker.end(direction: direction, velocity: velocity));
        _exposureSessionId = null;
        _favoritesProjection.endExposure();
        _exposureId = null;
      case BeginExposure(:final index):
        final entry = state.entries[index - state.baseOffset];
        if (entry is MixedCommunityPreview) {
          _exposureId = null;
          _tokenToIndex.clear();
          _audio.setIntent(false);
          _runAudio(_mixer.leaveCard());
          break;
        }
        _pendingFeedbackIndex = index;
        final exposureId = _exposureId = ++_nextExposureId;
        ref.read(audioTimingObserverProvider)?.call(exposureId, 'settled', ref.read(clockProvider).monotonicMs());
        _tokenToIndex.clear();
        final arriving = _itemAt(index);
        if (arriving != null) _mixer.retainPreparation(arriving.card, _preparationIdentity(arriving));
        _runAudio(_mixer.leaveCard());
        _syncSound(arriving);
        _audio.beginCard(exposureId);
        if (_audio.blocked) _runAudio(_mixer.pause());
        _favoritesProjection.beginExposure();
        final item = _itemAt(index);
        if (item != null && isStartupItem(item) && index > _lastSeenStartupIndex) _lastSeenStartupIndex = index;
        _hydrateCard(item);
      case MoveWindow(:final index):
        _ring.setCurrentIndex(index);
        _ring.compactForNextPage();
        final slots = _ring.items.map(favoriteSlot).toSet();
        state = state.copyWith(
          entries: _ring.entries,
          baseOffset: _ring.baseOffset,
          favorites: state.favorites.intersection(slots),
        );
        if (_ring.needsNextPage) {
          unawaited(_loadMore());
        }
      case CheckPrefetch(:final index):
        final outcome = _ring.recordArrival(index);
        state = state.copyWith(stats: _ring.stats);
        dispatch(outcome == PrefetchOutcome.hit ? PrefetchHit(index) : PrefetchMiss(index));
      case AwaitAssets(:final index):
        final generation = _generation;
        final exposureId = _exposureId;
        unawaited(
          _ring.ensureReady(index).then((ok) {
            if (!_disposed && generation == _generation && exposureId == _exposureId) {
              dispatch(AssetsReady(index, timedOut: !ok));
            }
          }),
        );
      case StartPlayback(:final index):
        if (!_workspaceConfirmed()) break;
        final item = _itemAt(index);
        final exposureId = _exposureId;
        if (item != null && exposureId != null) {
          _audio.setIntent(true, generation: exposureId);
          // 只是在等焦点时不算中断，刚才的作答仍可撤销。
          if (_audio.obstructed) dispatch(const AppPaused());
          // enterCard 在第一个 await 之前同步递增令牌，因此可立即建立“令牌 → 下标”映射
          final future = _mixer.enterCard(
            item.card,
            sampleId: exposureId,
            preparationIdentity: _preparationIdentity(item),
          );
          _tokenToIndex.clear();
          _tokenToIndex[_mixer.cardToken] = index;
          if (_audio.canResume(exposureId)) _runAudio(_mixer.resume());
          unawaited(
            future
                .then((_) {
                  if (_disposed || exposureId != _exposureId) return;
                  final next = _itemAt(index + 1);
                  if (next != null) unawaited(_mixer.prepareNext(next.card, _preparationIdentity(next)));
                })
                .catchError((Object e, StackTrace st) {
                  _log.warning('enterCard failed for index $index', e, st);
                }),
          );
        }
      case RecordLoop():
        _tracker.markLoopCompleted();
      case PauseAll():
        _syncAttention();
        _runAudio(_mixer.pause());
      case ResumeAll():
        _syncAttention();
        _resumeSound();
      case StopAudio():
        _audio.setIntent(false);
        _tokenToIndex.clear();
        _runAudio(_mixer.stopAll());
      case FlushFeedback():
        unawaited(_uploader.onAppPaused());
    }
  }

  /// 声音被打断时卡片仍在眼前，照常计时；只有离开应用或打开其他页面才停止计时。
  void _syncAttention() {
    final blockers = _audio.blockers;
    if (blockers.contains(PlaybackBlocker.background) || blockers.contains(PlaybackBlocker.reader)) {
      _tracker.pause();
    } else {
      _tracker.resume();
    }
  }

  /// 这张卡片自己会发出声音：朗读，或正在播放、即将播放的背景音乐。
  bool playsSound(FeedItem? item) {
    final settings = ref.read(settingsProvider);
    if (item == null || settings.muted) return false;
    final card = item.card;
    return card.tts != null || (settings.bgmVolume > 0 && (card.bgm != null || _mixer.currentBgmTrackId != null));
  }

  void _syncSound(FeedItem? item) {
    _audio.setNeeded(playsSound(item));
    if (_audio.blocked) _runAudio(_mixer.pause());
  }

  void _resumeSound() {
    final exposureId = _exposureId;
    if (exposureId != null && _workspaceConfirmed() && _audio.canResume(exposureId)) _runAudio(_mixer.resume());
  }

  void _runAudio(Future<void> operation) {
    final generation = _generation;
    final token = _mixer.cardToken;
    unawaited(
      operation.catchError((Object error, StackTrace stack) {
        _log.warning('Audio operation failed', error, stack);
        if (!_disposed && generation == _generation && token == _mixer.cardToken) _audio.fail(error);
      }),
    );
  }

  void _onMixerEvent(MixerEvent event) {
    final index = _tokenToIndex[event.cardToken];
    if (index == null) {
      return;
    }
    switch (event) {
      case TtsSpeechStarted():
        dispatch(SpeechStarted(index));
      case TtsSpeechEnded():
        dispatch(SpeechEnded(index));
      case TtsLoopCompleted():
        dispatch(SpeechLoopCompleted(index));
      case BgmChanged():
        break;
      case PlaybackFailed(:final error):
        _audio.fail(error);
    }
  }

  void _emitFeedback(ImplicitFeedback? fb) {
    final sessionId = _exposureSessionId;
    if (fb == null || sessionId == null) {
      return;
    }
    _endChecked = false;
    if (fb.cardId == _finishedStartupCard &&
        sessionId == _startupSnapshot?.page.sessionId &&
        !fb.recallFailed &&
        !fb.doubleTapped) {
      return;
    }
    if (!_isNewAnswer(sessionId, fb)) return;
    _answered[_answerKey(sessionId, fb)] = fb.flipped;
    final generation = _generation;
    final index = _exposureIndex;
    // 只为看过答案或标记过的卡片提供撤销；旧服务端的收藏随答案上传，不能一起撤回。
    final undoable = _undoableSwipe && index != null && (fb.flipped || fb.recallFailed) && !fb.doubleTapped;
    if (undoable) _undoCandidate = (eventId: fb.eventId, index: index, answer: fb);
    unawaited(
      _enqueueFeedback(sessionId, fb, undoable: undoable).catchError((Object error, StackTrace stack) {
        _log.warning('Failed to persist feedback exposure', error, stack);
        if (!_disposed && generation == _generation) state = state.copyWith(error: error);
      }),
    );
    if (!_disposed) {
      state = state.copyWith(emittedFeedback: state.emittedFeedback + 1);
    }
  }

  static String _answerKey(String sessionId, ImplicitFeedback fb) => fb.deliveryId ?? '$sessionId/${fb.slot}';

  /// 往回翻或离开页面不是作答，看过答案也一样；已作答的卡片只在学习者又做了标记，或这次才看答案时再记。
  bool _isNewAnswer(String sessionId, ImplicitFeedback fb) {
    if (fb.recallFailed || fb.doubleTapped || fb.longPressed) return true;
    if (fb.swipeDirection != SwipeDirection.next) return false;
    final seenAnswer = _answered[_answerKey(sessionId, fb)];
    return seenAnswer == null || (fb.flipped && !seenAnswer);
  }

  Future<void> _enqueueFeedback(String sessionId, ImplicitFeedback fb, {required bool undoable}) async {
    final projection = _favoritesProjection;
    final uploader = _uploader;
    final offline = _offline;
    projection.admit(fb);
    try {
      await uploader.enqueue(sessionId, fb, undoable: undoable);
      // 答案存好之后才从手机上保存的卡片中去掉；没记住的卡片还要再出现。
      offline?.mark(fb.cardId, answered: !fb.recallFailed);
    } finally {
      projection.settled(fb.eventId);
      projection.snapshot(uploader.pending);
    }
  }

  bool _hasEntry(int index) => index >= state.baseOffset && index < state.baseOffset + state.entries.length;

  FeedItem? _itemAt(int index) => _ring.itemAt(index);

  Future<void> _refreshHiddenCards(FeedPage page, {required int generation}) async {
    final api = ref.read(apiProvider);
    if (api == null) return;
    final hidden = Map.of(_hiddenCards);
    // 回执和缓存可以包含旧卡；实时控制读与服务端页面时间共同确认恢复或到期。
    final candidates = page.items.map((item) => item.card.id).toSet().intersection(hidden.keys.toSet());
    for (final cardId in candidates) {
      try {
        final control = await api.cardControl(cardId);
        if (_disposed || generation != _generation) return;
        final deadline = control.buriedUntil;
        if (identical(_hiddenCards[cardId], hidden[cardId]) &&
            control.revision >= hidden[cardId]!.revision &&
            !control.suspended &&
            (deadline == null || !page.generatedAt.isBefore(deadline))) {
          _hiddenCards.remove(cardId);
        }
      } catch (error, stack) {
        _log.warning('Failed to confirm hidden card eligibility', error, stack);
      }
    }
  }

  Future<RepositoryResult<FeedPage>> _fetchPage({String? sessionId, String? cursor, String? requestId}) {
    const limit = AppConfig.feedPageLimit;
    if (state.discovering) {
      return _feedRepo.fetchDiscover(sessionId: sessionId, cursor: cursor, requestId: requestId, limit: limit);
    }
    final fetch = state.source == FeedSource.practice ? _feedRepo.fetchPractice : _feedRepo.fetchPage;
    return fetch(
      sessionId: sessionId,
      cursor: cursor,
      requestId: requestId,
      limit: limit,
      deckId: state.selectedDeckId,
    );
  }

  Future<void> _fetchFirstPage() async {
    final generation = _generation;
    final refreshed = _refreshedPage;
    _refreshedPage = null;
    _endUploadFailed = false;
    try {
      // 先交上一轮的答案，否则刚答过的卡片会在新一轮开头再次出现。
      if (!_awaitingStartupPage && !state.discovering && _uploader.pendingCount > 0) {
        await _uploadAnswers();
        if (_disposed || generation != _generation) return;
      }
      final result = refreshed ?? await _fetchPage(requestId: _firstRequestId);
      final page = result.requireValue();
      if (_disposed || generation != _generation) {
        return;
      }
      if (_awaitingStartupPage && ref.read(studyAccessProvider) != StudyAccess.confirmed) return;
      if (result case Live<FeedPage>(persistenceFailure: final failure?)) {
        _log.warning('Failed to save feed snapshot', failure.error, failure.stackTrace);
      }
      if (result is Live<FeedPage> && _hiddenCards.isNotEmpty) {
        await _refreshHiddenCards(page, generation: generation);
        if (_disposed || generation != _generation) return;
      }
      if (_awaitingStartupPage && _startupSnapshot != null) {
        if (result is Live<FeedPage>) {
          _settledStartupRefresh = result;
          _commitStartupRefresh();
        } else if (result is Cached<FeedPage>) {
          state = state.copyWith(provenance: result, clearError: true);
        }
        return;
      }
      _ring.appendPage(page, excludedCardIds: _hiddenCards.keys.toSet());
      _awaitingStartupPage = false;
      if (result is Live<FeedPage>) _tellReminder(page);
      _sessionId = page.sessionId;
      _nextCursor = page.nextCursor;
      state = state.copyWith(
        entries: _ring.entries,
        currentIndex: 0,
        baseOffset: 0,
        provenance: result as RepositoryData<FeedPage>,
        progress: result is Live<FeedPage> ? page.progress : null,
        prefetchHasMore: result is Live<FeedPage> && _ring.hasMore,
        clearError: true,
      );
      dispatch(PageLoaded(_ring.length));
      _saveForOffline();
    } catch (e, st) {
      _log.warning('Failed to load first feed page', e, st);
      if (_disposed || generation != _generation) {
        return;
      }
      if (_awaitingStartupPage && ref.read(studyAccessProvider) != StudyAccess.confirmed) return;
      if (e is ApiException && e.code == 'session_expired') {
        _firstRequestId = ref.read(feedRequestIdGeneratorProvider)();
      }
      state = state.copyWith(error: e);
      dispatch(PageFailed(e.toString()));
      if (e is ApiException && e.isUnauthorized) {
        final current = ref.read(sessionProvider);
        if (current != null && !current.isOpaque) {
          await ref.read(sessionProvider.notifier).logout(reason: e);
        }
      }
    }
  }

  /// 一张要学的卡片都没有时，安静到再次见到卡片为止。
  static final _nothingToStudy = DateTime.utc(9999);

  /// 全部卡组都学完时，提醒安静到下一次有卡片可学。
  void _tellReminder(FeedPage page) {
    final reminder = ref.read(studyReminderProvider);
    final progress = page.progress;
    if (reminder == null || progress == null) return;
    if (state.source != FeedSource.study || state.discovering) return;
    // 手上还有没学的卡片时不算学完。
    final studied = state.lifecycle is FeedEnd || _ring.length == 0;
    final done = studied && page.items.isEmpty && progress.due + progress.fresh == 0;
    // 学完一个卡组不等于全部学完，但任何一个卡组有卡片就该照常提醒。
    if (done && state.selectedDeckId != null) return;
    unawaited(reminder.quietUntil(done ? progress.nextDueAt ?? _nothingToStudy : null));
  }

  void _commitStartupRefresh() {
    final result = _settledStartupRefresh;
    if (result == null || state.lifecycle is FeedSettling) return;
    _settledStartupRefresh = null;
    if (ref.read(studyAccessProvider) != StudyAccess.confirmed) return;
    final page = result.value;
    final visible = _itemAt(state.currentIndex);
    try {
      _ring.appendStartupRefresh(page, lastSeen: _lastSeenStartupIndex, excludedCardIds: _hiddenCards.keys.toSet());
    } on FormatException catch (error, stack) {
      _log.warning('Failed to append live feed to startup snapshot', error, stack);
      state = state.copyWith(error: error);
      return;
    }
    _awaitingStartupPage = false;
    _tellReminder(page);
    // 首页已包含全部待学卡片却没有这张缓存卡时，这次浏览只是等待加载，不再多记一次复习。
    final progress = page.progress;
    final complete = progress != null && progress.due + progress.fresh == 0;
    if (complete && visible != null && page.items.every((item) => item.card.id != visible.card.id)) {
      _finishedStartupCard = visible.card.id;
    }
    _sessionId = page.sessionId;
    _nextCursor = page.nextCursor;
    _ring.setCurrentIndex(state.currentIndex);
    state = state.copyWith(
      entries: _ring.entries,
      provenance: result,
      progress: page.progress,
      prefetchHasMore: _ring.hasMore,
      clearError: true,
    );
    final current = _itemAt(state.currentIndex);
    if (!identical(visible, current)) _hydrateCard(current);
    unawaited(_loadMore());
    _saveForOffline();
  }

  Future<void> loadDecks() async {
    final generation = ++_decksGeneration;
    state = state.copyWith(decksLoading: true, clearDecksError: true);
    final result = await _feedRepo.fetchDecks();
    if (_disposed || generation != _decksGeneration) return;
    switch (result) {
      case RepositoryData<List<Deck>>(:final value):
        state = state.copyWith(decks: value, decksLoading: false, clearDecksError: true);
      case Failed<List<Deck>>(:final error):
        state = state.copyWith(decksLoading: false, decksError: error);
    }
  }

  /// 分页失败后重试原游标，终止的会话通过显式操作开始新上下文。
  void retryMore() {
    if (_endUploadFailed) {
      unawaited(_confirmEnd());
      return;
    }
    if (!state.prefetchHasMore) {
      retry();
      return;
    }
    unawaited(_loadMore());
  }

  Future<void> _loadMore() async {
    if (!state.prefetchHasMore || state.provenance is! Live<FeedPage> || !_ring.needsNextPage || _sessionId == null) {
      return;
    }
    final generation = _generation;
    _ring.markNextPageRequested();
    state = state.copyWith(loadingMore: true);
    try {
      final result = await _fetchPage(sessionId: _sessionId, cursor: _nextCursor);
      if (_disposed || generation != _generation) {
        return;
      }
      final page = result.requireValue();
      if (page.sessionId != _sessionId || result is! Live<FeedPage> || result.scope != state.provenance?.scope) {
        throw const FormatException('Continuation must preserve session, scope and live provenance');
      }
      if (_hiddenCards.isNotEmpty) {
        await _refreshHiddenCards(page, generation: generation);
        if (_disposed || generation != _generation) return;
      }
      _ring.appendPage(page, excludedCardIds: _hiddenCards.keys.toSet());
      _tellReminder(page);
      _nextCursor = page.nextCursor;
      final wasAtEnd = state.lifecycle is FeedEnd;
      final arrived = wasAtEnd && state.currentIndex < _ring.baseOffset + _ring.length;
      if (!arrived) _ring.setCurrentIndex(state.currentIndex);
      state = state.copyWith(
        entries: _ring.entries,
        loadingMore: false,
        progress: page.progress,
        prefetchHasMore: _ring.hasMore,
        clearError: true,
      );
      // 续页返回前就已走到末尾时，由这里补上最后一次确认。
      if (state.lifecycle is FeedEnd && !arrived) unawaited(_confirmEnd());
    } catch (e, st) {
      _log.warning('Failed to load next feed page', e, st);
      if (_disposed || generation != _generation) return;
      _ring.markNextPageFailed();
      // 过期后关闭续页准入，保留已展示内容的反馈身份，显式重启时统一退役旧上下文。
      state = state.copyWith(
        loadingMore: false,
        prefetchHasMore: e is ApiException && e.code == 'session_expired' ? false : state.prefetchHasMore,
        error: e,
      );
    }
  }
}
