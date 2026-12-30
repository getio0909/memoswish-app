/// Riverpod 依赖注入总装（Composition Root）。
///
/// 所有跨层依赖在这里组装；测试通过 `ProviderScope(overrides: [...])` 替换
/// 仓储、播放器工厂、时钟、调度器等，无需网络与真实设备。
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../core/clock.dart';
import '../core/config.dart';
import '../core/errors.dart';
import '../data/api/account_repository.dart';
import '../data/api/api_repositories.dart';
import '../data/api/library_repository.dart';
import '../data/api/memoswish_api.dart';
import '../data/api/offline_study.dart';
import '../data/audio/audio_player_factory.dart';
import '../data/audio/audio_session_adapter.dart';
import '../data/audio/desktop_audio_session.dart';
import '../data/audio/pcm_geometry.dart';
import '../data/auth/account_export.dart';
import '../data/auth/browser_login.dart';
import '../data/cache/asset_disk_cache.dart';
import '../data/platform/android_study_reminder.dart';
import '../data/storage/learning_database.dart';
import '../data/storage/learning_outbox.dart';
import '../data/storage/legacy_feedback_migration.dart';
import '../data/storage/memory_learning_outbox.dart';
import '../data/storage/prefs_stores.dart';
import '../domain/domain.dart';
import '../domain/ports/account.dart';
import '../domain/ports/audio_session.dart';
import '../domain/ports/learning_store.dart';
import '../domain/ports/social_login.dart';
import '../domain/ports/study_reminder.dart';
import '../domain/repositories/library.dart';
import '../engine/audio/playback_preparation.dart';
import '../engine/auth/account_actions.dart';
import '../engine/auth/session_bootstrap.dart';
import '../engine/auth/social_login.dart';
import '../engine/feedback/feedback_uploader.dart';
import '../engine/feedback/implicit_feedback_tracker.dart';
import '../engine/library/library_coordinator.dart';
import 'community/community_providers.dart';
import 'l10n/localization.dart';
import 'privacy/privacy_controller.dart';

/// 仅调试构建允许显示 HUD。
final debugHudAvailableProvider = Provider<bool>((ref) => kDebugMode);

/// SharedPreferences 实例（必须在 `main()` 中 override）。
final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('sharedPreferencesProvider must be overridden in main()'),
);

/// 资产缓存目录（必须在 `main()` 中 override）。
final assetCacheDirectoryProvider = Provider<Directory>(
  (ref) => throw UnimplementedError('assetCacheDirectoryProvider must be overridden in main()'),
);

/// 时钟。
final clockProvider = Provider<Clock>((ref) => SystemClock());

/// 定时调度器。
final schedulerProvider = Provider<Scheduler>((ref) => const TimerScheduler());

// 发页身份独立于曝光事件，避免消耗或改变既有事件编号序列。
final feedRequestIdGeneratorProvider = Provider<String Function()>(
  (ref) =>
      () => const Uuid().v4(),
);

/// 埋点事件 ID 生成器。
final eventIdGeneratorProvider = Provider<EventIdGenerator>(
  (ref) =>
      () => const Uuid().v4(),
);

/// 会话 / 设置存储。
final sessionStoreProvider = Provider<SessionStore>((ref) => PrefsSessionStore(ref.watch(sharedPreferencesProvider)));

/// 系统认证会话能力与登录协调器。
final authBrowserProvider = Provider<AuthBrowser>((ref) => SystemAuthBrowser());
final socialLoginProvider = Provider<SocialLogin>((ref) {
  final flow = SocialLogin(
    browser: ref.watch(authBrowserProvider),
    secrets: SecureLoginSecrets(),
    clock: ref.watch(clockProvider),
  );
  ref.onDispose(flow.cancel);
  return flow;
});

/// API 客户端工厂。
final apiFactoryProvider = Provider<MemoswishApiFactory>(
  (ref) =>
      (baseUrl, {accessToken, mode = ConnectionMode.selfHosted}) => MemoswishApi(
        baseUrl: baseUrl,
        accessToken: accessToken,
        mode: mode,
        demoLanguage: () => interfaceLanguageCode(ref.read(settingsProvider).locale),
      ),
);

final initialSessionErrorProvider = Provider<MemoswishException?>((ref) => null);

/// 当前连接会话（null 表示未连接，显示连接页）。
final sessionProvider = NotifierProvider<SessionController, Session?>(SessionController.new);

/// 认证转换期间不开放连接表单或私有仓储。
class SessionBusy extends Notifier<bool> {
  @override
  bool build() => false;
  void set(bool value) => state = value;
}

final sessionBusyProvider = NotifierProvider<SessionBusy, bool>(SessionBusy.new);

class SessionNotice extends Notifier<MemoswishException?> {
  @override
  MemoswishException? build() => null;
  void set(MemoswishException? value) => state = value;
}

/// 每次就地换新凭据后加一；按凭据截止安排的事据此重排。
class SessionRenewals extends Notifier<int> {
  @override
  int build() => 0;
  void renewed() => state++;
}

final sessionRenewalsProvider = NotifierProvider<SessionRenewals, int>(SessionRenewals.new);
final sessionNoticeProvider = NotifierProvider<SessionNotice, MemoswishException?>(SessionNotice.new);
final sessionRestorationProvider = FutureProvider<void>((ref) async {
  ref.read(sessionProvider);
  await Future<void>.value();
  await ref.read(sessionProvider.notifier).restore();
});

/// 用户设置。
final settingsProvider = NotifierProvider<SettingsController, AppSettings>(SettingsController.new);

final legacyCutoffProvider = Provider<int>((ref) => AppConfig.legacyVerifyUntil);

/// 当前会话的 API 客户端（未连接时为 null）。
final apiProvider = Provider<MemoswishApi?>((ref) {
  final session = ref.watch(sessionProvider);
  if (session == null) {
    return null;
  }
  final api = ref.watch(apiFactoryProvider)(session.baseUrl, accessToken: session.accessToken, mode: session.mode);
  final sessions = ref.read(sessionProvider.notifier);
  final clock = ref.read(clockProvider);
  final cutoff = ref.read(legacyCutoffProvider);
  api.currentToken = () => session.accessToken;
  api.renewAccess = () => sessions.freshAccess(session);
  api.onUnauthorized = () {
    unawaited(sessions.authenticationFailed(session).catchError((Object _) {}));
  };
  api.beforeRequest = () {
    if (session.accessToken != null && !session.isOpaque && !legacySessionAllowed(clock.nowUtc(), cutoff: cutoff)) {
      unawaited(sessions.legacyDeadlineReached(session).catchError((Object _) {}));
      throw const LegacyServerException('Legacy compatibility deadline reached');
    }
  };
  api.beforeWorkspaceRequest = () {
    if (!ref.mounted ||
        !identical(session, ref.read(sessionProvider)) ||
        ref.read(studyAccessProvider) != StudyAccess.confirmed) {
      throw const RequestException('Current privacy policy must be confirmed');
    }
  };
  final resources = ref.read(sessionResourcesProvider);
  Future<void> close() async => api.close();
  resources.register(close);
  ref.onDispose(() {
    resources.unregister(close);
    unawaited(close());
  });
  return api;
});

MemoswishApi _requireApi(Ref ref) {
  final api = ref.watch(apiProvider);
  if (api == null) {
    throw StateError('No active session: connect to a server first');
  }
  return api;
}

/// 认证仓储。
final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => ApiAuthRepository(factory: ref.watch(apiFactoryProvider), currentApi: () => ref.read(apiProvider)),
);

/// 当前会话的账户操作和导出目的地。
final accountRepositoryProvider = Provider<AccountRepository>((ref) => ApiAccountRepository(_requireApi(ref)));
final fileAccountExportProvider = Provider<FileAccountExport>((ref) {
  final scope = ref.watch(accountScopeProvider);
  final prefs = ref.read(sharedPreferencesProvider);
  final destination = FileAccountExport(
    registerOwnership: scope == null ? null : () => PrefsScopeRegistry(prefs).remember(scope),
    fileName: scope == null ? 'learntok-account-export.json' : FileAccountExport.scopedFileName(scopeKey(scope)),
    share: (path) async {
      if (!Platform.isLinux) {
        await SharePlus.instance.share(
          ShareParams(files: [XFile(path)], sharePositionOrigin: const Rect.fromLTWH(0, 0, 1, 1)),
        );
      }
    },
  );
  final resources = ref.read(sessionResourcesProvider);
  resources.register(destination.retire);
  ref.onDispose(() {
    resources.unregister(destination.retire);
    unawaited(destination.retire());
  });
  return destination;
});
final accountExportDestinationProvider = Provider<AccountExportDestination>(
  (ref) => ref.watch(fileAccountExportProvider),
);

/// 删除这些范围在本机的快照、待上传作答、素材和导出副本。
Future<void> _eraseLocalCopies(
  SharedPreferences prefs,
  Directory cacheRoot,
  AccountExportDestination destination,
  Iterable<AccountScope> scopes,
) async {
  final registry = PrefsScopeRegistry(prefs);
  for (final known in scopes) {
    await PrefsSessionStore(prefs).eraseCachedData(known);
    await PrefsFeedbackQueueStore(prefs, scope: known).erase();
    final directory = Directory('${cacheRoot.path}/scoped-v2/${scopeKey(known)}');
    if (await FileSystemEntity.type(directory.path, followLinks: false) == FileSystemEntityType.directory) {
      await directory.delete(recursive: true);
    }
    if (destination is FileAccountExport) {
      await FileAccountExport(
        share: (_) async {},
        fileName: FileAccountExport.scopedFileName(scopeKey(known)),
        documentsDirectory: destination.documentsDirectory,
        cacheDirectory: destination.cacheDirectory,
        temporaryDirectory: destination.temporaryDirectory,
      ).erase();
    }
    await registry.forget(known);
  }
}

final accountActionsProvider = Provider<AccountActions>((ref) {
  final repository = ref.watch(accountRepositoryProvider);
  final destination = ref.watch(accountExportDestinationProvider);
  final sessions = ref.read(sessionProvider.notifier);
  final store = ref.read(sessionStoreProvider);
  final queue = ref.read(feedbackQueueStoreProvider);
  final learning = queue is SqlLearningOutbox ? ref.read(learningDatabaseProvider) : null;
  final api = ref.read(apiProvider)!;
  final assets = ref.read(assetRepositoryProvider);
  final targetSession = ref.read(sessionProvider)!;
  final scope = AccountScope.fromSession(targetSession);
  final snapshots = ref.read(feedSnapshotStoreProvider);
  final prefs = ref.read(sharedPreferencesProvider);
  final cacheRoot = ref.read(assetCacheDirectoryProvider);

  Future<void> cleanupWithIntent(
    Future<void> Function(bool) cleanup, {
    bool accountWide = false,
    bool workspaceWide = false,
  }) async {
    // 服务端已确认撤销，先登记恢复责任；退役失败也不能丢失本机清理意图。
    await learning?.prepareCleanup(
      scope,
      accountWide: accountWide,
      workspaceWide: workspaceWide,
      closeAdmission: false,
      additionalScopes: PrefsScopeRegistry(prefs).knownScopes(scope, workspaceWide: workspaceWide),
    );
    await sessions._eraseScope(scope, cleanup, accountWide: accountWide);
    await learning?.finishExternalCleanup(scope, accountWide: accountWide, workspaceWide: workspaceWide);
  }

  return AccountActions(
    repository: repository,
    destination: destination,
    supportsLifecycle: targetSession.serverInfo.supportsLifecycle,
    command: <T>(operation, {bool accountWide = false}) =>
        sessions.runAccountCommand(targetSession, operation, accountWide: accountWide),
    clearWorkspaceLocal: () => cleanupWithIntent((active) async {
      await snapshots.retire();
      api.close();
      if (queue is LearningOutbox) await queue.retire();
      await learning?.eraseMatching(
        scope,
        workspaceWide: true,
        additionalScopes: PrefsScopeRegistry(prefs).knownScopes(scope, workspaceWide: true),
      );
      await _eraseLocalCopies(
        prefs,
        cacheRoot,
        destination,
        PrefsScopeRegistry(prefs).knownScopes(scope, workspaceWide: true),
      );
      if (destination is FileAccountExport) await destination.erase();
    }, workspaceWide: true),
    clearAccountLocal: () => cleanupWithIntent((active) async {
      await snapshots.retire();
      api.close();
      await learning?.eraseMatching(
        scope,
        accountWide: true,
        additionalScopes: PrefsScopeRegistry(prefs).knownScopes(scope),
      );
      await Future.wait([
        if (queue is LearningOutbox) queue.erase(),
        PrefsFeedbackQueueStore(prefs, scope: scope).erase(),
        if (assets is AssetDiskCache) assets.erase(),
        if (destination is FileAccountExport) destination.erase(),
      ]);
      await _eraseLocalCopies(prefs, cacheRoot, destination, PrefsScopeRegistry(prefs).knownScopes(scope));
    }, accountWide: true),
    clearLocal: () => cleanupWithIntent((active) async {
      // 清理与会话安装共用串行屏障，防止擦除途中重新进入同一范围。
      await snapshots.retire();
      api.close();
      await Future.wait([
        if (store is PrefsSessionStore) store.eraseCachedData(scope),
        if (queue is LearningOutbox) queue.erase(),
        if (assets is AssetDiskCache) assets.erase(),
        // 导出目的地已按捕获范围命名，晚到清理也必须删除该范围的副本。
        if (destination is FileAccountExport) destination.erase(),
      ]);
    }),
  );
});

/// 会话世代的显式关闭屏障；回调在首个 await 前关闭准入。
class SessionResources {
  final Set<Future<void> Function()> _closers = {};
  final Set<Future<void> Function()> _accountClosers = {};
  void registerAccount(Future<void> Function() close) => _accountClosers.add(close);
  void unregisterAccount(Future<void> Function() close) => _accountClosers.remove(close);
  Future<void> retireAccount() => Future.wait(_accountClosers.toList().reversed.map((close) => close()));
  void register(Future<void> Function() close) => _closers.add(close);
  void unregister(Future<void> Function() close) => _closers.remove(close);
  Future<void> retire({bool renewing = false}) =>
      Future.wait([..._closers.toList().reversed.map((close) => close()), if (!renewing) retireAccount()]);
}

final sessionResourcesProvider = Provider<SessionResources>((ref) => SessionResources());
final accountScopeProvider = Provider<AccountScope?>((ref) {
  final session = ref.watch(sessionProvider);
  return session == null || session.isAccountOnly ? null : AccountScope.fromSession(session);
});

final feedSnapshotStoreProvider = Provider<ScopedFeedStore>((ref) {
  ref.watch(sessionProvider);
  final scope = ref.watch(accountScopeProvider);
  if (scope == null) throw StateError('No active account scope');
  final snapshots = ScopedFeedStore(ref.watch(sessionStoreProvider), scope);
  final resources = ref.read(sessionResourcesProvider);
  resources.register(snapshots.retire);
  ref.onDispose(() {
    resources.unregister(snapshots.retire);
    unawaited(snapshots.retire().catchError((Object _) {}));
  });
  return snapshots;
});

/// 与 MaterialApp 相同的规则解析当前界面语言代码，不依赖 BuildContext。
String interfaceLanguageCode(String setting) =>
    resolveAppLocale(setting == 'system' ? WidgetsBinding.instance.platformDispatcher.locale.toLanguageTag() : setting)
        .languageCode;

/// 今天在每日复习上限之外多要的张数；换了学习日就重新开始。
class ExtraReviews extends Notifier<int> {
  DateTime? _day;

  @override
  int build() {
    ref.watch(sessionProvider.select((session) => (session?.baseUrl, session?.user?.userId)));
    return 0;
  }

  /// 学习日从凌晨 4 点开始，与服务端一致。
  DateTime get _today {
    final local = ref.read(clockProvider).nowUtc().toLocal().subtract(const Duration(hours: 4));
    return DateTime(local.year, local.month, local.day);
  }

  int get today => _day == _today ? state : 0;

  void add(int count) {
    final total = today + count;
    _day = _today;
    state = total;
  }
}

final extraReviewsProvider = NotifierProvider<ExtraReviews, int>(ExtraReviews.new);

/// 发给服务端的今日复习名额；没有设置上限或服务端不支持时为空。
final reviewLimitProvider = Provider.autoDispose<int?>((ref) {
  final daily = ref.watch(settingsProvider.select((settings) => settings.reviewsPerDay));
  if (daily == null || ref.watch(sessionProvider)?.serverInfo.supportsReviewPortions != true) return null;
  ref.watch(extraReviewsProvider);
  final wanted = daily + ref.read(extraReviewsProvider.notifier).today;
  // 名额最多 1000 张；还要继续时不再限制，否则「再学」取不到卡片。
  return wanted > 1000 ? null : wanted;
});

/// 信息流仓储。
final feedRepositoryProvider = Provider<FeedRepository>(
  (ref) => ApiFeedRepository(
    _requireApi(ref),
    community: () => ref.read(communityVisibleProvider) ? ref.read(communityRepositoryProvider) : null,
    studyMode: () => ref.read(sessionProvider)?.serverInfo.supportsStudyList == true,
    reviewLimit: () => ref.read(reviewLimitProvider),
    communityLanguage: () => interfaceLanguageCode(ref.read(settingsProvider).locale),
    sessionStore: ref.watch(feedSnapshotStoreProvider),
    clock: ref.watch(clockProvider),
  ),
);

/// 提前保存今天要学的卡片；演示模式和没有学习终点的旧服务端不支持。
final offlineStudyProvider = Provider<OfflineStudy?>((ref) {
  final session = ref.watch(sessionProvider);
  if (session == null || session.mode == ConnectionMode.demo || !session.serverInfo.supportsPractice) return null;
  return OfflineStudyPack(
    api: _requireApi(ref),
    store: ref.watch(feedSnapshotStoreProvider),
    assets: ref.watch(assetRepositoryProvider),
    clock: ref.watch(clockProvider),
    reviewLimit: () => ref.read(reviewLimitProvider),
  );
});

/// 埋点仓储。
final feedbackRepositoryProvider = Provider<FeedbackRepository>((ref) => ApiFeedbackRepository(_requireApi(ref)));

/// 资产仓储只扫描固定范围目录，旧版根目录不参与命中。
final assetRepositoryProvider = Provider<AssetRepository>((ref) {
  final scope = ref.watch(accountScopeProvider);
  if (scope == null) throw StateError('No active account scope');
  final root = ref.watch(assetCacheDirectoryProvider);
  final cache = AssetDiskCache(
    api: _requireApi(ref),
    directory: Directory('${root.path}/scoped-v2/${scopeKey(scope)}'),
    registerOwnership: () => PrefsScopeRegistry(ref.read(sharedPreferencesProvider)).remember(scope),
  );
  final resources = ref.read(sessionResourcesProvider);
  resources.register(cache.retire);
  unawaited(cache.init());
  ref.onDispose(() {
    resources.unregister(cache.retire);
    unawaited(cache.retire());
  });
  return cache;
});

/// 宿主在启动时打开主包学习数据库，测试可注入自己的真实文件或内存工厂。
final learningDatabaseProvider = Provider<LearningDatabase>((ref) {
  final root = ref.watch(assetCacheDirectoryProvider);
  final db = LearningDatabase.lazy(() => LearningDatabase.open('${root.path}/${LearningDatabase.storageFileName}'));
  ref.onDispose(() => unawaited(db.close().catchError((Object _) {})));
  return db;
});

/// 埋点队列绑定完整账户范围；未连接时禁止创建私有存储。
final feedbackQueueStoreProvider = Provider<FeedbackQueueStore>((ref) {
  ref.watch(sessionProvider);
  final scope = ref.watch(accountScopeProvider);
  if (scope == null) throw StateError('No active account scope');
  if (scope.kind == 'demo') return MemoryLearningOutbox();
  final outbox = SqlLearningOutbox(
    ref.watch(learningDatabaseProvider),
    scope,
    migrate: LegacyFeedbackMigration(ref.watch(sharedPreferencesProvider)).migrate,
  );
  // 先排空 uploader；退役句柄随后关闭，避免阻止已经准入的最终曝光提交。
  return outbox;
});

/// 旧服务器不构造新资料库命令，反馈上传保持兼容。
final libraryRepositoryProvider = Provider<LibraryRepository>((ref) => ApiLibraryRepository(_requireApi(ref)));
final libraryCoordinatorProvider = Provider<LibraryCoordinator?>((ref) {
  if (ref.watch(sessionProvider)?.serverInfo.supportsLibrary != true) return null;
  final store = ref.watch(feedbackQueueStoreProvider);
  if (store is! FavoriteStore) return null;
  final coordinator = LibraryCoordinator(
    repository: ref.watch(libraryRepositoryProvider),
    store: store as FavoriteStore,
    newId: ref.watch(eventIdGeneratorProvider),
  );
  final resources = ref.read(sessionResourcesProvider);
  Future<void> retire() async {
    coordinator.retire();
  }

  resources.register(retire);
  ref.onDispose(() {
    coordinator.retire();
    resources.unregister(retire);
  });
  return coordinator;
});

class FavoriteStates extends Notifier<Map<String, FavoriteState>> {
  @override
  Map<String, FavoriteState> build() {
    ref.watch(accountScopeProvider);
    return {};
  }

  void put(FavoriteState value) {
    final next = Map<String, FavoriteState>.of(state)..remove(value.cardId);
    next[value.cardId] = value;
    while (next.length > 500) {
      next.remove(next.keys.first);
    }
    state = next;
  }
}

final favoriteStatesProvider = NotifierProvider<FavoriteStates, Map<String, FavoriteState>>(FavoriteStates.new);

/// 进程内的退役屏障跨账户与 provider 重建保留预算所有权。
final playbackPreparationGenerationsProvider = Provider<PlaybackPreparationGenerations>((ref) {
  final generations = PlaybackPreparationGenerations();
  ref.onDispose(() => unawaited(generations.dispose().catchError((Object _) {})));
  return generations;
});

/// 平台后端与载荷检查保持可注入，便于验证生产组合。
final audioBackendFactoryProvider = Provider<AudioPlayerFactory>(
  (ref) => platformAudioPlayerFactory(clock: ref.watch(clockProvider), scheduler: ref.watch(schedulerProvider)),
);
final audioPayloadInspectorProvider = Provider<AudioPayloadInspector>(
  (ref) =>
      (source) => inspectAudioPayload(source, desktop: Platform.isLinux || Platform.isWindows),
);

/// 每个混音器取得自己的终态准备池，后继原生准备等待旧池排空。
final audioPlayerFactoryProvider = Provider.autoDispose<AudioPlayerFactory Function()>((ref) {
  ref.watch(sessionProvider);
  final generations = ref.watch(playbackPreparationGenerationsProvider);
  final backend = ref.watch(audioBackendFactoryProvider);
  final inspect = ref.watch(audioPayloadInspectorProvider);
  return () => generations.open(playerFactory: backend, inspect: inspect).createPlayer;
});

/// 全应用共享原生会话，实际策略随当前 feed 生命周期退役。
final audioSessionProvider = Provider.autoDispose<AudioSessionPort>((ref) {
  ref.watch(sessionProvider);
  return Platform.isLinux
      ? LinuxAudioSession()
      : Platform.isWindows
      ? WindowsAudioSession()
      : PlatformAudioSession();
});

/// 测量程序可注入流式观察器，普通启动不保留测量数据。
final audioTimingObserverProvider = Provider<void Function(int, String, int)?>((ref) => null);

/// 每日提醒目前只在 Android 上提供。
final studyReminderProvider = Provider<StudyReminder?>(
  (ref) => !kIsWeb && defaultTargetPlatform == TargetPlatform.android && Platform.isAndroid
      ? AndroidStudyReminder(ref.watch(clockProvider))
      : null,
);

/// 埋点上报器（随会话重建，销毁时停止定时器，未上报事件已持久化）。
final feedbackUploaderProvider = Provider<FeedbackUploader>((ref) {
  final session = ref.watch(sessionProvider);
  final uploader = FeedbackUploader(
    repository: ref.watch(feedbackRepositoryProvider),
    flushFavorites: ref.watch(libraryCoordinatorProvider)?.flush,
    store: ref.watch(feedbackQueueStoreProvider),
    clock: ref.watch(clockProvider),
    scheduler: ref.watch(schedulerProvider),
    clientId: ref.watch(sessionStoreProvider).clientId(),
    canUpload: () =>
        ref.mounted &&
        identical(session, ref.read(sessionProvider)) &&
        ref.read(studyAccessProvider) == StudyAccess.confirmed,
  );
  final resources = ref.read(sessionResourcesProvider);
  resources.register(uploader.dispose);
  final reminder = ref.watch(studyReminderProvider);
  final studied = reminder == null ? null : uploader.enqueuedStream.listen((_) => unawaited(reminder.studied()));
  ref.onDispose(() => unawaited(studied?.cancel()));
  // 关闭屏障会重新观察恢复错误，后台启动避免未处理异步异常。
  unawaited(uploader.start().catchError((Object _) {}));
  ref.onDispose(() {
    resources.unregister(uploader.dispose);
    unawaited(uploader.dispose().catchError((Object _) {}));
  });
  return uploader;
});

// 凭据所有权独立于展示状态；执行中的命令持有完整信封至清理结束。
class _SessionOwner {
  _SessionOwner(this.session);
  Session session;
  bool queued = false;
  bool revoked = false;
  int? revocationRequestId;
}

/// 会话控制器。
class SessionController extends Notifier<Session?> {
  AccountScope? get currentScope => state == null || state!.isAccountOnly ? null : AccountScope.fromSession(state!);

  Session? _restoreSession;
  _SessionOwner? _owner;
  final Set<_SessionOwner> _pendingRevocations = {};
  int _nextRevocationRequestId = 0;
  Future<void> _pendingWrites = Future.value();

  /// 仅用于清理的所有权快照，不向界面或日志输出凭据。
  List<Session> get pendingRevocations => List.unmodifiable(_pendingRevocations.map((owner) => owner.session));

  Future<void> _persistPending() {
    final snapshot = _pendingRevocations.map((owner) {
      final session = owner.session;
      final uncertain =
          _uncertainRotations.contains(session.accountCredentials) ||
          _uncertainRotations.contains(session.workspaceCredentials);
      return uncertain ? session.withCredentials(pending: true) : session;
    }).toList();
    final result = _pendingWrites.then((_) => _store.savePendingRevocations(snapshot));
    _pendingWrites = result.catchError((Object _) {});
    return result;
  }

  bool _sameFamily(Session a, Session b) =>
      a.isOpaque &&
      b.isOpaque &&
      AccountScope.canonicalServer(a.baseUrl) == AccountScope.canonicalServer(b.baseUrl) &&
      a.accountCredentials!.response.sessionId == b.accountCredentials!.response.sessionId &&
      a.accountCredentials!.response.account.userId == b.accountCredentials!.response.account.userId;

  void _retain(_SessionOwner? owner) {
    if (owner != null && owner.session.isOpaque && !owner.revoked) _pendingRevocations.add(owner);
  }

  Session? _refreshSource;

  /// 仅供本机外观在凭据屏障内保持账户归属，不开放私有仓储。
  AccountScope? get renewalScope {
    final session = _refreshSource;
    return session == null || session.isAccountOnly ? null : AccountScope.fromSession(session);
  }

  late MemoswishApiFactory _apiFactory;
  late Clock _clock;
  late SessionStore _store;
  final Set<SessionCredential> _uncertainRotations = {};

  void _notice(MemoswishException? reason) {
    if (reason == null && _pendingRevocations.any((owner) => !owner.queued)) {
      reason = const SessionRevocationException('Remote revocation unconfirmed');
    }
    restorationError = reason;
    if (ref.mounted) ref.read(sessionNoticeProvider.notifier).set(reason);
  }

  void _validate(Session session) {
    if (session.serverInfo.protocolMajor != AppConfig.supportedProtocolMajor) {
      throw const IncompatibleServerException('Unsupported protocol major');
    }
    if (session.isOpaque) {
      Session.fromJson(session.toJson());
    }
    if (session.isAccountOnly) {
      AccountScope.canonicalServer(session.baseUrl);
    } else {
      AccountScope.fromSession(session);
    }
  }

  Future<void> restore() => _enqueue(() async {
    final saved = _restoreSession;
    _restoreSession = null;
    if (saved != null) await _refresh(expected: saved, restoring: true);
  });

  Future<void> _commandTail = Future.value();

  // 每次入队返回独立结果；错误只在队尾恢复，后续命令继续执行。
  Future<T> _enqueue<T>(Future<T> Function() command) {
    final result = _commandTail.then((_) => command());
    _commandTail = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  void _discard(SessionStore store) {
    unawaited(
      _enqueue(store.clearSession).catchError((Object _) {
        if (ref.mounted) _notice(const SessionStorageException('Secure session cleanup failed'));
      }),
    );
  }

  /// 恢复或认证失效的原因，由连接页展示。
  MemoswishException? restorationError;

  @override
  Session? build() {
    _apiFactory = ref.read(apiFactoryProvider);
    _clock = ref.read(clockProvider);
    final store = ref.watch(sessionStoreProvider);
    _store = store;
    for (final pending in store.loadPendingRevocations()) {
      _pendingRevocations.add(_SessionOwner(pending));
      if (pending.rotationPending) {
        _uncertainRotations.add(pending.accountCredentials!);
        if (pending.workspaceCredentials != null) _uncertainRotations.add(pending.workspaceCredentials!);
      }
    }
    final session = store.loadSession();
    restorationError = ref.read(initialSessionErrorProvider);
    if (_pendingRevocations.isNotEmpty && restorationError is! CredentialTransportException) {
      restorationError = const SessionRevocationException('Remote revocation unconfirmed');
    }
    if (session != null && _pendingRevocations.any((pending) => _sameFamily(pending.session, session))) {
      // 清理日志优先于可能过时的展示副本，重启不能重新激活待撤销族。
      _discard(store);
      return null;
    }
    if (session != null && session.serverInfo.protocolMajor != AppConfig.supportedProtocolMajor) {
      restorationError = IncompatibleServerException(
        'saved server protocol ${session.serverInfo.protocolVersion} is not compatible with client major '
        '${AppConfig.supportedProtocolMajor}',
      );
      _discard(store);
      return null;
    }
    if (session != null && session.isOpaque) {
      try {
        _validate(session);
      } on Object {
        restorationError = const ReauthenticationException('Invalid saved credential envelope');
        _discard(store);
        return null;
      }
      if (session.rotationPending) {
        _retain(_SessionOwner(session));
        _uncertainRotations.add(session.accountCredentials!);
        if (session.workspaceCredentials != null) _uncertainRotations.add(session.workspaceCredentials!);
        unawaited(_persistPending().catchError((Object _) {}));
        restorationError = const ReauthenticationException('Interrupted credential rotation');
        _discard(store);
        return null;
      }
      _owner = _SessionOwner(session);
      if (session.isExpired(_clock.nowUtc()) || session.accountCredentials!.expired(_clock.nowUtc())) {
        _restoreSession = session;
        return null;
      }
      return session;
    }
    if (session != null &&
        session.serverInfo.requiresLogin &&
        session.serverInfo.opaqueSessions &&
        session.accessToken != null) {
      restorationError = const ReauthenticationException('Legacy session requires interactive authentication');
      _discard(store);
      return null;
    }
    if (session != null && session.isExpired(_clock.nowUtc())) {
      _discard(store);
      return null;
    }
    if (session != null) {
      try {
        AccountScope.fromSession(session);
      } on FormatException {
        _discard(store);
        return null;
      }
      _owner = _SessionOwner(session);
    }
    return session;
  }

  /// 保存并切换到新会话。
  Future<void> connect(Session session, {bool Function()? stillValid}) {
    final owner = _SessionOwner(session)..queued = true;
    _retain(owner);
    // 交接同步接管，持久化立即排队；UI 取消和命令排队都不能释放责任。
    final recorded = _persistPending();
    final observed = recorded.then<Object?>((_) => null, onError: (Object error) => error);
    return _enqueue(() => _connect(owner, stillValid: stillValid, recorded: observed));
  }

  Future<void> _connect(_SessionOwner owner, {bool Function()? stillValid, Future<Object?>? recorded}) async {
    final session = owner.session;
    owner.queued = false;
    final store = _store;
    var installed = false;
    var retired = false;
    try {
      if (owner.revoked) return;
      final recordError = await recorded;
      if (recordError != null) throw recordError;
      _validate(session);
      _restoreSession = null;
      if (!ref.mounted || !(stillValid?.call() ?? true)) return;
      ref.read(socialLoginProvider).cancel();
      _retain(_owner);
      _owner = owner;
      await _persistPending();
      final draining = ref.read(sessionResourcesProvider).retire();
      retired = true;
      state = null;
      await draining;
      if (!ref.mounted || !(stillValid?.call() ?? true)) return;
      await store.saveSession(session);
      if (!ref.mounted || !(stillValid?.call() ?? true)) return;
      _pendingRevocations.removeWhere((pending) => !pending.queued && _sameFamily(pending.session, session));
      await _persistPending();
      _notice(null);
      state = session;
      installed = true;
    } catch (_) {
      _notice(const SessionStorageException('Session installation failed'));
      rethrow;
    } finally {
      if (!installed) {
        try {
          if (retired) await store.clearSession();
        } finally {
          try {
            if (session.isOpaque && !owner.revoked) await _revokeOwned(owner, false);
            if (!session.isOpaque && identical(_owner, owner)) _owner = null;
          } catch (_) {
            if (!owner.revoked) _retain(owner);
            _notice(const SessionRevocationException('Remote revocation unconfirmed'));
            await _persistPending();
            rethrow;
          }
        }
      }
    }
  }

  /// 清单和撤销与刷新、切换共用 FIFO，旧页面不能把命令交给新账户。
  Future<AccessPage> accessPage(Session captured, AccessKind kind, {String? after}) => _enqueue(() async {
    await _renew(captured);
    _requireAccessOwner(captured);
    return _withApi(
      captured,
      captured.accountCredentials!.response.accessToken,
      (api) => api.accessPage(kind, after: after),
    );
  });

  void _requireAccessOwner(Session captured) {
    if (!identical(state, captured) || !captured.isOpaque || captured.accountCredentials!.expired(_clock.nowUtc())) {
      throw const ReauthenticationException('Original account session required');
    }
  }

  Future<void> revokeAccess(Session captured, AccessKind kind, AccessSummary target) => _enqueue(() async {
    await _renew(captured);
    _requireAccessOwner(captured);
    if (kind == AccessKind.sessions && target.id == captured.accountCredentials!.response.sessionId) {
      // 现有注销持久保存待撤销责任；丢响应也退役本地资源，不重放密码或全域操作。
      await _logout(selectedOnly: true);
      return;
    }
    await _withApi(
      captured,
      captured.accountCredentials!.response.accessToken,
      (api) => api.revokeAccess(kind, target),
    );
  });

  Future<PasswordStatus> passwordStatus(Session captured) => _enqueue(() async {
    await _renew(captured);
    if (!identical(state, captured) || !captured.isOpaque) {
      throw const ReauthenticationException('Original account session required');
    }
    return _withApi(captured, captured.accountCredentials!.response.accessToken, (api) => api.passwordStatus());
  });

  /// 改密与切换、刷新共用 FIFO；成功只清除发送时已捕获的账户凭据。
  Future<void> changePassword(Session captured, PasswordChangeRequest request) =>
      _passwordMutation(captured, (api) => api.changePassword(request));

  Future<void> resetPassword(Session captured, PasswordResetRequest request) {
    if (request.email.trim().toLowerCase() != captured.accountCredentials?.response.account.email.toLowerCase()) {
      throw const ReauthenticationException('Original account required');
    }
    return _passwordMutation(captured, (api) => api.resetPassword(request));
  }

  Future<void> _passwordMutation(Session captured, Future<void> Function(MemoswishApi) operation) => _enqueue(() async {
    if (!identical(state, captured) || !captured.isOpaque) {
      throw const ReauthenticationException('Original account session required');
    }
    await _renew(captured);
    final current = state;
    if (current == null || !_sameFamily(current, captured)) {
      throw const ReauthenticationException('Account session expired');
    }
    bool covered(_SessionOwner owner) =>
        owner.session.isOpaque &&
        AccountScope.canonicalServer(owner.session.baseUrl) == AccountScope.canonicalServer(current.baseUrl) &&
        owner.session.accountCredentials!.response.account.userId ==
            current.accountCredentials!.response.account.userId;
    final snapshot = <_SessionOwner>{..._pendingRevocations, ?_owner}.where(covered).toSet();
    await _withApi(current, current.accountCredentials!.response.accessToken, operation);
    final draining = ref.read(sessionResourcesProvider).retire();
    state = null;
    _restoreSession = null;
    for (final owner in snapshot) {
      owner.revoked = true;
      _pendingRevocations.remove(owner);
      if (identical(_owner, owner)) _owner = null;
    }
    _notice(const ReauthenticationException('Password changed; sign in again'));
    try {
      try {
        await draining;
      } finally {
        try {
          await _persistPending();
        } finally {
          await _store.clearSession();
        }
      }
    } catch (_) {
      _notice(const SessionStorageException('Password changed; secure session cleanup failed'));
      rethrow;
    }
  });

  /// 账户命令捕获凭据世代，网络请求、导出和清理共用同一队列。
  Future<T> runAccountCommand<T>(Session captured, Future<T> Function() operation, {bool accountWide = false}) =>
      _enqueue(() async {
        // 销户证明仅覆盖请求开始前已交接的同账户凭据。
        bool covered(_SessionOwner owner) =>
            owner.session.isOpaque &&
            captured.isOpaque &&
            AccountScope.canonicalServer(owner.session.baseUrl) == AccountScope.canonicalServer(captured.baseUrl) &&
            owner.session.accountCredentials!.response.account.userId ==
                captured.accountCredentials!.response.account.userId;
        final snapshot = accountWide
            ? <_SessionOwner>{..._pendingRevocations, ?_owner}.where(covered).toSet()
            : <_SessionOwner>{};
        await _renew(captured);
        _runningAccountCommand = true;
        final T result;
        try {
          result = await operation();
        } finally {
          _runningAccountCommand = false;
        }
        for (final owner in snapshot) {
          owner.revoked = true;
          _pendingRevocations.remove(owner);
          if (identical(_owner, owner)) _owner = null;
        }
        if (snapshot.isNotEmpty) {
          try {
            await _persistPending();
          } catch (_) {
            _notice(const SessionStorageException('Revocation journal cleanup failed'));
            // 远端已确认销户，本地日志失败不能改写为请求失败。
            if (result is AccountErasureResult) {
              return AccountErasureResult(result.status, localCleanupFailed: true) as T;
            }
            rethrow;
          }
        }
        _notice(null);
        return result;
      });

  /// 擦除期间禁止任何新会话安装，旧账户响应仅处理其捕获范围。
  Future<void> eraseScope(AccountScope scope, Future<void> Function(bool active) cleanup, {bool accountWide = false}) =>
      _enqueue(() => _eraseScope(scope, cleanup, accountWide: accountWide));

  Future<void> _eraseScope(
    AccountScope scope,
    Future<void> Function(bool active) cleanup, {
    bool accountWide = false,
  }) async {
    final current = currentScope;
    final visible = state;
    final sameRootAccount =
        visible != null &&
        visible.isOpaque &&
        AccountScope.canonicalServer(visible.baseUrl) == scope.server &&
        visible.accountCredentials!.response.account.userId == scope.userId;
    final active =
        current == scope || (accountWide && ((current != null && current.sameAccount(scope)) || sameRootAccount));
    try {
      if (active) {
        // 工作区撤销没有撤销账户根；先持久接管，再清除展示信封。
        _retain(_owner);
        ref.read(socialLoginProvider).cancel();
        final draining = ref.read(sessionResourcesProvider).retire();
        state = null;
        var recorded = false;
        try {
          await Future.wait([_persistPending().then((_) => recorded = true), draining]);
        } finally {
          if (!recorded && !accountWide) {
            // 完整本地日志可安全重写一次；仍失败时保留原持久信封。
            try {
              await _persistPending();
              recorded = true;
            } catch (_) {
              // 原错误继续由账户命令报告，内存与旧安全记录继续拥有账户根。
            }
          }
          if (recorded || accountWide) await _store.clearSession();
        }
      }
      await cleanup(active);
    } finally {
      if (active) {
        _owner = null;
        _restoreSession = null;
        _notice(null);
      }
    }
  }

  Future<void> legacyDeadlineReached(Session captured) => _enqueue(() async {
    if (!ref.mounted || !identical(state, captured)) return;
    await _logout(reason: const LegacyServerException('Legacy compatibility deadline reached'));
  });

  /// 401 只作用于产生它的凭据世代；调用方不得重放业务写入。
  Future<void> authenticationFailed(Session captured) {
    if (!ref.mounted) return Future.value();
    if (!identical(state, captured) && !identical(_refreshSource, captured)) return Future.value();
    if (captured.isOpaque) {
      final rejected = captured.accessToken;
      // 同一令牌的多个 401 只换新一次。
      return _enqueue(() async {
        if (rejected == captured.accessToken) await _renew(captured, force: true);
      });
    }
    return _enqueue(() async {
      if (!ref.mounted || !identical(state, captured)) return;
      await _logout(reason: const ReauthenticationException('Session expired'));
    });
  }

  /// 全部续签触发入队；旧请求只可作用于其捕获的会话世代。
  Future<void> refreshSession({Session? expected, bool restoring = false, bool renewRoot = false}) =>
      _enqueue(() => _refresh(expected: expected, restoring: restoring, renewRoot: renewRoot));

  Future<void>? _renewal;
  bool _runningAccountCommand = false;

  /// 访问令牌快到期时先换新再发请求。账户命令自己占着队列，开始前已经换过，不在这里等待。
  Future<void>? freshAccess(Session captured) {
    if (!captured.isOpaque || _runningAccountCommand || !identical(state, captured)) return null;
    if (!captured.activeCredentials!.nearExpiry(_clock.nowUtc())) return null;
    return _renewal ??= _enqueue(() => _renew(captured)).whenComplete(() => _renewal = null);
  }

  /// 用户在高级设置里主动续签；页面留在原处。
  Future<void> renewNow() {
    final captured = state;
    if (captured == null || !captured.isOpaque) return refreshSession();
    return _enqueue(() => _renew(captured, force: true));
  }

  /// 就地换新快到期的凭据：会话对象、打开的页面和正在写的内容都不动。
  ///
  /// 先确认服务器可达，离线时凭据原样保留。旋转本身的规则不变：先落盘未决标记，结果不明时不重发，按失效处理。
  Future<void> _renew(Session current, {bool force = false}) async {
    final owner = _owner;
    if (!ref.mounted || !identical(state, current) || !identical(owner?.session, current)) return;
    final now = _clock.nowUtc();
    final due = [
      if (current.workspaceCredentials case final workspace? when force || workspace.nearExpiry(now)) workspace,
      if (current.accountCredentials case final root?
          when root.nearExpiry(now) || (force && current.workspaceCredentials == null))
        root,
    ];
    if (due.isEmpty) return;
    await _withApi(current, null, (api) => api.serverInfo());
    if (!ref.mounted || !identical(state, current)) return;
    final store = ref.read(sessionStoreProvider);
    var renewed = false;
    try {
      await store.saveSession(current.withCredentials(pending: true));
      for (final credential in due) {
        current.renew(await _rotate(current, credential));
      }
      await store.saveSession(current);
      renewed = true;
      if (ref.mounted) ref.read(sessionRenewalsProvider.notifier).renewed();
    } catch (error) {
      if (error is ApiException && error.isUnauthorized && ref.mounted && identical(state, current)) {
        // 工作区资格或登录已失效：交给完整续签，恢复账户根或要求重新登录。
        renewed = true;
        return await _refresh(expected: current);
      }
      if (ref.mounted) _notice(const ReauthenticationException('Credential renewal failed; sign in again'));
      rethrow;
    } finally {
      if (!renewed) await _abandon(owner!, retired: false);
    }
  }

  /// 单次旋转；结果不明的凭据留在 [_uncertainRotations]，不再使用。
  Future<SessionCredential> _rotate(Session current, SessionCredential credential) async {
    final api = _apiFactory(current.baseUrl);
    try {
      _uncertainRotations.add(credential);
      final response = await api.rotateSession(credential.response.refreshToken);
      final next = SessionCredential.issue(response, _clock.nowUtc());
      if (!credential.sameHolder(next)) throw const ProtocolException('Rotated profile mismatch');
      _uncertainRotations.remove(credential);
      return next;
    } finally {
      api.close();
    }
  }

  /// 凭据作废后的收尾：保留撤销责任，关闭私有资源，清除本机凭据。
  Future<void> _abandon(_SessionOwner owner, {required bool retired}) async {
    final resources = ref.read(sessionResourcesProvider);
    _retain(owner);
    try {
      await _persistPending();
    } finally {
      // 撤销记录写不下去时也要关闭：旋转结果不明的凭据不能再被用来请求。
      if (retired) {
        await resources.retireAccount();
      } else {
        final draining = resources.retire();
        state = null;
        await draining;
      }
    }
    try {
      await _store.clearSession();
    } catch (_) {
      if (ref.mounted) _notice(const SessionStorageException('Secure session cleanup failed'));
      rethrow;
    }
  }

  Future<void> _refresh({Session? expected, bool restoring = false, bool renewRoot = false}) async {
    final current = expected ?? state;
    if (current == null || (!restoring && !identical(state, current))) return;
    if (!current.isOpaque &&
        current.accessToken != null &&
        !legacySessionAllowed(_clock.nowUtc(), cutoff: ref.read(legacyCutoffProvider))) {
      return _logout(reason: const LegacyServerException('Legacy compatibility deadline reached'));
    }
    final owner = _owner;
    if (owner == null || !identical(owner.session, current)) return;
    _refreshSource = current;
    ref.read(sessionBusyProvider.notifier).set(true);
    ref.read(socialLoginProvider).cancel();
    final store = ref.read(sessionStoreProvider);
    final resources = ref.read(sessionResourcesProvider);
    var installed = false;
    var retired = false;
    Session? successor;
    try {
      final legacy = current.isOpaque ? null : await ref.read(authRepositoryProvider).refreshToken();
      final draining = resources.retire(renewing: true);
      retired = true;
      state = null;
      await draining;
      if (!current.isOpaque) {
        final refreshed = legacy!;
        successor = Session(
          mode: current.mode,
          baseUrl: current.baseUrl,
          serverInfo: current.serverInfo,
          accessToken: refreshed.accessToken,
          expiresAt: _clock.nowUtc().add(Duration(seconds: refreshed.expiresIn)),
          user: refreshed.user,
        );
      } else {
        // 未决标记在消费前落盘；任何不确定结果都禁止重发父 refresh。
        await store.saveSession(current.withCredentials(pending: true));
        var root = current.accountCredentials!;
        var workspace = current.workspaceCredentials;
        Future<SessionCredential> rotate(SessionCredential credential) async {
          final next = await _rotate(current, credential);
          owner.session = current.withCredentials(
            root: credential.response.workspace == null ? next : root,
            workspace: credential.response.workspace == null ? workspace : next,
            accountOnly: workspace == null,
          );
          return next;
        }

        if (workspace != null) {
          try {
            workspace = await rotate(workspace);
          } on ApiException catch (error) {
            if (!error.isUnauthorized) rethrow;
            // 成员失效仅恢复独立账户根；族失效会在根旋转时终止。
            workspace = null;
            root = await rotate(root);
          }
        }
        if (renewRoot || workspace == null || root.expired(_clock.nowUtc())) {
          // 上面的恢复已经取得有效根时，不再次消费它。
          if (identical(root, current.accountCredentials)) root = await rotate(root);
        }
        successor = current.withCredentials(root: root, workspace: workspace, accountOnly: workspace == null);
      }
      final currentScope = current.isAccountOnly ? null : AccountScope.fromSession(current);
      final successorScope = successor.isAccountOnly ? null : AccountScope.fromSession(successor);
      if (currentScope != successorScope) await resources.retireAccount();
      owner.session = successor;
      if (!ref.mounted) {
        if (successor.isOpaque) {
          _retain(owner);
          await _persistPending();
          await _revokeOwned(owner, false);
        }
        return;
      }
      await store.saveSession(successor);
      if (!ref.mounted) {
        if (successor.isOpaque) {
          _retain(owner);
          await _persistPending();
          await _revokeOwned(owner, false);
        }
        return;
      }
      _notice(null);
      state = successor;
      installed = true;
    } catch (_) {
      if (ref.mounted) {
        _notice(const ReauthenticationException('Credential renewal failed; sign in again'));
      }
      rethrow;
    } finally {
      try {
        if (!installed) await _abandon(owner, retired: retired);
      } finally {
        _refreshSource = null;
        if (ref.mounted) ref.read(sessionBusyProvider.notifier).set(false);
      }
    }
  }

  Future<T> _withApi<T>(Session session, String? token, Future<T> Function(MemoswishApi) action) async {
    final api = _apiFactory(session.baseUrl, accessToken: token, mode: session.mode);
    try {
      return await action(api);
    } finally {
      api.close();
    }
  }

  SessionCredential _revocationCredential(Session session, bool everywhere) {
    final root = session.accountCredentials!;
    return everywhere || (!root.expired(_clock.nowUtc()) && !_uncertainRotations.contains(root))
        ? root
        : session.activeCredentials!;
  }

  Future<void> _revoke(Session session, {bool everywhere = false}) => _withApi(
    session,
    _revocationCredential(session, everywhere).response.accessToken,
    (api) => api.revokeSession(everywhere: everywhere),
  );

  Future<List<MembershipSummary>> memberships() => _enqueue(_memberships);

  Future<List<MembershipSummary>> _memberships() async {
    var current = state;
    if (current == null || !current.isOpaque) throw StateError('Account session required');
    await _renew(current);
    current = state;
    if (current == null) throw const ReauthenticationException('Account session expired');
    final captured = current;
    try {
      return await _withApi(current, current.accountCredentials!.response.accessToken, (api) => api.memberships());
    } on ApiException catch (error) {
      if (!error.isUnauthorized || !identical(state, captured)) rethrow;
      await _refresh(expected: captured, renewRoot: true);
      final fresh = state;
      if (fresh == null) throw const ReauthenticationException('Account session expired');
      return _withApi(fresh, fresh.accountCredentials!.response.accessToken, (api) => api.memberships());
    }
  }

  /// 删除已经没有工作区的账号；服务端确认后，本机不再保留它的登录和以前工作区的副本。
  /// 返回本机副本是否都已删除。
  Future<bool> closeEmptyAccount() => _enqueue(() async {
    var current = state;
    if (current == null || !current.isOpaque) throw StateError('Account session required');
    await _renew(current);
    current = state;
    if (current == null) throw const ReauthenticationException('Account session expired');
    final captured = current;
    final snapshot = <_SessionOwner>{
      ..._pendingRevocations,
      ?_owner,
    }.where((owner) => owner.session.isOpaque && _sameAccount(owner.session, captured)).toSet();
    await _withApi(captured, captured.accountCredentials!.response.accessToken, (api) => api.closeEmptyAccount());
    final draining = ref.read(sessionResourcesProvider).retire();
    state = null;
    _restoreSession = null;
    for (final owner in snapshot) {
      owner.revoked = true;
      _pendingRevocations.remove(owner);
      if (identical(_owner, owner)) _owner = null;
    }
    _notice(null);
    try {
      await draining;
      await _persistPending();
    } finally {
      await _store.clearSession();
    }
    try {
      await _eraseFormerWorkspaces(captured);
      return true;
    } catch (_) {
      return false;
    }
  });

  /// 成员关系可能在别的设备上移除，本机仍登记着这个账号以前的工作区。
  Future<void> _eraseFormerWorkspaces(Session session) async {
    final prefs = ref.read(sharedPreferencesProvider);
    final account = AccountScope(
      server: session.baseUrl,
      tenantId: 'account',
      userId: session.accountCredentials!.response.account.userId,
    );
    final scopes = PrefsScopeRegistry(prefs).knownScopes(account)..remove(account);
    if (scopes.isEmpty) return;
    final learning = ref.read(learningDatabaseProvider);
    await learning.eraseMatching(scopes.first, accountWide: true, additionalScopes: scopes);
    await _eraseLocalCopies(
      prefs,
      ref.read(assetCacheDirectoryProvider),
      ref.read(accountExportDestinationProvider),
      scopes,
    );
    await learning.finishExternalCleanup(scopes.first, accountWide: true);
  }

  static bool _sameAccount(Session a, Session b) =>
      AccountScope.canonicalServer(a.baseUrl) == AccountScope.canonicalServer(b.baseUrl) &&
      a.accountCredentials!.response.account.userId == b.accountCredentials!.response.account.userId;

  /// 工作区选择与族旋转串行；返回值再次校验，保存后才激活私有范围。
  Future<void> selectWorkspace(String tenantId) => _enqueue(() => _selectWorkspace(tenantId));

  Future<void> _selectWorkspace(String tenantId) async {
    final original = state;
    if (original != null && original.isOpaque) await _renew(original);
    final current = state;
    if (current == null || !current.isOpaque) return Future.error(StateError('Account session required'));
    final owner = _owner!;
    final store = _store;
    try {
      final response = await _withApi(
        current,
        current.accountCredentials!.response.accessToken,
        (api) => api.selectWorkspace(tenantId),
      );
      final credential = SessionCredential.issue(response, _clock.nowUtc());
      if (response.account.userId != current.accountCredentials!.response.account.userId ||
          response.sessionId != current.accountCredentials!.response.sessionId ||
          response.workspace?.tenantId != tenantId) {
        throw const ProtocolException('Selected workspace mismatch');
      }
      final next = current.withCredentials(workspace: credential);
      owner.session = next;
      final draining = ref.read(sessionResourcesProvider).retire();
      state = null;
      var installed = false;
      try {
        await draining;
        if (!ref.mounted) return;
        await store.saveSession(next);
        if (!ref.mounted) return;
        state = next;
        installed = true;
      } finally {
        if (!installed) {
          _retain(owner);
          await _persistPending();
          await store.clearSession();
          if (!ref.mounted) await _revokeOwned(owner, false);
        }
      }
    } catch (_) {
      if (ref.mounted && state == null) {
        _notice(const SessionStorageException('Workspace installation failed'));
      }
      rethrow;
    }
  }

  /// 返回账户根以重新发现工作区，不丢弃已有离线资料。
  Future<void> chooseWorkspace() => _enqueue(() async {
    final current = state;
    if (current == null || !current.isOpaque) return;
    await _renew(current);
    final fresh = state;
    if (fresh != null && fresh.isOpaque) {
      final owner = _SessionOwner(fresh.withCredentials(accountOnly: true));
      _retain(owner);
      await _connect(owner, recorded: _persistPending().then<Object?>((_) => null));
    }
  });

  /// 每个注销命令独立执行；全端撤销缺少授权时明确失败。
  Future<void> logout({MemoswishException? reason, bool everywhere = false}) =>
      _enqueue(() => _logout(reason: reason, everywhere: everywhere));

  Future<void> _revokeOwned(_SessionOwner owner, bool everywhere) async {
    var target = owner.session;
    _validate(target);
    final credential = _revocationCredential(target, everywhere);
    if (_uncertainRotations.contains(credential) || target.rotationPending) {
      throw const SessionRevocationException('Rotation outcome is unknown');
    }
    if (credential.expired(_clock.nowUtc())) {
      _uncertainRotations.add(credential);
      await _persistPending();
      final response = await _withApi(target, null, (api) => api.rotateSession(credential.response.refreshToken));
      if (response.sessionId != credential.response.sessionId ||
          response.account.userId != credential.response.account.userId ||
          response.workspace?.tenantId != credential.response.workspace?.tenantId) {
        throw const ProtocolException('Logout profile mismatch');
      }
      final next = SessionCredential.issue(response, _clock.nowUtc());
      _uncertainRotations.remove(credential);
      target = credential.response.workspace == null
          ? target.withCredentials(root: next)
          : target.withCredentials(workspace: next);
      owner.session = target;
      await _persistPending();
    }
    bool covered(_SessionOwner candidate) =>
        (_sameFamily(candidate.session, target) ||
        (everywhere &&
            AccountScope.canonicalServer(candidate.session.baseUrl) == AccountScope.canonicalServer(target.baseUrl) &&
            candidate.session.accountCredentials!.response.account.userId ==
                target.accountCredentials!.response.account.userId));
    // 请求发送前固定覆盖集合；响应等待期间的新交接不属于这次撤销证明。
    final requestId = ++_nextRevocationRequestId;
    final snapshot = <_SessionOwner>{owner, ..._pendingRevocations, ?_owner}.where(covered).toSet();
    for (final captured in snapshot) {
      captured.revocationRequestId = requestId;
    }
    await _revoke(target, everywhere: everywhere);
    for (final captured in snapshot) {
      if (captured.revocationRequestId != requestId) continue;
      captured.revoked = true;
      _pendingRevocations.remove(captured);
      if (identical(_owner, captured)) _owner = null;
    }
    await _persistPending();
  }

  Future<void> _logout({MemoswishException? reason, bool everywhere = false, bool selectedOnly = false}) async {
    final owner = _owner;
    final store = _store;
    _notice(reason);
    _retain(owner);
    ref.read(socialLoginProvider).cancel();
    _restoreSession = null;
    final draining = ref.read(sessionResourcesProvider).retire();
    state = null;
    try {
      await Future.wait([_persistPending(), draining]);
      final targets = <_SessionOwner>{
        if (owner != null && owner.session.isOpaque) owner,
        if (!selectedOnly) ..._pendingRevocations.where((pending) => !pending.queued),
      };
      Object? failure;
      if (everywhere && targets.isEmpty) {
        failure = const SessionRevocationException('Account authority unavailable for all-device revocation');
      }
      // 一个族失败不阻止其余已交接族清理；命令结果仍报告任何未确认项。
      for (final target in targets) {
        if (!_pendingRevocations.contains(target)) continue;
        try {
          await _revokeOwned(target, everywhere);
        } catch (error) {
          failure ??= error;
        }
      }
      if (failure != null) throw failure;
      if (owner != null && !owner.session.isOpaque) _owner = null;
      _notice(reason);
    } catch (_) {
      _notice(const SessionRevocationException('Remote revocation unconfirmed'));
      rethrow;
    } finally {
      try {
        await store.clearSession();
      } catch (_) {
        _notice(const SessionStorageException('Secure session cleanup failed'));
        rethrow;
      }
    }
  }
}

/// 设置控制器。
class SettingsController extends Notifier<AppSettings> {
  @override
  AppSettings build() => ref.watch(sessionStoreProvider).loadSettings();

  /// 设置静音。
  Future<void> setMuted(bool muted) => _update(state.copyWith(muted: muted));

  Future<void> setListenMode(bool enabled) => _update(state.copyWith(listenMode: enabled));

  Future<void> setSpeechRate(double rate) => _update(state.copyWith(speechRate: rate.clamp(0.5, 2.0)));

  /// 设置 BGM 音量。
  Future<void> setBgmVolume(double volume) => _update(state.copyWith(bgmVolume: volume.clamp(0.0, 1.0)));

  /// 切换实时调试 HUD。
  Future<void> setShowDebugHud(bool show) => _update(state.copyWith(showDebugHud: show));

  /// 保存界面语言偏好。
  Future<void> setLocale(String locale) => _update(state.copyWith(locale: locale));

  /// 每天的复习上限；空表示不分天。选过之后不再主动提议。
  Future<void> setReviewsPerDay(int? count) => _update(
    state.copyWith(
      reviewsPerDay: count,
      clearReviewsPerDay: count == null,
      reviewPaceAskedAt: ref.read(clockProvider).nowUtc(),
    ),
  );

  Future<void> finishStudyGuide() => _update(state.copyWith(studyGuideSeen: true));

  Future<void> skipReviewPace() => _update(state.copyWith(reviewPaceAskedAt: ref.read(clockProvider).nowUtc()));

  /// 指定卡组里的词是哪种语言；空表示按卡片上的标记。
  Future<void> setPracticeLanguage(String deckId, String? language) => _update(
    state.copyWith(
      practiceLanguages: {
        for (final entry in state.practiceLanguages.entries)
          if (entry.key != deckId) entry.key: entry.value,
        deckId: ?language,
      },
    ),
  );

  Future<void> skipNewPace() => _update(state.copyWith(newPaceAsked: true));

  Future<void> _update(AppSettings next) async {
    state = next;
    await ref.read(sessionStoreProvider).saveSettings(next);
  }
}
