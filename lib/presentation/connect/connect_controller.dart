/// 发现服务器的账户与隐私策略，管理登录、注册和连接。
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/clock.dart';
import '../../core/config.dart';
import '../../core/edition.dart';
import '../../core/errors.dart';
import '../../core/logging.dart';
import '../../data/api/api_repositories.dart';
import '../../data/api/memoswish_api.dart';
import '../../domain/domain.dart';
import '../../engine/auth/session_bootstrap.dart';
import '../l10n/app_localizations_en.dart';
import '../privacy/privacy_controller.dart';
import '../providers.dart';

/// 官方地址由发行配置提供，是否支持云入口独立由 edition 决定。
final officialCloudUrlProvider = Provider<String>((ref) => AppConfig.cloudUrl);

/// 编译参数必须显式指定 HTTPS；无效值只保留自托管入口。
String? parsePublicServerUrl(String value) {
  final input = value.trim();
  try {
    final uri = Uri.parse(input);
    if (uri.scheme != 'https' ||
        !uri.hasAuthority ||
        uri.host.isEmpty ||
        uri.authority.contains('@') ||
        uri.host.contains('%') ||
        RegExp(r'\s').hasMatch(input) ||
        uri.port < 1 ||
        uri.port > 65535) {
      return null;
    }
    return normalizeBaseUrl(input);
  } on FormatException {
    return null;
  }
}

final publicServerUrlProvider = Provider<String?>(
  (ref) => ref.watch(editionProvider).name == EditionConfiguration.community.name
      ? parsePublicServerUrl(AppConfig.defaultServerUrl)
      : null,
);

/// 连接页状态。
enum ConnectIssue { privacyUnavailable, socialError, cloudUnavailable }

class ConnectState {
  /// 构造。
  const ConnectState({
    this.mode = ConnectionMode.selfHosted,
    this.busy = false,
    this.isRegister = false,
    this.error,
    this.pendingInfo,
    this.pendingBaseUrl,
    this.privacyPolicy,
  });

  /// 当前模式。
  final ConnectionMode mode;

  /// 是否请求中。
  final bool busy;

  /// 是否处于注册模式。
  final bool isRegister;

  /// 原始错误或类型化提示，在页面展示时翻译。
  final Object? error;

  /// 已发现的服务器信息，供政策展示及后续连接使用。
  final ServerInfo? pendingInfo;

  /// 待连接的服务器地址。
  final String? pendingBaseUrl;

  final PrivacyPolicy? privacyPolicy;

  /// 是否处于“登录 / 注册”步骤。
  bool get needsLogin => mode == ConnectionMode.cloud || pendingInfo?.requiresLogin == true;

  /// 当前服务器是否开放自助注册。
  bool get canRegister => privacyPolicy?.hosted != true && (pendingInfo?.registrationOpen ?? false);
  bool get policyReady => pendingInfo != null && (!supportsPrivacy(pendingInfo!) || privacyPolicy != null);

  /// 复制并修改。
  ConnectState copyWith({
    ConnectionMode? mode,
    bool? busy,
    bool? isRegister,
    Object? error,
    bool clearError = false,
    ServerInfo? pendingInfo,
    String? pendingBaseUrl,
    bool clearPending = false,
    PrivacyPolicy? privacyPolicy,
  }) => ConnectState(
    mode: mode ?? this.mode,
    busy: busy ?? this.busy,
    isRegister: isRegister ?? this.isRegister,
    error: clearError ? null : (error ?? this.error),
    pendingInfo: clearPending ? null : (pendingInfo ?? this.pendingInfo),
    pendingBaseUrl: clearPending ? null : (pendingBaseUrl ?? this.pendingBaseUrl),
    privacyPolicy: clearPending ? null : (privacyPolicy ?? this.privacyPolicy),
  );
}

/// 连接页控制器 Provider。
final connectControllerProvider = NotifierProvider<ConnectController, ConnectState>(ConnectController.new);

/// 连接页控制器。
class ConnectController extends Notifier<ConnectState> {
  static const _log = Logger('connect');
  int _operation = 0;
  late MemoswishApiFactory _factory;
  late Clock _clock;

  Future<PrivacyPolicy?> _policy(String url, ServerInfo info) async {
    if (!supportsPrivacy(info)) return null;
    final api = _factory(url);
    try {
      return await api.privacyPolicy();
    } finally {
      api.close();
    }
  }

  bool _allowCloud() {
    if (ref.read(editionProvider).officialCloud) return true;
    _operation++;
    state = const ConnectState(error: ConnectIssue.cloudUnavailable);
    return false;
  }

  Future<void> discoverCloud() async {
    if (!_allowCloud()) return;
    if (ref.read(officialCloudUrlProvider).isEmpty) {
      state = state.copyWith(error: ConnectIssue.cloudUnavailable, clearPending: true);
      return;
    }
    await _discoverAccountServer(ref.read(officialCloudUrlProvider));
  }

  Future<void> discoverPublicServer() async {
    final url = ref.read(publicServerUrlProvider);
    if (url != null) await _discoverAccountServer(url, requireAccounts: true);
  }

  Future<void> _discoverAccountServer(String address, {bool requireAccounts = false}) async {
    final operation = ++_operation;
    state = state.copyWith(busy: true, clearPending: true, clearError: true, isRegister: false);
    try {
      final url = normalizeBaseUrl(address);
      final info = await ref.read(authRepositoryProvider).fetchServerInfo(url);
      if (!ref.mounted || operation != _operation) return;
      if (requireAccounts && !info.requiresLogin) {
        state = state.copyWith(error: const IncompatibleServerException('Public server requires account sign-in'));
        return;
      }
      state = state.copyWith(pendingInfo: info, pendingBaseUrl: url);
      final policy = await _policy(url, info);
      if (!ref.mounted || operation != _operation) return;
      state = state.copyWith(pendingInfo: info, pendingBaseUrl: url, privacyPolicy: policy);
    } catch (error) {
      if (ref.mounted && operation == _operation) {
        state = state.copyWith(
          error: requireAccounts && state.pendingInfo == null ? error : ConnectIssue.privacyUnavailable,
        );
      }
    } finally {
      if (ref.mounted && operation == _operation) state = state.copyWith(busy: false);
    }
  }

  Future<void> loginWithProvider(String provider) async {
    if (state.mode == ConnectionMode.cloud && !_allowCloud()) return;
    if (state.busy || !state.policyReady || !(state.pendingInfo?.oidcProviders.any((p) => p.id == provider) ?? false)) {
      return;
    }
    final operation = ++_operation;
    final mode = state.mode;
    final info = state.pendingInfo!;
    final baseUrl = state.pendingBaseUrl!;
    state = state.copyWith(busy: true, clearError: true);
    try {
      final api = _factory(baseUrl);
      if (info.opaqueSessions) {
        try {
          final result = await ref.read(socialLoginProvider).runSession(api, provider);
          await _installOpaque(result, mode, baseUrl, info, operation);
        } finally {
          api.close();
        }
        return;
      }
      if (!legacySessionAllowed(_clock.nowUtc())) {
        api.close();
        throw const LegacyServerException('Legacy server requires an upgrade');
      }
      final AuthResponse result;
      try {
        result = await ref.read(socialLoginProvider).run(api, provider);
      } finally {
        api.close();
      }
      if (!ref.mounted || operation != _operation) return;
      await ref
          .read(sessionProvider.notifier)
          .connect(
            Session(
              mode: mode,
              baseUrl: baseUrl,
              serverInfo: info,
              accessToken: result.accessToken,
              user: result.user,
              expiresAt: _clock.nowUtc().add(Duration(seconds: result.expiresIn)),
            ),
            stillValid: () => ref.mounted && operation == _operation,
          );
    } catch (error) {
      if (ref.mounted && operation == _operation) {
        state = state.copyWith(
          busy: false,
          error: error is CredentialTransportException ? error : ConnectIssue.socialError,
        );
      }
    } finally {
      if (ref.mounted && operation == _operation) state = state.copyWith(busy: false);
    }
  }

  @override
  ConnectState build() {
    _operation++;
    ref.watch(editionProvider);
    ref.watch(officialCloudUrlProvider);
    _factory = ref.read(apiFactoryProvider);
    _clock = ref.read(clockProvider);
    // 先完成恢复校验，再读取错误；不兼容会话不会暴露给 API providers。
    ref.read(sessionProvider);
    final error = ref.watch(sessionNoticeProvider) ?? ref.read(sessionProvider.notifier).restorationError;
    return ConnectState(error: error);
  }

  /// 切换模式。
  void setMode(ConnectionMode mode) {
    if (mode == ConnectionMode.cloud && !_allowCloud()) return;
    _operation++;
    ref.read(socialLoginProvider).cancel();
    state = ConnectState(mode: mode);
    if (mode == ConnectionMode.cloud && ref.read(officialCloudUrlProvider).isNotEmpty) discoverCloud();
  }

  /// 切换登录 / 注册模式。
  void toggleRegister([bool? value]) =>
      state = state.copyWith(isRegister: value ?? !state.isRegister, clearError: true);

  /// 取消当前登录并保留已发现的提供者。
  void cancelLogin() {
    _operation++;
    ref.read(socialLoginProvider).cancel();
    state = state.copyWith(busy: false, clearError: true);
  }

  /// 返回服务器地址输入。
  void reset() {
    _operation++;
    ref.read(socialLoginProvider).cancel();
    state = ConnectState(mode: state.mode);
  }

  /// 演示模式只能由此明确操作进入并持久化。
  Future<void> selectDemo() async {
    final operation = ++_operation;
    ref.read(socialLoginProvider).cancel();
    state = state.copyWith(busy: true, clearError: true);
    try {
      await ref
          .read(sessionProvider.notifier)
          .connect(
            Session(
              mode: ConnectionMode.demo,
              baseUrl: '',
              serverInfo: ServerInfo(
                name: '${AppLocalizationsEn().brand} Demo',
                version: 'local',
                protocolVersion: '2.1.0',
                mode: DeploymentMode.singleUser,
                registrationOpen: false,
                features: [],
                ttsEngines: [],
              ),
            ),
            stillValid: () => ref.mounted && operation == _operation,
          );
    } catch (error) {
      if (ref.mounted && operation == _operation) {
        state = state.copyWith(error: error);
      }
    } finally {
      if (ref.mounted && operation == _operation) {
        state = state.copyWith(busy: false);
      }
    }
  }

  /// 自托管先展示已发现的政策；旧版单用户服务器沿用直接连接。
  Future<void> probe(String rawUrl) async {
    final operation = ++_operation;
    ref.read(socialLoginProvider).cancel();
    state = state.copyWith(busy: true, clearError: true, clearPending: true);
    try {
      final baseUrl = normalizeBaseUrl(rawUrl);
      final info = await ref.read(authRepositoryProvider).fetchServerInfo(baseUrl);
      if (!ref.mounted || operation != _operation) return;
      if (info.requiresLogin) state = state.copyWith(pendingInfo: info, pendingBaseUrl: baseUrl);
      final policy = await _policy(baseUrl, info);
      if (!ref.mounted || operation != _operation) return;
      await ref.read(sessionStoreProvider).saveLastServerUrl(baseUrl);
      if (!ref.mounted || operation != _operation) return;
      if (!info.requiresLogin && policy == null) {
        await ref
            .read(sessionProvider.notifier)
            .connect(
              Session(mode: ConnectionMode.selfHosted, baseUrl: baseUrl, serverInfo: info),
              stillValid: () => ref.mounted && operation == _operation,
            );
        return;
      }
      state = state.copyWith(
        busy: false,
        pendingInfo: info,
        pendingBaseUrl: baseUrl,
        privacyPolicy: policy,
        isRegister: false,
      );
    } catch (e, st) {
      if (!ref.mounted || operation != _operation) return;
      _log.warning('Server probe failed', e, st);
      state = state.copyWith(busy: false, error: e);
    } finally {
      if (ref.mounted && operation == _operation) state = state.copyWith(busy: false);
    }
  }

  /// 单用户政策展示后开始学习，不写入通知、条款、年龄或用途授权。
  Future<void> startLearning() async {
    final info = state.pendingInfo;
    final baseUrl = state.pendingBaseUrl;
    if (state.busy ||
        state.mode != ConnectionMode.selfHosted ||
        info == null ||
        info.requiresLogin ||
        baseUrl == null ||
        !state.policyReady) {
      return;
    }
    final operation = ++_operation;
    state = state.copyWith(busy: true, clearError: true);
    try {
      await ref
          .read(sessionProvider.notifier)
          .connect(
            Session(mode: ConnectionMode.selfHosted, baseUrl: baseUrl, serverInfo: info),
            stillValid: () => ref.mounted && operation == _operation,
          );
    } catch (error) {
      if (ref.mounted && operation == _operation) {
        state = state.copyWith(error: error);
      }
    } finally {
      if (ref.mounted && operation == _operation) state = state.copyWith(busy: false);
    }
  }

  /// 登录（多租户自托管或官方云端）。
  Future<void> login(String email, String password) async {
    if (state.mode == ConnectionMode.cloud && !_allowCloud()) return;
    if (state.busy || !state.policyReady) return;
    final operation = ++_operation;
    final mode = state.mode;
    final baseUrl = state.pendingBaseUrl;
    if (baseUrl == null || baseUrl.isEmpty) {
      state = state.copyWith(error: ConnectIssue.cloudUnavailable);
      return;
    }
    state = state.copyWith(busy: true, clearError: true);
    try {
      final auth = ref.read(authRepositoryProvider);
      final info = state.pendingInfo ?? await auth.fetchServerInfo(baseUrl);
      if (!ref.mounted || operation != _operation) return;
      final request = LoginRequest(email: email.trim(), password: password);
      if (info.opaqueSessions) {
        final api = _factory(baseUrl);
        try {
          await _installOpaque(await api.loginSession(request), mode, baseUrl, info, operation);
        } finally {
          api.close();
        }
        return;
      }
      if (!legacySessionAllowed(_clock.nowUtc())) {
        throw const LegacyServerException('Legacy server requires an upgrade');
      }
      final res = await auth.login(baseUrl, request);
      if (!ref.mounted || operation != _operation) return;
      final now = _clock.nowUtc();
      await ref
          .read(sessionProvider.notifier)
          .connect(
            Session(
              mode: mode,
              baseUrl: baseUrl,
              serverInfo: info,
              accessToken: res.accessToken,
              expiresAt: now.add(Duration(seconds: res.expiresIn)),
              user: res.user,
            ),
            stillValid: () => ref.mounted && operation == _operation,
          );
    } catch (e, st) {
      if (!ref.mounted || operation != _operation) return;
      _log.warning('Login failed for $baseUrl', e, st);
      state = state.copyWith(busy: false, error: e);
    } finally {
      if (ref.mounted && operation == _operation) state = state.copyWith(busy: false);
    }
  }

  Future<void> _installOpaque(
    SessionResponse response,
    ConnectionMode mode,
    String baseUrl,
    ServerInfo info,
    int operation,
  ) async {
    final root = SessionCredential.issue(response, _clock.nowUtc());
    if (response.workspace != null) throw StateError('Account-root response required');
    final session = Session(mode: mode, baseUrl: baseUrl, serverInfo: info, accountCredentials: root);
    if (!ref.mounted || operation != _operation) {
      final api = _factory(baseUrl, accessToken: response.accessToken);
      try {
        await api.revokeSession();
      } finally {
        api.close();
      }
      return;
    }
    // 交接后的安装、取消和注销由唯一会话所有者处理，避免重复撤销抢先失效根授权。
    await ref.read(sessionProvider.notifier).connect(session, stillValid: () => ref.mounted && operation == _operation);
  }

  /// 自助注册新账号并登录（多租户自托管或官方云端）。
  Future<void> register({
    required String email,
    required String password,
    required String displayName,
    String? tenantName,
  }) async {
    if (state.mode == ConnectionMode.cloud && !_allowCloud()) return;
    if (state.busy || !state.policyReady || !state.canRegister) return;
    final operation = ++_operation;
    final mode = state.mode;
    final baseUrl = state.pendingBaseUrl;
    if (baseUrl == null || baseUrl.isEmpty) {
      state = state.copyWith(error: ConnectIssue.cloudUnavailable);
      return;
    }
    state = state.copyWith(busy: true, clearError: true);
    try {
      final auth = ref.read(authRepositoryProvider);
      final info = state.pendingInfo ?? await auth.fetchServerInfo(baseUrl);
      if (!ref.mounted || operation != _operation) return;
      final trimmedTenant = tenantName?.trim();
      final request = RegisterRequest(
        email: email.trim(),
        password: password,
        displayName: displayName.trim(),
        tenantName: trimmedTenant != null && trimmedTenant.isNotEmpty ? trimmedTenant : null,
      );
      if (info.opaqueSessions) {
        final api = _factory(baseUrl);
        try {
          await _installOpaque(await api.registerSession(request), mode, baseUrl, info, operation);
        } finally {
          api.close();
        }
        return;
      }
      if (!legacySessionAllowed(_clock.nowUtc())) {
        throw const LegacyServerException('Legacy server requires an upgrade');
      }
      final res = await auth.register(baseUrl, request);
      if (!ref.mounted || operation != _operation) return;
      final now = _clock.nowUtc();
      await ref
          .read(sessionProvider.notifier)
          .connect(
            Session(
              mode: mode,
              baseUrl: baseUrl,
              serverInfo: info,
              accessToken: res.accessToken,
              expiresAt: now.add(Duration(seconds: res.expiresIn)),
              user: res.user,
            ),
            stillValid: () => ref.mounted && operation == _operation,
          );
    } catch (e, st) {
      if (!ref.mounted || operation != _operation) return;
      _log.warning('Registration failed for $baseUrl', e, st);
      state = state.copyWith(busy: false, error: e);
    } finally {
      if (ref.mounted && operation == _operation) state = state.copyWith(busy: false);
    }
  }
}
