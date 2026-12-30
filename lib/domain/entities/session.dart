/// 客户端本地实体（不属于线上协议）：连接会话与用户设置。
library;

import '../../core/json.dart';
import 'feedback.dart';
import 'server.dart';

/// 连接模式涵盖自托管、官方云端与显式演示。
enum ConnectionMode {
  /// 直连自托管 `memoswishd`。
  selfHosted,

  /// 用户显式选择的内置演示。
  demo;

  /// 从持久化字符串解析。
  static ConnectionMode fromName(String? value) =>
      ConnectionMode.values.firstWhere((e) => e.name == value, orElse: () => ConnectionMode.selfHosted);
}

/// 已建立的服务端连接会话。
class Session {
  /// 构造会话。
  Session({
    required this.mode,
    required this.baseUrl,
    required this.serverInfo,
    String? accessToken,
    DateTime? expiresAt,
    UserProfile? user,
    SessionCredential? accountCredentials,
    SessionCredential? workspaceCredentials,
    this.rotationPending = false,
  }) : _accountCredentials = accountCredentials,
       _workspaceCredentials = workspaceCredentials,
       _legacyAccessToken = accessToken,
       _legacyExpiresAt = expiresAt,
       _legacyUser = user;

  /// 从持久化 JSON 解析。
  factory Session.fromJson(JsonMap json) {
    final mode = json['connection_version'] == null && _legacyDemoUrl(json.reqString('base_url'))
        ? ConnectionMode.demo
        : ConnectionMode.fromName(json.optString('mode'));
    final version = json['connection_version'] as int? ?? 1;
    if (version < 1 || version > 3) throw const FormatException('Unsupported session envelope');
    final root = json.optObject('account_credentials', SessionCredential.fromJson);
    final workspace = json.optObject('workspace_credentials', SessionCredential.fromJson);
    if (workspace != null &&
        (root == null ||
            workspace.response.account.userId != root.response.account.userId ||
            workspace.response.sessionId != root.response.sessionId ||
            workspace.response.workspace == null)) {
      throw const FormatException('Credential profile mismatch');
    }
    if (root != null &&
        (version != 3 || mode == ConnectionMode.demo || json['access_token'] != null || json['user'] != null)) {
      throw const FormatException('Ambiguous credential envelope');
    }
    if (root == null && json['rotation_pending'] == true) {
      throw const FormatException('Rotation requires opaque credentials');
    }
    if (root != null && root.response.workspace != null) throw const FormatException('Account root required');
    return Session(
      accountCredentials: root,
      workspaceCredentials: workspace,
      rotationPending: json['rotation_pending'] as bool? ?? false,
      mode: mode,
      baseUrl: mode == ConnectionMode.demo ? '' : json.reqString('base_url'),
      serverInfo: json.reqObject('server_info', ServerInfo.fromJson),
      accessToken: mode == ConnectionMode.demo ? null : json.optString('access_token'),
      expiresAt: mode == ConnectionMode.demo ? null : json.optDateTime('expires_at'),
      user: mode == ConnectionMode.demo ? null : json.optObject('user', UserProfile.fromJson),
    );
  }

  /// 连接模式。
  final ConnectionMode mode;

  /// 服务端 base URL（不带末尾 `/`）。
  final String baseUrl;

  /// 连接时获取的服务端信息。
  final ServerInfo serverInfo;

  /// 访问令牌（单用户模式为 null）。
  final String? _legacyAccessToken;
  String? get accessToken => activeCredentials?.response.accessToken ?? _legacyAccessToken;

  /// 令牌过期时间。
  final DateTime? _legacyExpiresAt;
  DateTime? get expiresAt => activeCredentials?.expiresAt ?? _legacyExpiresAt;

  /// 当前用户（单用户模式可能为 null）。
  final UserProfile? _legacyUser;
  UserProfile? get user => activeCredentials?.response.workspace ?? _legacyUser;

  SessionCredential? _accountCredentials;
  SessionCredential? _workspaceCredentials;
  SessionCredential? get accountCredentials => _accountCredentials;
  SessionCredential? get workspaceCredentials => _workspaceCredentials;
  final bool rotationPending;
  SessionCredential? get activeCredentials => workspaceCredentials ?? accountCredentials;
  bool get isOpaque => accountCredentials != null;
  bool get isAccountOnly => isOpaque && workspaceCredentials == null;

  /// 同一账户、同一工作区的凭据到期续签后就地换上；会话身份不变，打开的页面和正在写的内容都保留。
  void renew(SessionCredential next) {
    final workspace = next.response.workspace;
    final current = workspace == null ? _accountCredentials : _workspaceCredentials;
    if (current == null || !current.sameHolder(next)) throw const FormatException('Rotated profile mismatch');
    if (workspace == null) {
      _accountCredentials = next;
    } else {
      _workspaceCredentials = next;
    }
  }

  Session withCredentials({
    SessionCredential? root,
    SessionCredential? workspace,
    bool pending = false,
    bool accountOnly = false,
  }) => Session(
    mode: mode,
    baseUrl: baseUrl,
    serverInfo: serverInfo,
    accountCredentials: root ?? accountCredentials,
    workspaceCredentials: accountOnly ? null : workspace ?? workspaceCredentials,
    rotationPending: pending,
  );

  /// 服务器升级后沿用同一登录，只换成最近读到的服务器信息。
  Session withServerInfo(ServerInfo info) => Session(
    mode: mode,
    baseUrl: baseUrl,
    serverInfo: info,
    accessToken: accessToken,
    expiresAt: expiresAt,
    user: user,
    accountCredentials: accountCredentials,
    workspaceCredentials: workspaceCredentials,
    rotationPending: rotationPending,
  );

  /// 令牌是否已过期。
  bool isExpired(DateTime nowUtc) => expiresAt != null && !nowUtc.isBefore(expiresAt!);

  /// 请求时需要携带的认证头。
  Map<String, String> get authHeaders => accessToken == null ? const {} : {'Authorization': 'Bearer $accessToken'};

  /// 序列化为持久化 JSON。
  JsonMap toJson() {
    final map = <String, dynamic>{
      'connection_version': 3,
      'mode': mode.name,
      'base_url': baseUrl,
      'server_info': serverInfo.toJson(),
    };
    putIfNotNull(map, 'account_credentials', accountCredentials?.toJson());
    putIfNotNull(map, 'workspace_credentials', workspaceCredentials?.toJson());
    map['rotation_pending'] = rotationPending;
    if (isOpaque) return map;
    putIfNotNull(map, 'access_token', accessToken);
    putIfNotNull(map, 'expires_at', expiresAt == null ? null : formatRfc3339(expiresAt!));
    putIfNotNull(map, 'user', user?.toJson());
    return map;
  }
}

/// 凭据对及绝对 access 到期时间作为一个不可拆分单元保存。
class SessionCredential {
  const SessionCredential(this.response, this.expiresAt);
  factory SessionCredential.issue(SessionResponse response, DateTime now) {
    if (response.accessToken.isEmpty ||
        response.refreshToken.isEmpty ||
        response.sessionId.isEmpty ||
        response.account.userId.isEmpty ||
        response.tokenType.toLowerCase() != 'bearer' ||
        response.expiresIn <= 0 ||
        (response.workspace != null &&
            (response.workspace!.userId != response.account.userId || response.workspace!.tenantId.isEmpty))) {
      throw const FormatException('Invalid credential response');
    }
    return SessionCredential(response, now.add(Duration(seconds: response.expiresIn)));
  }
  factory SessionCredential.fromJson(JsonMap json) {
    final response = SessionResponse.fromJson(json.reqObject('response', (v) => v));
    SessionCredential.issue(response, DateTime.utc(2000));
    return SessionCredential(
      response,
      json.optDateTime('expires_at') ?? (throw const FormatException('Missing credential expiry')),
    );
  }
  final SessionResponse response;
  final DateTime expiresAt;
  bool expired(DateTime now) => !now.isBefore(expiresAt);

  /// 剩余时间不足一成时该换新，最多提前一分钟。
  bool nearExpiry(DateTime now) => expired(now.add(Duration(seconds: (response.expiresIn ~/ 10).clamp(0, 60))));

  /// 是否属于同一登录、同一账户和同一工作区。
  bool sameHolder(SessionCredential other) =>
      response.account.userId == other.response.account.userId &&
      response.sessionId == other.response.sessionId &&
      response.workspace?.tenantId == other.response.workspace?.tenantId;
  JsonMap toJson() => {'response': response.toJson(), 'expires_at': formatRfc3339(expiresAt)};
  @override
  String toString() => 'SessionCredential([REDACTED])';
}

bool _legacyDemoUrl(String url) =>
    url.isEmpty || url == 'http://demo' || url.startsWith('demo://') || url.startsWith('offline://');

/// 用户偏好设置。
class AppSettings {
  /// 构造设置。
  const AppSettings({
    this.muted = false,
    this.bgmVolume = 1.0,
    this.showDebugHud = false,
    this.locale = 'system',
    this.listenMode = false,
    this.speechRate = 1.0,
    this.reviewsPerDay,
    this.studyGuideSeen = false,
    this.reviewPaceAskedAt,
    this.newPaceAsked = false,
    this.practiceLanguages = const {},
  });

  /// 从持久化 JSON 解析。
  factory AppSettings.fromJson(JsonMap json) => AppSettings(
    muted: json.boolOr('muted', false),
    bgmVolume: (json.optDouble('bgm_volume') ?? 1.0).clamp(0.0, 1.0),
    showDebugHud: json.boolOr('show_debug_hud', false),
    locale: switch (json['interface_language']) {
      'zh' => 'zh',
      'en' => 'en',
      'system' => 'system',
      null => _legacyInterfaceLanguage(json['locale']),
      _ => 'system',
    },
    listenMode: json.boolOr('listen_mode', false),
    speechRate: (json.optDouble('speech_rate') ?? 1.0).clamp(0.5, 2.0),
    reviewsPerDay: switch (json['reviews_per_day']) {
      final int count when count >= 1 && count <= 1000 => count,
      _ => null,
    },
    studyGuideSeen: json.boolOr('study_guide_seen', false),
    reviewPaceAskedAt: switch (json['review_pace_asked_at']) {
      final String at => DateTime.tryParse(at),
      _ => null,
    },
    newPaceAsked: json.boolOr('new_pace_asked', false),
    practiceLanguages: switch (json['practice_languages']) {
      final Map<Object?, Object?> chosen => {
        for (final MapEntry(:key, :value) in chosen.entries)
          if (key is String && value is String) key: value,
      },
      _ => const {},
    },
  );

  // 保留旧安装实际显示的语言，也接受旧区域标签的下划线写法。
  static final _legacyLanguageTag = RegExp(
    r'^(zh|en)(?:-[a-z]{3}){0,3}(?:-[a-z]{4})?(?:-[a-z]{2}|-[0-9]{3})?'
    r'(?:-(?:[a-z0-9]{5,8}|[0-9][a-z0-9]{3}))*'
    r'(?:-[0-9a-wy-z](?:-[a-z0-9]{2,8})+)*(?:-x(?:-[a-z0-9]{1,8})+)?$',
  );

  static String _legacyInterfaceLanguage(Object? value) {
    if (value is! String) return 'system';
    final tag = value.toLowerCase().replaceAll('_', '-');
    // 旧英式标签是注册表保留的例外。
    if (tag == 'en-gb-oed') return 'en';
    return _legacyLanguageTag.firstMatch(tag)?.group(1) ?? 'system';
  }

  /// 是否静音（同时静音 BGM 与 TTS）。
  final bool muted;

  /// BGM 用户音量系数 0~1（与卡片 base_volume 相乘）。
  final double bgmVolume;

  /// 是否在信息流顶部显示实时调试 HUD。
  final bool showDebugHud;

  /// 界面语言偏好（`'system'`、`'zh'` 或 `'en'`）。
  final String locale;
  final bool listenMode;
  final double speechRate;

  /// 每天最多复习的到期卡片数；空表示不分天。只影响本机取卡，不改变任何卡片的时间表。
  final int? reviewsPerDay;

  /// 第一次学习时的操作说明已经看过。
  final bool studyGuideSeen;

  /// 上次提议把积压的复习分到几天、或本人选定节奏的时间。
  final DateTime? reviewPaceAskedAt;

  /// 已经问过每天学多少新卡。
  final bool newPaceAsked;

  /// 学习者为卡组指定的外语，听写和跟读用；键是卡组编号，没有指定的按卡片上的标记。
  final Map<String, String> practiceLanguages;

  /// 复制并修改；[clearReviewsPerDay] 取消每天的复习上限。
  AppSettings copyWith({
    bool? muted,
    double? bgmVolume,
    bool? showDebugHud,
    String? locale,
    bool? listenMode,
    double? speechRate,
    int? reviewsPerDay,
    bool clearReviewsPerDay = false,
    bool? studyGuideSeen,
    DateTime? reviewPaceAskedAt,
    bool? newPaceAsked,
    Map<String, String>? practiceLanguages,
  }) => AppSettings(
    muted: muted ?? this.muted,
    bgmVolume: bgmVolume ?? this.bgmVolume,
    showDebugHud: showDebugHud ?? this.showDebugHud,
    locale: locale ?? this.locale,
    listenMode: listenMode ?? this.listenMode,
    speechRate: speechRate ?? this.speechRate,
    reviewsPerDay: clearReviewsPerDay ? null : reviewsPerDay ?? this.reviewsPerDay,
    studyGuideSeen: studyGuideSeen ?? this.studyGuideSeen,
    reviewPaceAskedAt: reviewPaceAskedAt ?? this.reviewPaceAskedAt,
    newPaceAsked: newPaceAsked ?? this.newPaceAsked,
    practiceLanguages: practiceLanguages ?? this.practiceLanguages,
  );

  /// 序列化为持久化 JSON。
  JsonMap toJson() => {
    'muted': muted,
    'bgm_volume': bgmVolume,
    'show_debug_hud': showDebugHud,
    'interface_language': locale,
    'listen_mode': listenMode,
    'speech_rate': speechRate,
    if (reviewsPerDay != null) 'reviews_per_day': reviewsPerDay,
    if (studyGuideSeen) 'study_guide_seen': true,
    if (reviewPaceAskedAt != null) 'review_pace_asked_at': reviewPaceAskedAt!.toUtc().toIso8601String(),
    if (newPaceAsked) 'new_pace_asked': true,
    if (practiceLanguages.isNotEmpty) 'practice_languages': practiceLanguages,
  };
}

/// 本地持久化队列中的待上报埋点（附带所属刷流会话）。
class QueuedFeedback {
  /// 构造待上报项。
  const QueuedFeedback({required this.sessionId, required this.event});

  /// 从持久化 JSON 解析。
  factory QueuedFeedback.fromJson(JsonMap json) => QueuedFeedback(
    sessionId: json.reqString('session_id'),
    event: json.reqObject('event', ImplicitFeedback.fromJson),
  );

  /// 刷流会话 ID。
  final String sessionId;

  /// 埋点事件。
  final ImplicitFeedback event;

  /// 事件 ID。
  String get eventId => event.eventId;

  /// 序列化为持久化 JSON。
  JsonMap toJson() => {'session_id': sessionId, 'event': event.toJson()};
}
