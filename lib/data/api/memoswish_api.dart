/// `memoswishd` REST API 客户端（基于 dio）。
///
/// 封装服务端注册的 HTTP 端点。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';

import '../../core/config.dart';
import '../../core/errors.dart';
import '../../core/json.dart';
import '../../domain/domain.dart';
import '../../domain/ports/social_login.dart';
import '../demo/demo_feed.dart';
import 'credential_transport.dart';

part 'community_repository.dart';

const serverPronunciationCapability = 'server-pronunciation-v1';
const _speechConfigPrefix = 'server-pronunciation-config-v1:';

/// 规范化用户输入的服务器地址：去空白，按主机推断缺省协议，去掉末尾 `/`。
String normalizeBaseUrl(String input) {
  return AccountScope.canonicalServer(input);
}

/// REST API 客户端。
class MemoswishApi implements OidcGateway, OpaqueOidcGateway {
  /// 构造客户端；[dio] 可注入（测试用）。
  MemoswishApi({
    required String baseUrl,
    String? accessToken,
    Dio? dio,
    Dio? assetDio,
    this.mode = ConnectionMode.selfHosted,
    this.demoLanguage,
  }) : baseUrl = mode == ConnectionMode.demo ? '' : normalizeBaseUrl(baseUrl),
       _accessToken = mode == ConnectionMode.demo ? null : accessToken,
       _dio = dio ?? createDio(),
       _assetDio = assetDio ?? createDio() {
    for (final client in {_dio, _assetDio}) {
      client.interceptors.add(const CredentialTransport());
    }
  }

  /// 创建默认配置的 dio 实例。
  static Dio createDio() => Dio(
    BaseOptions(
      connectTimeout: AppConfig.httpConnectTimeout,
      receiveTimeout: AppConfig.httpReceiveTimeout,
      responseType: ResponseType.json,
      headers: {'Accept': 'application/json'},
    ),
  );

  /// 服务端 base URL。
  @override
  final String baseUrl;
  final String? _accessToken;
  final Dio _dio;
  final Dio _assetDio;

  Future<LibraryPage> library(LibraryQuery query) async =>
      LibraryPage.fromJson(asJsonMap(await _get('/v1/library', query: query.toJson())));
  Future<ReviewHistoryPage> reviewHistory(LibraryQuery query) async =>
      ReviewHistoryPage.fromJson(asJsonMap(await _get('/v1/history', query: query.toJson())));
  Future<FavoriteState> setFavorite(String cardId, FavoriteCommand command) async => FavoriteState.fromJson(
    asJsonMap(await _post('/v1/library/${Uri.encodeComponent(cardId)}/favorite', command.toJson())),
  );

  /// 底层 API dio；独立资产通道由 close 一并关闭。
  Dio get dio => _dio;

  final _closed = Completer<void>();

  /// 会话退役同时关闭 API 与独立资产连接，不能遗留旧 bearer 的下载通道。
  void close() {
    if (!_closed.isCompleted) _closed.complete();
    _dio.close(force: true);
    _assetDio.close(force: true);
  }

  /// 是否处于离线演示模式。
  bool get isOfflineDemo => mode == ConnectionMode.demo;

  /// 演示内容跟随界面的语言。
  final String Function()? demoLanguage;
  String get _demoLanguage => demoLanguage?.call() ?? 'en';

  final ConnectionMode mode;

  /// 仅通知凭据所有者，不能在 HTTP 完成路径等待退役，避免排空死锁。
  void Function()? onUnauthorized;

  /// 会话的访问令牌可能在使用中换新，每次请求都取当前值。
  String? Function()? currentToken;

  /// 令牌快到期时返回换新的过程，请求等它完成再发出；不需要等待时返回 null。
  Future<void>? Function()? renewAccess;

  /// 等待换新；会话在此期间退役时立即放弃，避免与退役互相等待。
  Future<void> _renewed(Future<void> renewal) async {
    await Future.any([renewal, _closed.future]);
    if (_closed.isCompleted) throw const RequestException('Session closed');
  }

  /// 请求边界可拒绝已退役或超过兼容截止的凭据，不等待自身排空。
  void Function()? beforeRequest;

  /// 会话所有者在工作区请求边界校验当前政策，账户权利保留独立入口。
  void Function()? beforeWorkspaceRequest;

  void _authorizeRequest(String path) {
    beforeRequest?.call();
    final endpoint = '/${path.split('?').first.replaceFirst(RegExp(r'^/'), '')}';
    if (endpoint.startsWith('/v1/auth/') ||
        endpoint.startsWith('/v1/account/') ||
        endpoint == '/v1/account' ||
        endpoint == '/v1/privacy/state' ||
        endpoint == '/v1/privacy/policy' ||
        endpoint == '/v1/workspace/export') {
      return;
    }
    beforeWorkspaceRequest?.call();
  }

  Future<AccessPage> accessPage(AccessKind kind, {String? after}) async => AccessPage.fromJson(
    asJsonMap(await _get('/v1/account/access/${kind.wire}', query: {'limit': 50, 'after': ?after})),
  );
  Future<void> revokeAccess(AccessKind kind, AccessSummary target) async {
    final path = '/v1/account/access/${kind.wire}/${Uri.encodeComponent(target.id)}';
    final query = target.tenantId == null ? '' : '?tenant_id=${Uri.encodeComponent(target.tenantId!)}';
    await _delete('$path$query');
  }

  Future<LearnerPreferences> learnerPreferences() async =>
      LearnerPreferences.fromJson(asJsonMap(await _get('/v1/learning/preferences')));
  Future<LearnerPreferences> setRetention(RetentionCommand command) async =>
      LearnerPreferences.fromJson(asJsonMap(await _post('/v1/learning/preferences', command.toJson())));
  Future<StudyList> studyList() async => StudyList.fromJson(asJsonMap(await _get('/v1/learning/decks', query: _today)));
  Future<StudyDeckControl> setStudyDeck(String id, StudyDeckCommand command) async => StudyDeckControl.fromJson(
    asJsonMap(await _post('/v1/learning/decks/${Uri.encodeComponent(id)}/control', command.toJson())),
  );
  Future<LearnerCardControl> cardControl(String id) async =>
      LearnerCardControl.fromJson(asJsonMap(await _get('/v1/learning/cards/${Uri.encodeComponent(id)}/control')));
  Future<LearnerCardControl> setCardControl(String id, CardControlCommand command) async => LearnerCardControl.fromJson(
    asJsonMap(await _post('/v1/learning/cards/${Uri.encodeComponent(id)}/control', command.toJson())),
  );
  Future<HiddenCardsPage> hiddenCards({String? after}) async =>
      HiddenCardsPage.fromJson(asJsonMap(await _get('/v1/learning/hidden', query: {'after': ?after, 'limit': 50})));

  Future<PasswordStatus> passwordStatus() async =>
      PasswordStatus.fromJson(asJsonMap(await _get('/v1/account/password')));
  Future<PasswordRequestAccepted> requestPasswordVerification(
    PasswordVerificationRequest request, {
    bool resend = false,
  }) async => PasswordRequestAccepted.fromJson(
    asJsonMap(
      await _post(
        resend ? '/v1/auth/password/verification/resend' : '/v1/auth/password/verification',
        request.toJson(),
      ),
    ),
  );
  Future<void> verifyPasswordEmail(PasswordChallengeRequest request) async {
    await _post('/v1/auth/password/verification/confirm', request.toJson());
  }

  Future<PasswordRequestAccepted> requestPasswordReset(PasswordEmailRequest request) async =>
      PasswordRequestAccepted.fromJson(asJsonMap(await _post('/v1/auth/password/reset', request.toJson())));
  Future<void> resetPassword(PasswordResetRequest request) async {
    await _post('/v1/auth/password/reset/confirm', request.toJson());
  }

  Future<void> changePassword(PasswordChangeRequest request) async {
    await _post('/v1/account/password', request.toJson());
  }

  // 调用者逐次创建令牌；方法返回前取消该令牌以释放响应上游。
  Future<void> sendDiagnostic(DiagnosticReport report, CancelToken cancelToken) async {
    try {
      if (renewAccess?.call() case final renewal?) await _renewed(renewal);
      beforeRequest?.call();
      beforeWorkspaceRequest?.call();
      final response = await _dio.postUri<ResponseBody>(
        resolve('/v1/diagnostics/reports'),
        data: report.toJson(),
        cancelToken: cancelToken,
        options: Options(
          headers: authHeaders,
          contentType: Headers.jsonContentType,
          responseType: ResponseType.stream,
          followRedirects: false,
          sendTimeout: AppConfig.httpConnectTimeout,
        ),
      );
      // 回执正文不参与授权或重试，不将不可信响应缓冲到内存。
      await response.data?.stream.listen(null).cancel();
    } on DioException catch (error) {
      if (error.error is CredentialTransportException) throw const CredentialTransportException();
      if (_rejectsCurrentToken(error)) onUnauthorized?.call();
      throw const RequestException('Diagnostic delivery failed');
    } catch (_) {
      throw const RequestException('Diagnostic delivery failed');
    } finally {
      // Dio 的返回流取消不会取消上游；每次请求结束都显式释放真实传输。
      cancelToken.cancel('Diagnostic request completed');
      await cancelToken.whenCancel;
    }
  }

  Future<SessionResponse> loginSession(LoginRequest request) async =>
      SessionResponse.fromJson(asJsonMap(await _post('/v1/auth/sessions', request.toJson())));
  Future<SessionResponse> registerSession(RegisterRequest request) async =>
      SessionResponse.fromJson(asJsonMap(await _post('/v1/auth/sessions/register', request.toJson())));
  Future<SessionResponse> rotateSession(String refreshToken) async => SessionResponse.fromJson(
    asJsonMap(await _post('/v1/auth/sessions/refresh', SessionRefreshRequest(refreshToken: refreshToken).toJson())),
  );
  Future<SessionResponse> selectWorkspace(String tenantId) async => SessionResponse.fromJson(
    asJsonMap(await _post('/v1/auth/sessions/workspace', WorkspaceSessionRequest(tenantId: tenantId).toJson())),
  );
  Future<List<MembershipSummary>> memberships() async =>
      asJsonList(await _get('/v1/account/memberships')).map((v) => MembershipSummary.fromJson(asJsonMap(v))).toList();
  Future<void> revokeSession({bool everywhere = false}) async {
    await _delete(everywhere ? '/v1/auth/sessions' : '/v1/auth/sessions/current');
  }

  @override
  Future<SessionResponse> completeSession(String provider, OidcCompleteRequest request) async =>
      SessionResponse.fromJson(
        asJsonMap(await _post('/v1/auth/sessions/oidc/${Uri.encodeComponent(provider)}/complete', request.toJson())),
      );
  @override
  Future<void> completeLink(String provider, OidcCompleteRequest request) async {
    await _post('/v1/auth/sessions/oidc/${Uri.encodeComponent(provider)}/link/complete', request.toJson());
  }

  /// 认证请求头。
  Map<String, String> get authHeaders {
    final token = currentToken == null ? _accessToken : currentToken!();
    return token == null ? const {} : {'Authorization': 'Bearer $token'};
  }

  /// 相对引用保留部署 base path；协议相对地址和非 HTTP(S) 引用不能混入。
  Uri resolve(String pathOrUrl) {
    if (pathOrUrl.startsWith('//') || pathOrUrl.contains('\\')) {
      throw const FormatException('Invalid URL authority');
    }
    _validateReference(pathOrUrl);
    final parsed = Uri.parse(pathOrUrl);
    final uri = parsed.hasScheme ? parsed : Uri.parse('$baseUrl/${pathOrUrl.replaceFirst(RegExp(r'^/'), '')}');
    _validateAssetUri(uri);
    return uri;
  }

  static void _validateReference(String raw) {
    if (raw.contains('\\') || RegExp(r'(^|/)(\.|%2e){1,2}(/|$)', caseSensitive: false).hasMatch(raw.split('?').first)) {
      throw const FormatException('Invalid asset path');
    }
  }

  static void _validateAssetUri(Uri uri) {
    if (!{'http', 'https'}.contains(uri.scheme) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasFragment ||
        uri.pathSegments.any((segment) => segment == '..' || segment == '.') ||
        uri.toString().contains('\\') ||
        RegExp(r'%(2f|5c)', caseSensitive: false).hasMatch(uri.path)) {
      throw const FormatException('Invalid asset URL');
    }
  }

  /// bearer 只属于配置 API 的精确 origin 和资产端点，逐跳重新计算。
  Map<String, String> assetHeaders(Uri uri) {
    final base = Uri.parse(baseUrl);
    if (uri.origin != base.origin) return const {};
    final prefix = base.path.replaceFirst(RegExp(r'/$'), '');
    if (uri.path.startsWith('$prefix/assets/')) return authHeaders;
    if (uri.path.startsWith('$prefix/v1/') && _serverSpeechClip.hasMatch(uri.path.substring(prefix.length))) {
      return authHeaders;
    }
    final community = '$prefix/v1/community/decks/';
    if (uri.path.startsWith(community) &&
        RegExp(r'^[A-Za-z0-9_-]+/versions/[0-9]+/pronunciation/[a-f0-9]{64}\.(mp3|ogg)$')
            .hasMatch(uri.path.substring(community.length))) {
      return authHeaders;
    }
    return const {};
  }

  /// `GET /v1/server-info`。
  Future<ServerInfo> serverInfo() async => ServerInfo.fromJson(asJsonMap(await _get('/v1/server-info')));

  static final _serverSpeechClip = RegExp(
    r'^/v1/(cards/[A-Za-z0-9_-]+/pronunciation/[0-9]+|community/decks/[A-Za-z0-9_-]+/versions/[0-9]+/cards/[0-9]+/pronunciation)/[a-f0-9]{64}/[a-f0-9]{64}\.wav$',
  );

  Future<String?> serverPronunciationConfiguration() async {
    final info = await serverInfo();
    if (info.protocolMajor != AppConfig.supportedProtocolMajor) {
      throw const IncompatibleServerException('Unsupported server-info protocol major');
    }
    if (!info.features.contains(serverPronunciationCapability)) return null;
    for (final feature in info.features) {
      if (!feature.startsWith(_speechConfigPrefix)) continue;
      final identity = feature.substring(_speechConfigPrefix.length);
      if (RegExp(r'^[a-f0-9]{64}$').hasMatch(identity)) return identity;
    }
    return null;
  }

  Future<AssetRef> serverPronunciation(String path, {required String configuration, required bool generate}) async {
    final headers = {'x-memoswish-speech-config': configuration};
    final data = generate ? await _post(path, const {}, headers: headers) : await _get(path, headers: headers);
    final asset = asJsonMap(data).reqObject('audio', AssetRef.fromJson);
    if (asset.mime != 'audio/wav' ||
        asset.bytes < 44 ||
        asset.bytes > 10 * 1024 * 1024 ||
        asset.key != '${asset.sha256}.wav' ||
        asset.url != '$path/${asset.key}' ||
        !_serverSpeechClip.hasMatch(asset.url)) {
      throw const ProtocolException('Invalid pronunciation asset');
    }
    return asset;
  }

  /// 公开政策由无凭据客户端读取，账户状态通过会话命令读取和更新。
  Future<PrivacyPolicy> privacyPolicy() async => PrivacyPolicy.fromJson(asJsonMap(await _get('/v1/privacy/policy')));
  Future<PrivacyState> privacyState() async => PrivacyState.fromJson(asJsonMap(await _get('/v1/privacy/state')));
  Future<PrivacyState> updatePrivacy(PrivacyUpdate update) async =>
      PrivacyState.fromJson(asJsonMap(await _post('/v1/privacy/state', update.toJson())));

  /// `POST /v1/auth/login`。
  Future<AuthResponse> login(LoginRequest request) async =>
      AuthResponse.fromJson(asJsonMap(await _post('/v1/auth/login', request.toJson())));

  /// `POST /v1/auth/register`。
  Future<AuthResponse> register(RegisterRequest request) async =>
      AuthResponse.fromJson(asJsonMap(await _post('/v1/auth/register', request.toJson())));

  /// `POST /v1/auth/refresh`（刷新当前会话访问令牌）。
  Future<AuthResponse> refreshToken() async {
    if (isOfflineDemo) {
      return AuthResponse(
        accessToken: _accessToken ?? 'demo_refreshed_token',
        tokenType: 'Bearer',
        expiresIn: 604800,
        user: const UserProfile(
          userId: 'demo_user',
          tenantId: 'demo_tenant',
          displayName: 'Demo Learner',
          role: 'owner',
        ),
      );
    }
    return AuthResponse.fromJson(asJsonMap(await _post('/v1/auth/refresh', const {})));
  }

  /// `GET /v1/usage`（获取当前租户套餐配额与用量摘要）。
  Future<Map<String, Object?>> fetchUsage() async {
    if (isOfflineDemo) {
      return const {
        'tenant_id': 'demo_tenant',
        'plan': 'self-hosted',
        'metrics': [
          {'metric': 'tts_chars', 'used': 320, 'held': 0, 'uncertain': 0, 'limit': null},
          {'metric': 'mcp_calls', 'used': 0, 'held': 0, 'uncertain': 0, 'limit': null},
          {'metric': 'card_writes', 'used': 5, 'held': 0, 'uncertain': 0, 'limit': 10000},
        ],
      };
    }
    return Map<String, Object?>.from(asJsonMap(await _get('/v1/usage')));
  }

  /// `GET /v1/account/export`（导出个人账户与学习数据）。
  Future<Map<String, Object?>> exportAccountData() async {
    if (isOfflineDemo) {
      return {'decks': demoDecksIn(_demoLanguage).length, 'cards': demoCardsIn(_demoLanguage).length};
    }
    return Map<String, Object?>.from(asJsonMap(await _get('/v1/account/export')));
  }

  /// 启动浏览器登录或显式关联事务。
  @override
  Future<OidcStartResponse> start(String provider, OidcStartRequest request, {required bool link}) async =>
      OidcStartResponse.fromJson(
        asJsonMap(
          await _post(
            '/v1/auth/oidc/${Uri.encodeComponent(provider)}/${link ? 'link/start' : 'start'}',
            request.toJson(),
          ),
        ),
      );

  @override
  Future<AuthResponse> complete(String provider, OidcCompleteRequest request) async => AuthResponse.fromJson(
    asJsonMap(await _post('/v1/auth/oidc/${Uri.encodeComponent(provider)}/complete', request.toJson())),
  );

  Future<List<LinkedIdentity>> linkedIdentities() async =>
      asJsonList(await _get('/v1/account/identities'))
          .map((value) => LinkedIdentity.fromJson(asJsonMap(value)))
          .toList();

  Future<void> unlinkIdentity(String provider) async {
    await _delete('/v1/account/identities/${Uri.encodeComponent(provider)}');
  }

  /// 保存归档时保留服务端原始字段，类型化投影只供 UI 预览使用。
  Future<Map<String, Object?>> exportScopedAccountData({bool workspace = false}) async {
    if (isOfflineDemo) {
      throw const ProtocolException('Export requires a live server');
    }
    return Map<String, Object?>.from(
      asJsonMap(await _get(workspace ? '/v1/workspace/export' : '/v1/account/export/full')),
    );
  }

  Future<PersonalAccountExport> exportPersonalAccount() async =>
      PersonalAccountExport.fromJson(await exportScopedAccountData());
  Future<WorkspaceExport> exportWorkspace() async =>
      WorkspaceExport.fromJson(await exportScopedAccountData(workspace: true));
  Future<int> leaveWorkspace(WorkspaceConfirmation request) => _lifecycle('/v1/workspace/leave', request.toJson());
  Future<int> deleteWorkspace(WorkspaceConfirmation request) => _lifecycle('/v1/workspace/delete', request.toJson());
  Future<int> closeAccount(CloseAccountRequest request) => _lifecycle('/v1/account/close', request.toJson());
  Future<int> transferOwnership(TransferOwnershipRequest request) =>
      _lifecycle('/v1/workspace/transfer-ownership', request.toJson());

  Future<int> _lifecycle(String path, JsonMap request) async {
    if (isOfflineDemo) {
      throw const ProtocolException('Lifecycle requires a live server');
    }
    if (renewAccess?.call() case final renewal?) await _renewed(renewal);
    beforeRequest?.call();
    try {
      final response = await _dio.postUri<String>(
        resolve(path),
        data: request,
        options: Options(headers: authHeaders, responseType: ResponseType.plain),
      );
      final status = response.statusCode;
      if (status != 202 && status != 204) {
        throw const ProtocolException('Unexpected lifecycle response');
      }
      return status!;
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  Future<int> eraseAccount() => _delete('/v1/account');

  /// 删除已经没有任何工作区的账号；仍有工作区时服务端拒绝。
  Future<int> closeEmptyAccount() => _delete('/v1/account/empty');

  /// 删除操作携带调用方看到的版本，冲突交由调用方重新读取后处理。
  Future<int> deleteCard(LearnCard card) =>
      _delete('/v1/cards/${Uri.encodeComponent(card.id)}?expected_revision=${card.revision}');

  /// 删除卡组及其中的卡片，协议 2.37 起提供。
  Future<void> deleteDeck(String deckId) => _delete('/v1/decks/${Uri.encodeComponent(deckId)}');

  Future<int> _delete(String path) async {
    if (renewAccess?.call() case final renewal?) await _renewed(renewal);
    _authorizeRequest(path);
    try {
      final response = await _dio.deleteUri<String>(
        resolve(path),
        options: Options(headers: authHeaders, responseType: ResponseType.plain, followRedirects: false),
      );
      final status = response.statusCode;
      if (status != 202 && status != 204) {
        throw const ProtocolException('Unexpected deletion response');
      }
      return status!;
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  Future<UserProfile> me() async => UserProfile.fromJson(asJsonMap(await _get('/v1/me')));

  static int get _utcOffsetMinutes => DateTime.now().timeZoneOffset.inMinutes;

  /// 到期按本地学习日计算；旧服务端忽略这个参数。
  static JsonMap get _today => {'utc_offset_minutes': _utcOffsetMinutes};

  /// `GET /v1/feed`。
  Future<FeedPage> feed({String? sessionId, String? cursor, String? requestId, int? limit, String? deckId}) async {
    if (isOfflineDemo) {
      return buildDemoFeedPage(deckId: deckId, language: _demoLanguage);
    }
    final query = FeedQuery(
      sessionId: sessionId,
      cursor: cursor,
      requestId: requestId,
      limit: limit,
      deckId: deckId,
      utcOffsetMinutes: _utcOffsetMinutes,
    ).toJson();
    return FeedPage.fromJson(asJsonMap(await _get('/v1/feed', query: query)));
  }

  /// 只学本人的卡片并先复习到期的，自协议 2.38 起可用；[practice] 提前练习未到期的卡片，自 2.39 起可用。
  Future<FeedPage> studyFeed(FeedQuery query, {bool practice = false}) async {
    final mode = practice ? 'practice' : 'study';
    return FeedPage.fromJson(asJsonMap(await _get('/v1/feed', query: {...query.toJson(), 'mode': mode, ..._today})));
  }

  /// `POST /v1/feedback`。
  Future<FeedbackAck> submitFeedback(FeedbackBatch batch) async {
    if (isOfflineDemo) {
      return FeedbackAck(accepted: batch.events.length, duplicates: 0);
    }
    return FeedbackAck.fromJson(asJsonMap(await _post('/v1/feedback', batch.toJson())));
  }

  /// `GET /v1/stats`（支持可选 `deck_id` 过滤）。
  Future<LearningStats> stats({String? deckId}) async {
    if (isOfflineDemo) {
      return buildDemoLearningStats(deckId: deckId, language: _demoLanguage);
    }
    final query = <String, dynamic>{..._today};
    putIfNotNull(query, 'deck_id', deckId);
    return LearningStats.fromJson(asJsonMap(await _get('/v1/stats', query: query)));
  }

  /// `GET /v1/stats/activity`；日期按本机当前时区划分。
  Future<LearningActivity> learningActivity(LearningActivityQuery query) async =>
      LearningActivity.fromJson(asJsonMap(await _get('/v1/stats/activity', query: query.toJson())));

  /// `GET /v1/starred`（获取重点收藏卡片列表，支持可选 `deck_id` 过滤）。
  Future<List<LearnCard>> starredCards({String? deckId}) async {
    if (isOfflineDemo) {
      return buildDemoStarredCards(deckId: deckId, language: _demoLanguage);
    }
    final query = <String, dynamic>{};
    putIfNotNull(query, 'deck_id', deckId);
    return asJsonList(await _get('/v1/starred', query: query)).map((e) => LearnCard.fromJson(asJsonMap(e))).toList();
  }

  /// `POST /v1/cards/{card_id}/explain`（获取或追问 AI 深度解析）。
  Future<CardExplanation> explainCard(
    String cardId, {
    String? question,
    String? locale,
    String? requestId,
    ExplainTask? task,
  }) async {
    if (isOfflineDemo) {
      final cards = demoCardsIn(_demoLanguage);
      final matched = cards.firstWhere((c) => c.id == cardId, orElse: () => cards.first);
      return buildDemoCardExplanation(matched, question: question, locale: locale);
    }
    final req = ExplainRequest(question: question, locale: locale, requestId: requestId, task: task);
    return CardExplanation.fromJson(
      asJsonMap(await _post('/v1/cards/${Uri.encodeComponent(cardId)}/explain', req.toJson())),
    );
  }

  /// 处置查询不生成新身份，也不触发提供者执行。
  Future<ExplainOperation> explanationOperation(String requestId) async =>
      ExplainOperation.fromJson(asJsonMap(await _get('/v1/explanations/${Uri.encodeComponent(requestId)}')));

  /// 管理员提交已经核验的证据，不自动重试核账命令。
  Future<ExplainOperation> reconcileExplanation(String requestId, ExplainReconcileRequest evidence) async =>
      ExplainOperation.fromJson(
        asJsonMap(await _post('/v1/explanations/${Uri.encodeComponent(requestId)}/reconcile', evidence.toJson())),
      );

  /// `GET /v1/decks/{deck_id}/export`（导出卡组内容包）。
  Future<DeckPack> exportDeck(String deckId) async {
    if (isOfflineDemo) {
      return buildDemoDeckPack(deckId, language: _demoLanguage);
    }
    return DeckPack.fromJson(asJsonMap(await _get('/v1/decks/${Uri.encodeComponent(deckId)}/export')));
  }

  /// `POST /v1/decks/import`（导入卡组内容包）。
  Future<Deck> importDeck(DeckPack pack) async {
    if (isOfflineDemo) {
      return pack.deck;
    }
    return Deck.fromJson(asJsonMap(await _post('/v1/decks/import', pack.toJson())));
  }

  /// 自包含媒体导出；demo 模式没有可移植媒体来源。
  Future<PortableDeckPack> exportPortableDeck(String deckId) async {
    if (isOfflineDemo) throw StateError('Portable export requires a server');
    return PortableDeckPack.fromJson(asJsonMap(await _get('/v1/decks/${Uri.encodeComponent(deckId)}/export/portable')));
  }

  /// 备份保留服务端给出的完整内容，不经过本机模型，避免丢掉这个版本不认识的字段。
  Future<JsonMap> exportDeckForBackup(String deckId, {required bool media}) async {
    if (isOfflineDemo) throw StateError('Backup requires a server');
    final path = '/v1/decks/${Uri.encodeComponent(deckId)}/export';
    return asJsonMap(media ? await _get('$path/portable', query: {'exclude_archived': 'true'}) : await _get(path));
  }

  Future<Deck> importDeckFromBackup(JsonMap pack, {required String requestId}) async =>
      Deck.fromJson(asJsonMap(await _post('/v1/decks/import/portable', pack, headers: {'Idempotency-Key': requestId})));

  Future<DeckProgress> deckProgress(String deckId) async =>
      DeckProgress.fromJson(asJsonMap(await _get('/v1/learning/decks/${Uri.encodeComponent(deckId)}/progress')));

  Future<DeckProgressReceipt> restoreDeckProgress(String deckId, DeckProgress progress) async =>
      DeckProgressReceipt.fromJson(
        asJsonMap(await _post('/v1/learning/decks/${Uri.encodeComponent(deckId)}/progress', progress.toJson())),
      );

  /// 重试必须复用调用方保存的身份；不自动补发或生成语音。
  Future<Deck> importPortableDeck(PortableDeckPack pack, {required String requestId}) async {
    if (isOfflineDemo) throw StateError('Portable import requires a server');
    return Deck.fromJson(
      asJsonMap(await _post('/v1/decks/import/portable', pack.toJson(), headers: {'Idempotency-Key': requestId})),
    );
  }

  /// 获取卡组列表。
  Future<List<Deck>> decks() async {
    if (isOfflineDemo) {
      return demoDecksIn(_demoLanguage);
    }
    return asJsonList(await _get('/v1/decks')).map((e) => Deck.fromJson(asJsonMap(e))).toList();
  }

  /// `GET /v1/decks/{deck_id}/cards`。
  Future<List<LearnCard>> deckCards(String deckId) async {
    if (isOfflineDemo) {
      return demoCardsIn(_demoLanguage).where((c) => c.deckId == deckId).toList();
    }
    return asJsonList(await _get('/v1/decks/${Uri.encodeComponent(deckId)}/cards'))
        .map((e) => LearnCard.fromJson(asJsonMap(e)))
        .toList();
  }

  /// `GET /v1/cards/{card_id}`。
  Future<LearnCard> card(String cardId) async {
    if (isOfflineDemo) {
      final cards = demoCardsIn(_demoLanguage);
      return cards.firstWhere((c) => c.id == cardId, orElse: () => cards.first);
    }
    return LearnCard.fromJson(asJsonMap(await _get('/v1/cards/${Uri.encodeComponent(cardId)}')));
  }

  Future<List<LearnCard>> contentCards(String id, {int offset = 0, String query = ''}) async => asJsonList(
    await _get(
      '/v1/decks/${Uri.encodeComponent(id)}/cards',
      query: {'offset': offset, 'limit': 50, if (query.isNotEmpty) 'query': query},
    ),
  ).map((e) => LearnCard.fromJson(asJsonMap(e))).toList();
  Future<DeckCardsAdded> addDeckCards(String id, DeckCardsAdd input) async => DeckCardsAdded.fromJson(
    asJsonMap(await _post('/v1/content/decks/${Uri.encodeComponent(id)}/cards', input.toJson())),
  );
  Future<LearnCard> saveContentCard(CardSave command) async =>
      LearnCard.fromJson(asJsonMap(await _post('/v1/content/cards', command.toJson())));
  Future<LearnCard> publishContentCard(String id, PublicationCommand command) async => LearnCard.fromJson(
    asJsonMap(await _post('/v1/content/cards/${Uri.encodeComponent(id)}/publication', command.toJson())),
  );
  Future<Deck> createContentDeck(String title, String description, String language) async => Deck.fromJson(
    asJsonMap(await _post('/v1/content/decks', {'title': title, 'description': description, 'language': language})),
  );
  Future<Deck> editContentDeck(String id, DeckEdit command) async =>
      Deck.fromJson(asJsonMap(await _post('/v1/content/decks/${Uri.encodeComponent(id)}', command.toJson())));
  Future<List<StarterDeck>> contentStarters() async =>
      asJsonList(await _get('/v1/content/starters')).map((e) => StarterDeck.fromJson(asJsonMap(e))).toList();
  Future<Deck> installContentStarter(String id, String key) async => Deck.fromJson(
    asJsonMap(
      await _post(
        '/v1/content/starters/${Uri.encodeComponent(id)}/install',
        StarterInstall(idempotencyKey: key).toJson(),
      ),
    ),
  );
  Future<ApkgImportResult> importContentApkg(ContentApkgImport input) async =>
      ApkgImportResult.fromJson(asJsonMap(await _post('/v1/content/import/apkg', input.toJson())));

  Future<Deck> importContent(ContentImport input) async =>
      Deck.fromJson(asJsonMap(await _post('/v1/content/import', input.toJson())));
  Future<List<ContentReport>> contentReports(String id, {int offset = 0}) async => asJsonList(
    await _get('/v1/content/cards/${Uri.encodeComponent(id)}/reports', query: {'offset': offset, 'limit': 50}),
  ).map((e) => ContentReport.fromJson(asJsonMap(e))).toList();
  Future<ContentReport> reportContent(String id, ReportCreate input) async => ContentReport.fromJson(
    asJsonMap(await _post('/v1/content/cards/${Uri.encodeComponent(id)}/reports', input.toJson())),
  );
  Future<List<CardRevision>> contentRevisions(String id, {int before = 4294967296}) async => asJsonList(
    await _get('/v1/content/cards/${Uri.encodeComponent(id)}/revisions', query: {'before': before, 'limit': 50}),
  ).map((e) => CardRevision.fromJson(asJsonMap(e))).toList();

  /// `GET /v1/bgm`。
  Future<List<BgmTrack>> bgm() async =>
      asJsonList(await _get('/v1/bgm')).map((e) => BgmTrack.fromJson(asJsonMap(e))).toList();

  /// 流式有界下载；独立 HTTP 实例不会继承 API 的 Cookie、拦截器或默认认证头。
  Future<void> download(Uri url, String savePath, {int? expectedBytes}) async {
    if (renewAccess?.call() case final renewal?) await _renewed(renewal);
    beforeRequest?.call();
    beforeWorkspaceRequest?.call();
    const ceiling = 64 * 1024 * 1024;
    if (expectedBytes != null && (expectedBytes < 0 || expectedBytes > ceiling)) {
      throw const FormatException('Invalid asset size');
    }
    final limit = expectedBytes ?? ceiling;
    var destination = url;
    final visited = <String>{};
    final file = File(savePath);
    IOSink? sink;
    try {
      for (var hop = 0; hop <= 5; hop++) {
        beforeWorkspaceRequest?.call();
        _validateAssetUri(destination);
        if (destination.queryParameters.containsKey('access_token')) {
          final query = Map<String, List<String>>.from(destination.queryParametersAll)..remove('access_token');
          destination = query.isEmpty ? destination.replace(query: '') : destination.replace(queryParameters: query);
        }
        if (!visited.add(destination.toString())) {
          throw const FormatException('Asset redirect loop');
        }
        final response = await _assetDio.getUri<ResponseBody>(
          destination,
          options: Options(
            headers: {'Authorization': null, 'Cookie': null, 'Proxy-Authorization': null, ...assetHeaders(destination)},
            responseType: ResponseType.stream,
            followRedirects: false,
            validateStatus: (status) => status == 200 || (status != null && status >= 300 && status < 400),
          ),
        );
        final body = response.data!;
        if (response.statusCode != 200) {
          // 取消流即关闭此 hop，不能消耗无界重定向响应体。
          await body.stream.listen(null).cancel();
          final location = response.headers.value('location');
          if (hop == 5 ||
              location == null ||
              location.isEmpty ||
              !{301, 302, 303, 307, 308}.contains(response.statusCode)) {
            throw const FormatException('Invalid asset redirect');
          }
          _validateReference(location);
          final next = destination.resolve(location);
          if (destination.scheme == 'https' && next.scheme != 'https') {
            throw const FormatException('Asset redirect downgrade');
          }
          destination = next;
          continue;
        }
        final declared = int.tryParse(response.headers.value('content-length') ?? '');
        if (declared != null && (declared > limit || (expectedBytes != null && declared != expectedBytes))) {
          await body.stream.listen(null).cancel();
          throw const FormatException('Asset response length mismatch');
        }
        sink = file.openWrite();
        var received = 0;
        await for (final chunk in body.stream) {
          received += chunk.length;
          if (received > limit) {
            throw const FormatException('Asset response exceeds byte limit');
          }
          sink.add(chunk);
          await sink.flush();
        }
        if ((expectedBytes != null && received != expectedBytes) || (declared != null && received != declared)) {
          throw const FormatException('Asset response length mismatch');
        }
        await sink.close();
        sink = null;
        return;
      }
    } catch (error) {
      await sink?.close();
      if (await file.exists()) await file.delete();
      if (error is DioException && error.error is CredentialTransportException) {
        throw const CredentialTransportException();
      }
      // 不传播可能带 URL query、令牌或 provider 内容的 Dio 错误。
      throw const FormatException('Asset download failed');
    }
  }

  Future<Object?> _get(
    String path, {
    Map<String, dynamic>? query,
    CancelToken? cancelToken,
    Map<String, String>? headers,
  }) async {
    if (renewAccess?.call() case final renewal?) await _renewed(renewal);
    _authorizeRequest(path);
    try {
      final res = await _dio.getUri<String>(
        resolve(path).replace(queryParameters: query == null || query.isEmpty ? null : _stringify(query)),
        cancelToken: cancelToken,
        options: Options(
          headers: {...authHeaders, ...?headers},
          responseType: ResponseType.plain,
          followRedirects: false,
        ),
      );
      return _decode(res.data);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  Future<Object?> _post(String path, JsonMap body, {Map<String, String>? headers}) =>
      _write('POST', path, body, headers: headers);

  Future<Object?> _write(String method, String path, JsonMap body, {Map<String, String>? headers}) async {
    if (renewAccess?.call() case final renewal?) await _renewed(renewal);
    _authorizeRequest(path);
    try {
      final res = await _dio.requestUri<String>(
        resolve(path),
        data: body,
        options: Options(
          method: method,
          headers: {...authHeaders, ...?headers},
          contentType: Headers.jsonContentType,
          responseType: ResponseType.plain,
          followRedirects: false,
        ),
      );
      return _decode(res.data);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  static Map<String, String> _stringify(Map<String, dynamic> query) => query.map((k, v) => MapEntry(k, v.toString()));

  static Object? _decode(Object? data) {
    if (data is String && data.isNotEmpty) {
      try {
        return jsonDecode(data);
      } on FormatException {
        throw const ProtocolException('Response is not valid JSON');
      }
    }
    return data;
  }

  /// 换新前发出的请求才收到的 401 不说明当前令牌失效。
  bool _rejectsCurrentToken(DioException e) =>
      e.response?.statusCode == 401 && e.requestOptions.headers['Authorization'] == authHeaders['Authorization'];

  MemoswishException _mapError(DioException e) {
    if (e.error is CredentialTransportException) return const CredentialTransportException();
    if (_rejectsCurrentToken(e)) onUnauthorized?.call();
    final res = e.response;
    if (res == null) {
      return switch (e.type) {
        DioExceptionType.connectionError ||
        DioExceptionType.connectionTimeout ||
        DioExceptionType.sendTimeout ||
        DioExceptionType.receiveTimeout => NetworkException(e.type.name),
        _ => RequestException(e.type.name),
      };
    }
    final status = res.statusCode ?? 0;
    try {
      final err = ApiError.fromJson(asJsonMap(_decode(res.data)));
      final path = e.requestOptions.path;
      final registration = path.endsWith('/v1/auth/register') || path.endsWith('/v1/auth/sessions/register');
      if (registration && status == 409 && err.code == 'registration_policy_required') {
        return const ApiException(
          statusCode: 409,
          code: 'registration_policy_required',
          message: 'Current registration policy required',
        );
      }
      // 注册冲突只说明登录 ID 已被占用，不含服务端原文；保留机器码以便表单提示改为登录。
      if (registration && status == 409 && err.code == 'conflict') {
        return const ApiException(statusCode: 409, code: 'conflict', message: 'Sign-in ID already in use');
      }
      final sensitive = path.contains('/auth/') || path.endsWith('/account/password');
      return ApiException(
        statusCode: status,
        code: sensitive ? 'http_$status' : err.code,
        message: sensitive ? 'Authentication request failed' : err.message,
      );
    } catch (_) {
      return ApiException(statusCode: status, code: 'http_$status', message: 'HTTP $status');
    }
  }
}
