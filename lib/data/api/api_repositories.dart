/// 基于 REST API 的仓储实现。
library;

import '../../core/clock.dart';
import '../../core/config.dart';
import '../../core/errors.dart';
import '../../domain/domain.dart';
import '../storage/prefs_stores.dart';
import 'memoswish_api.dart';

/// 根据 base URL 与令牌创建 API 客户端的工厂。
typedef MemoswishApiFactory = MemoswishApi Function(String baseUrl, {String? accessToken, ConnectionMode mode});

/// 服务端发现与认证仓储。
class ApiAuthRepository implements AuthRepository {
  /// 构造；[current] 为当前会话的客户端（未连接时为 null）。
  /// [currentApi] 按调用读取客户端，避免建立会话的反向依赖。
  ApiAuthRepository({required MemoswishApiFactory factory, MemoswishApi? current, MemoswishApi? Function()? currentApi})
    : _factory = factory,
      _current = current,
      _currentApi = currentApi;

  final MemoswishApiFactory _factory;
  final MemoswishApi? _current;
  final MemoswishApi? Function()? _currentApi;

  @override
  Future<ServerInfo> fetchServerInfo(String baseUrl) async {
    final info = await _oneShot(baseUrl, (api) => api.serverInfo());
    if (info.protocolMajor != AppConfig.supportedProtocolMajor) {
      throw IncompatibleServerException(
        'server protocol ${info.protocolVersion} is not compatible with client major '
        '${AppConfig.supportedProtocolMajor}',
      );
    }
    return info;
  }

  @override
  Future<AuthResponse> login(String baseUrl, LoginRequest request) => _oneShot(baseUrl, (api) => api.login(request));

  @override
  Future<AuthResponse> register(String baseUrl, RegisterRequest request) =>
      _oneShot(baseUrl, (api) => api.register(request));

  /// 发现与登录使用一次性客户端；请求结束即关闭，不遗留连接或未取消的传输。
  Future<T> _oneShot<T>(String baseUrl, Future<T> Function(MemoswishApi api) call) async {
    final api = _factory(baseUrl);
    try {
      return await call(api);
    } finally {
      api.close();
    }
  }

  @override
  Future<AuthResponse> refreshToken() {
    final api = _currentApi?.call() ?? _current;
    if (api == null) {
      throw StateError('refreshToken() called without an active session');
    }
    return api.refreshToken();
  }

  @override
  Future<UserProfile> me() {
    final api = _currentApi?.call() ?? _current;
    if (api == null) {
      throw StateError('me() called without an active session');
    }
    return api.me();
  }
}

/// 信息流仓储统一决定来源与精确查询缓存资格。
class ApiFeedRepository implements FeedRepository {
  ApiFeedRepository(
    this._api, {
    this.community,
    this.communityLanguage,
    required ScopedFeedStore sessionStore,
    required Clock clock,
  }) : _sessionStore = sessionStore,
       _clock = clock {
    if (_api.isOfflineDemo != (_sessionStore.scope == const AccountScope.demo())) {
      throw ArgumentError('API mode and account scope must agree');
    }
  }

  final MemoswishApi _api;
  final ScopedFeedStore _sessionStore;
  final Clock _clock;
  final CommunityRepository? Function()? community;
  final String Function()? communityLanguage;
  int _firstPageGeneration = 0;

  Future<RepositoryResult<T>> _request<T>(Future<T> Function() request) async {
    try {
      if (_sessionStore.isRetired) throw const RequestException('Account scope retired');
      final value = await request();
      if (_sessionStore.isRetired) throw const RequestException('Account scope retired');
      final acquiredAt = _clock.nowUtc();
      return _api.isOfflineDemo
          ? Demo(value, acquiredAt: acquiredAt)
          : Live(value, scope: _sessionStore.scope, acquiredAt: acquiredAt);
    } catch (error, stack) {
      return Failed(error, stack);
    }
  }

  @override
  Future<RepositoryResult<FeedPage>> fetchPage({
    String? sessionId,
    String? cursor,
    String? requestId,
    int? limit,
    String? deckId,
  }) async {
    final requestLimit = limit ?? AppConfig.feedPageLimit;
    final firstPage = sessionId == null && cursor == null;
    final snapshotGeneration = _sessionStore.generation;
    final generation = firstPage ? ++_firstPageGeneration : _firstPageGeneration;
    final mixed = deckId == null ? community?.call() : null;
    final result = await _request(
      () => mixed != null
          ? mixed.mixedFeed(
              FeedQuery(
                sessionId: sessionId,
                cursor: cursor,
                requestId: requestId,
                limit: requestLimit,
                preferredCommunityLanguage: communityLanguage?.call(),
              ),
            )
          : _api.feed(sessionId: sessionId, cursor: cursor, requestId: requestId, limit: requestLimit, deckId: deckId),
    );
    // 隐藏前开始的请求不能重新展示或写回旧的服务端回执页。
    if (snapshotGeneration != _sessionStore.generation) {
      return Failed(const RequestException('Feed snapshot invalidated'), StackTrace.current);
    }
    switch (result) {
      case Live<FeedPage>() when firstPage && generation == _firstPageGeneration:
        try {
          await _sessionStore.saveCachedFeedPage(
            result.value is CommunityFeedPage ? FeedPage.fromJson(result.value.toJson()) : result.value,
            acquiredAt: result.acquiredAt,
            deckId: deckId,
            limit: requestLimit,
          );
          if (snapshotGeneration != _sessionStore.generation) {
            return Failed(const RequestException('Feed snapshot invalidated'), StackTrace.current);
          }
        } catch (error, stack) {
          if (snapshotGeneration != _sessionStore.generation) {
            return Failed(const RequestException('Feed snapshot invalidated'), StackTrace.current);
          }
          return Live(
            result.value,
            scope: result.scope,
            acquiredAt: result.acquiredAt,
            persistenceFailure: Failed<void>(error, stack),
          );
        }
        return result;
      case Failed<FeedPage>(error: NetworkException()) when firstPage && generation == _firstPageGeneration:
        final cached = _sessionStore.loadCachedFeedPage(deckId: deckId, limit: requestLimit);
        if (cached != null) {
          return Cached(cached.page, scope: _sessionStore.scope, acquiredAt: cached.acquiredAt, cause: result);
        }
        return result;
      default:
        return result;
    }
  }

  @override
  Future<RepositoryResult<List<Deck>>> fetchDecks() => _request(_api.decks);

  @override
  Future<RepositoryResult<LearningStats>> fetchStats({String? deckId}) => _request(() => _api.stats(deckId: deckId));

  @override
  Future<RepositoryResult<List<LearnCard>>> fetchStarredCards({String? deckId}) =>
      _request(() => _api.starredCards(deckId: deckId));

  @override
  Future<RepositoryResult<CardExplanation>> explainCard(
    LearnCard card, {
    String? question,
    String? locale,
    String? requestId,
    ExplainTask? task,
  }) => _request(
    () => _api.explainCard(
      card.id,
      question: question,
      locale: locale ?? card.language,
      requestId: requestId,
      task: task,
    ),
  );

  @override
  Future<RepositoryResult<DeckPack>> exportDeck(String deckId) => _request(() => _api.exportDeck(deckId));
}

/// 埋点仓储。
class ApiFeedbackRepository implements FeedbackRepository {
  /// 构造。
  ApiFeedbackRepository(this._api);

  final MemoswishApi _api;

  @override
  Future<FeedbackAck> submit(FeedbackBatch batch) => _api.submitFeedback(batch);
}
