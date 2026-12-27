/// 服务端信息、认证与错误协议模型（镜像 `memoswish-protocol/src/server.rs`、`error.rs`）。
library;

import '../../core/json.dart';

/// 服务端部署模式。
enum DeploymentMode {
  /// 单用户自托管：无需登录。
  singleUser('single_user'),

  /// 多租户：必须携带 JWT 或 API Token。
  multiTenant('multi_tenant');

  const DeploymentMode(this.wire);

  /// 协议字符串。
  final String wire;

  /// 从协议字符串解析；未知值按更严格的 [multiTenant] 处理。
  static DeploymentMode fromWire(String? value) =>
      DeploymentMode.values.firstWhere((e) => e.wire == value, orElse: () => DeploymentMode.multiTenant);
}

/// `GET /v1/server-info` 响应。
class ServerInfo {
  /// 构造服务端信息。
  const ServerInfo({
    required this.name,
    required this.version,
    required this.protocolVersion,
    required this.mode,
    required this.features,
    required this.registrationOpen,
    required this.ttsEngines,
    this.oidcProviders = const [],
    this.opaqueSessions = false,
    this.contentLifecycle,
    this.communityCardReports,
  });

  /// 从 JSON 解析。
  factory ServerInfo.fromJson(JsonMap json) => ServerInfo(
    name: json.reqString('name'),
    version: json.reqString('version'),
    protocolVersion: json.reqString('protocol_version'),
    mode: DeploymentMode.fromWire(json.optString('mode')),
    features: json.stringList('features'),
    registrationOpen: json.reqBool('registration_open'),
    opaqueSessions: json['opaque_sessions'] as bool? ?? false,
    contentLifecycle: json['content_lifecycle'] as bool?,
    communityCardReports: json['community_card_reports'] as bool?,
    ttsEngines: json.stringList('tts_engines'),
    oidcProviders: (json['oidc_providers'] as List<dynamic>? ?? [])
        .map((v) => OidcProviderInfo.fromJson(asJsonMap(v)))
        .toList(),
  );

  /// 服务名（`memoswishd`）。
  final String name;

  /// 服务端版本。
  final String version;

  /// 协议版本（语义化版本）。
  final String protocolVersion;

  /// 部署模式。
  final DeploymentMode mode;

  /// 启用的特性（如 `self-hosted`、`oidc`）。
  final List<String> features;

  /// 是否开放注册。
  final bool registrationOpen;

  /// 服务端完整支持 S21b，历史响应缺省为 false。
  final bool opaqueSessions;
  final bool? contentLifecycle;

  /// 实例启用逐卡报告时为 true，历史响应可省略。
  final bool? communityCardReports;

  /// 可用 TTS 引擎。
  final List<String> ttsEngines;

  /// 已启用的第三方登录能力；旧服务端缺省为空。
  final List<OidcProviderInfo> oidcProviders;

  /// 学习动态、每日新卡上限、「没记住」和服务器学习任务从协议 2.37 起提供。
  bool get supportsStudyInsights =>
      protocolMajor == 2 && (int.tryParse(protocolVersion.split('.').elementAtOrNull(1) ?? '') ?? -1) >= 37;

  /// 按卡组调整学习清单和单独浏览社区卡片从协议 2.38 起提供。
  bool get supportsStudyList =>
      protocolMajor == 2 && (int.tryParse(protocolVersion.split('.').elementAtOrNull(1) ?? '') ?? -1) >= 38;

  /// 社区目录从协议 2.40 起可以按热门或最新排列。
  bool get supportsCatalogSort =>
      protocolMajor == 2 && (int.tryParse(protocolVersion.split('.').elementAtOrNull(1) ?? '') ?? -1) >= 40;

  /// 学完即止的学习队列和提前练习从协议 2.39 起提供。
  bool get supportsPractice =>
      protocolMajor == 2 && (int.tryParse(protocolVersion.split('.').elementAtOrNull(1) ?? '') ?? -1) >= 39;

  /// 每天的复习名额，以及接着 Anki 进度的分批导入，从协议 2.43 起提供。
  bool get supportsReviewPortions =>
      protocolMajor == 2 && (int.tryParse(protocolVersion.split('.').elementAtOrNull(1) ?? '') ?? -1) >= 43;

  /// 往已有卡组里添加清单，以及在卡组内查找，从协议 2.44 起提供。
  bool get supportsDeckLists =>
      protocolMajor == 2 && (int.tryParse(protocolVersion.split('.').elementAtOrNull(1) ?? '') ?? -1) >= 44;

  /// 社区更新差异与加入预检从协议 2.29 起提供。
  bool get supportsCommunityForkPreviews =>
      protocolMajor == 2 && (int.tryParse(protocolVersion.split('.').elementAtOrNull(1) ?? '') ?? -1) >= 29;

  /// 社区概念搜索从协议 2.27 起提供。
  bool get supportsCommunityConceptSearch =>
      protocolMajor == 2 && (int.tryParse(protocolVersion.split('.').elementAtOrNull(1) ?? '') ?? -1) >= 27;

  /// 账户访问清单从协议 2.19 起提供。
  bool get supportsAccessInventory =>
      protocolMajor == 2 && (int.tryParse(protocolVersion.split('.').elementAtOrNull(1) ?? '') ?? -1) >= 19;

  /// 密码生命周期端点从协议 2.15 起提供。
  bool get supportsPasswordLifecycle =>
      protocolMajor == 2 && (int.tryParse(protocolVersion.split('.').elementAtOrNull(1) ?? '') ?? -1) >= 15;

  /// 服务器能否发送找回密码的邮件；协议 2.42 之前的服务器没有说明。
  bool? get sendsPasswordEmail =>
      protocolMajor == 2 && (int.tryParse(protocolVersion.split('.').elementAtOrNull(1) ?? '') ?? -1) >= 42
      ? features.contains('password-email-v1')
      : null;

  /// 可以读取和恢复每张卡片的学习进度，用于备份和搬家。
  bool get supportsStudyProgress => features.contains('study-progress-v1');

  /// 可以列出本人公开的卡组，再次发布时更新原来的作品。
  bool get supportsPublishedDecks => features.contains('published-decks-v1');
  bool get supportsLibrary => features.contains('personal-library-v1');

  /// 协议主版本号（解析失败返回 -1）。
  int get protocolMajor => int.tryParse(protocolVersion.split('.').first) ?? -1;

  /// S6 在 2.10 引入显式生命周期命令。
  bool get supportsLifecycle =>
      protocolMajor == 2 && (int.tryParse(protocolVersion.split('.').elementAtOrNull(1) ?? '') ?? -1) >= 10;

  /// 是否无需登录。
  bool get requiresLogin => mode == DeploymentMode.multiTenant;

  /// 序列化为 JSON。
  JsonMap toJson() => {
    'features': features,
    'mode': mode.wire,
    'name': name,
    'protocol_version': protocolVersion,
    'registration_open': registrationOpen,
    'opaque_sessions': opaqueSessions,
    'community_card_reports': ?communityCardReports,
    if (contentLifecycle != null) 'content_lifecycle': contentLifecycle,
    'tts_engines': ttsEngines,
    'oidc_providers': oidcProviders.map((v) => v.toJson()).toList(),
    'version': version,
  };
}

/// 用户资料。
class UserProfile {
  /// 构造用户资料。
  const UserProfile({required this.userId, required this.tenantId, required this.displayName, required this.role});

  /// 从 JSON 解析。
  factory UserProfile.fromJson(JsonMap json) => UserProfile(
    userId: json.reqString('user_id'),
    tenantId: json.reqString('tenant_id'),
    displayName: json.reqString('display_name'),
    role: json.reqString('role'),
  );

  /// 用户 ID。
  final String userId;

  /// 租户 ID。
  final String tenantId;

  /// 显示名。
  final String displayName;

  /// 角色（owner / admin / member ...）。
  final String role;

  /// 序列化为 JSON。
  JsonMap toJson() => {'display_name': displayName, 'role': role, 'tenant_id': tenantId, 'user_id': userId};
}

/// 登录 / 注册成功响应。
class AuthResponse {
  /// 构造认证响应。
  const AuthResponse({required this.accessToken, required this.tokenType, required this.expiresIn, required this.user});

  /// 从 JSON 解析。
  factory AuthResponse.fromJson(JsonMap json) => AuthResponse(
    accessToken: json.reqString('access_token'),
    tokenType: json.reqString('token_type'),
    expiresIn: json.reqInt('expires_in'),
    user: json.reqObject('user', UserProfile.fromJson),
  );

  /// 访问令牌。
  final String accessToken;

  /// 令牌类型（Bearer）。
  final String tokenType;

  /// 有效期（秒）。
  final int expiresIn;

  /// 当前用户。
  final UserProfile user;

  /// 序列化为 JSON。
  JsonMap toJson() => {
    'access_token': accessToken,
    'expires_in': expiresIn,
    'token_type': tokenType,
    'user': user.toJson(),
  };
}

/// `POST /v1/auth/login` 请求体。
class LoginRequest {
  /// 构造登录请求。
  const LoginRequest({required this.email, required this.password});

  /// 邮箱。
  final String email;

  /// 密码。
  final String password;

  /// 序列化为 JSON。
  JsonMap toJson() => {'email': email, 'password': password};
}

/// `POST /v1/auth/register` 请求体。
class RegisterRequest {
  /// 构造注册请求。
  const RegisterRequest({
    required this.email,
    required this.password,
    required this.displayName,
    this.tenantName,
    this.consent,
  });

  /// 邮箱。
  final String email;

  /// 密码。
  final String password;

  /// 显示名。
  final String displayName;

  /// 新建租户名称（可选）。
  final String? tenantName;
  final RegistrationConsent? consent;

  /// 序列化为 JSON。
  JsonMap toJson() {
    final map = <String, dynamic>{'display_name': displayName, 'email': email, 'password': password};
    putIfNotNull(map, 'tenant_name', tenantName);
    putIfNotNull(map, 'consent', consent?.toJson());
    return map;
  }
}

/// 托管注册时主动确认的版本及成年地区。
class RegistrationConsent {
  const RegistrationConsent({required this.noticeVersion, required this.termsVersion, required this.adultRegion});

  final String noticeVersion;
  final String termsVersion;
  final String adultRegion;

  JsonMap toJson() => {'notice_version': noticeVersion, 'terms_version': termsVersion, 'adult_region': adultRegion};
}

/// 标准错误载荷（非 2xx 响应体）。
class ApiError {
  /// 构造错误。
  const ApiError({required this.code, required this.message});

  /// 从 JSON 解析。
  factory ApiError.fromJson(JsonMap json) => ApiError(code: json.reqString('code'), message: json.reqString('message'));

  /// 错误码。
  final String code;

  /// 英文描述。
  final String message;

  /// 序列化为 JSON。
  JsonMap toJson() => {'code': code, 'message': message};
}

/// OIDC 协议模型，浏览器与原生 UI 接入见切片 C。
class OidcProviderInfo {
  /// 构造协议载荷。
  const OidcProviderInfo({required this.id, required this.name, required this.native});

  /// 从 JSON 解析。
  factory OidcProviderInfo.fromJson(JsonMap json) =>
      OidcProviderInfo(id: json.reqString('id'), name: json.reqString('name'), native: json.reqBool('native'));

  /// 对应 `id` 字段。
  final String id;

  /// 对应 `name` 字段。
  final String name;

  /// 对应 `native` 字段。
  final bool native;

  /// 序列化为 JSON。
  JsonMap toJson() {
    final map = <String, dynamic>{'id': id, 'name': name, 'native': native};
    return map;
  }
}

/// OIDC 协议模型，浏览器与原生 UI 接入见切片 C。
class OidcStartRequest {
  /// 构造协议载荷。
  const OidcStartRequest({
    required this.returnUri,
    required this.appState,
    required this.codeChallenge,
    this.nativeClientId,
  });

  /// 从 JSON 解析。
  factory OidcStartRequest.fromJson(JsonMap json) => OidcStartRequest(
    returnUri: json.reqString('return_uri'),
    appState: json.reqString('app_state'),
    codeChallenge: json.reqString('code_challenge'),
    nativeClientId: json.optString('native_client_id'),
  );

  /// 对应 `return_uri` 字段。
  final String returnUri;

  /// 对应 `app_state` 字段。
  final String appState;

  /// 对应 `code_challenge` 字段。
  final String codeChallenge;

  /// 对应 `native_client_id` 字段。
  final String? nativeClientId;

  /// 序列化为 JSON。
  JsonMap toJson() {
    final map = <String, dynamic>{'return_uri': returnUri, 'app_state': appState, 'code_challenge': codeChallenge};
    map['native_client_id'] = nativeClientId;
    return map;
  }
}

/// OIDC 协议模型，浏览器与原生 UI 接入见切片 C。
class OidcStartResponse {
  /// 构造协议载荷。
  const OidcStartResponse({required this.attemptId, required this.expiresIn, this.launchUrl, this.nonce});

  /// 从 JSON 解析。
  factory OidcStartResponse.fromJson(JsonMap json) => OidcStartResponse(
    attemptId: json.reqString('attempt_id'),
    expiresIn: json.reqInt('expires_in'),
    launchUrl: json.optString('launch_url'),
    nonce: json.optString('nonce'),
  );

  /// 对应 `attempt_id` 字段。
  final String attemptId;

  /// 对应 `expires_in` 字段。
  final int expiresIn;

  /// 对应 `launch_url` 字段。
  final String? launchUrl;

  /// 对应 `nonce` 字段。
  final String? nonce;

  /// 序列化为 JSON。
  JsonMap toJson() {
    final map = <String, dynamic>{'attempt_id': attemptId, 'expires_in': expiresIn};
    putIfNotNull(map, 'launch_url', launchUrl);
    putIfNotNull(map, 'nonce', nonce);
    return map;
  }
}

/// OIDC 协议模型，浏览器与原生 UI 接入见切片 C。
class OidcCompleteRequest {
  /// 构造协议载荷。
  const OidcCompleteRequest({required this.code, required this.codeVerifier});

  /// 从 JSON 解析。
  factory OidcCompleteRequest.fromJson(JsonMap json) =>
      OidcCompleteRequest(code: json.reqString('code'), codeVerifier: json.reqString('code_verifier'));

  /// 对应 `code` 字段。
  final String code;

  /// 对应 `code_verifier` 字段。
  final String codeVerifier;

  /// 序列化为 JSON。
  JsonMap toJson() {
    final map = <String, dynamic>{'code': code, 'code_verifier': codeVerifier};
    return map;
  }
}

/// OIDC 协议模型，浏览器与原生 UI 接入见切片 C。
class OidcExchangeRequest {
  /// 构造协议载荷。
  const OidcExchangeRequest({
    required this.attemptId,
    required this.idToken,
    required this.nonce,
    required this.codeVerifier,
    this.authorizationCode,
    this.appleUser,
  });

  /// 从 JSON 解析。
  factory OidcExchangeRequest.fromJson(JsonMap json) => OidcExchangeRequest(
    attemptId: json.reqString('attempt_id'),
    idToken: json.reqString('id_token'),
    nonce: json.reqString('nonce'),
    codeVerifier: json.reqString('code_verifier'),
    authorizationCode: json.optString('authorization_code'),
    appleUser: json.optString('apple_user'),
  );

  /// 对应 `attempt_id` 字段。
  final String attemptId;

  /// 对应 `id_token` 字段。
  final String idToken;

  /// 对应 `nonce` 字段。
  final String nonce;

  /// 对应 `code_verifier` 字段。
  final String codeVerifier;

  /// 对应 `authorization_code` 字段。
  final String? authorizationCode;

  /// Apple 首次授权的姓名资料，不作为身份凭据。
  final String? appleUser;

  /// 序列化为 JSON。
  JsonMap toJson() {
    final map = <String, dynamic>{
      'attempt_id': attemptId,
      'id_token': idToken,
      'nonce': nonce,
      'code_verifier': codeVerifier,
    };
    putIfNotNull(map, 'authorization_code', authorizationCode);
    putIfNotNull(map, 'apple_user', appleUser);
    return map;
  }
}

/// 已关联身份的公开摘要。
class LinkedIdentity {
  const LinkedIdentity({required this.provider, required this.issuer, required this.subject, this.email});
  factory LinkedIdentity.fromJson(JsonMap json) => LinkedIdentity(
    provider: json.reqString('provider'),
    issuer: json.reqString('issuer'),
    subject: json.reqString('subject'),
    email: json.optString('email'),
  );
  final String provider;
  final String issuer;
  final String subject;
  final String? email;
  JsonMap toJson() => {'provider': provider, 'issuer': issuer, 'subject': subject, 'email': email};
}

/// 全局账户身份，不包含工作区角色或缓存范围。
class AccountProfile {
  const AccountProfile({required this.userId, required this.email, required this.displayName});
  factory AccountProfile.fromJson(JsonMap json) => AccountProfile(
    userId: json.reqString('user_id'),
    email: json.reqString('email'),
    displayName: json.reqString('display_name'),
  );
  final String userId;
  final String email;
  final String displayName;
  JsonMap toJson() => {'user_id': userId, 'email': email, 'display_name': displayName};
}

/// 独立账户会话，不能创建工作区 AccountScope。
class AccountSessionResponse {
  const AccountSessionResponse({
    required this.accessToken,
    required this.tokenType,
    required this.expiresIn,
    required this.account,
  });
  factory AccountSessionResponse.fromJson(JsonMap json) => AccountSessionResponse(
    accessToken: json.reqString('access_token'),
    tokenType: json.reqString('token_type'),
    expiresIn: json.reqInt('expires_in'),
    account: json.reqObject('account', AccountProfile.fromJson),
  );
  final String accessToken;
  final String tokenType;
  final int expiresIn;
  final AccountProfile account;
  JsonMap toJson() => {
    'access_token': accessToken,
    'token_type': tokenType,
    'expires_in': expiresIn,
    'account': account.toJson(),
  };
}

/// 显式选择已存在的工作区成员关系。
class WorkspaceSessionRequest {
  const WorkspaceSessionRequest({required this.tenantId});
  factory WorkspaceSessionRequest.fromJson(JsonMap json) =>
      WorkspaceSessionRequest(tenantId: json.reqString('tenant_id'));
  final String tenantId;
  JsonMap toJson() => {'tenant_id': tenantId};
}

/// 零成员账户有界导出，只有公开身份摘要。
class AccountExport {
  const AccountExport({required this.account, required this.identities});
  factory AccountExport.fromJson(JsonMap json) => AccountExport(
    account: json.reqObject('account', AccountProfile.fromJson),
    identities: (json['identities'] as List<dynamic>).map((v) => LinkedIdentity.fromJson(asJsonMap(v))).toList(),
  );
  final AccountProfile account;
  final List<LinkedIdentity> identities;
  JsonMap toJson() => {'account': account.toJson(), 'identities': identities.map((v) => v.toJson()).toList()};
}

/// 第一方 opaque 凭据对，运行时迁移由 S22 负责。
class SessionResponse {
  const SessionResponse({
    required this.accessToken,
    required this.refreshToken,
    required this.tokenType,
    required this.expiresIn,
    required this.sessionId,
    required this.account,
    this.workspace,
  });
  factory SessionResponse.fromJson(JsonMap json) => SessionResponse(
    accessToken: json.reqString('access_token'),
    refreshToken: json.reqString('refresh_token'),
    tokenType: json.reqString('token_type'),
    expiresIn: json.reqInt('expires_in'),
    sessionId: json.reqString('session_id'),
    account: json.reqObject('account', AccountProfile.fromJson),
    workspace: json['workspace'] == null ? null : UserProfile.fromJson(asJsonMap(json['workspace'])),
  );
  final String accessToken, refreshToken, tokenType, sessionId;
  final int expiresIn;
  final AccountProfile account;
  final UserProfile? workspace;
  JsonMap toJson() {
    final JsonMap result = {
      'access_token': accessToken,
      'refresh_token': refreshToken,
      'token_type': tokenType,
      'expires_in': expiresIn,
      'session_id': sessionId,
      'account': account.toJson(),
    };
    putIfNotNull(result, 'workspace', workspace?.toJson());
    return result;
  }

  @override
  String toString() => 'SessionResponse($sessionId)';
}

/// 刷新凭据不得出现在诊断文本。
class SessionRefreshRequest {
  const SessionRefreshRequest({required this.refreshToken});
  factory SessionRefreshRequest.fromJson(JsonMap json) =>
      SessionRefreshRequest(refreshToken: json.reqString('refresh_token'));
  final String refreshToken;
  JsonMap toJson() => {'refresh_token': refreshToken};
  @override
  String toString() => 'SessionRefreshRequest([REDACTED])';
}

/// 安全会话摘要。
class SessionInfo {
  const SessionInfo({
    required this.sessionId,
    required this.provenance,
    required this.authTime,
    required this.expiresAt,
    required this.revoked,
    required this.current,
  });
  factory SessionInfo.fromJson(JsonMap json) => SessionInfo(
    sessionId: json.reqString('session_id'),
    provenance: json.reqString('provenance'),
    authTime: json.reqInt('auth_time'),
    expiresAt: json.reqInt('expires_at'),
    revoked: json['revoked'] as bool,
    current: json['current'] as bool,
  );
  final String sessionId, provenance;
  final int authTime, expiresAt;
  final bool revoked, current;
  JsonMap toJson() => {
    'session_id': sessionId,
    'provenance': provenance,
    'auth_time': authTime,
    'expires_at': expiresAt,
    'revoked': revoked,
    'current': current,
  };
}

/// 已认证账户的工作区发现结果，使用前仍须显式选择。
class MembershipSummary {
  /// 构造工作区摘要。
  const MembershipSummary({required this.tenantId, required this.name, required this.role});

  /// 从 JSON 解析。
  factory MembershipSummary.fromJson(JsonMap json) => MembershipSummary(
    tenantId: json.reqString('tenant_id'),
    name: json.reqString('name'),
    role: json.reqString('role'),
  );

  /// 工作区标识。
  final String tenantId;

  /// 工作区名称。
  final String name;

  /// 当前角色。
  final String role;

  /// 序列化为 JSON。
  JsonMap toJson() => {'tenant_id': tenantId, 'name': name, 'role': role};
}
