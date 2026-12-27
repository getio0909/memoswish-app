/// 发现服务器的账户与隐私策略，管理登录、注册和连接。
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/clock.dart';
import '../../core/config.dart';
import '../../core/errors.dart';
import '../../core/logging.dart';
import '../../data/api/api_repositories.dart';
import '../../data/api/memoswish_api.dart';
import '../../domain/domain.dart';
import '../../engine/auth/session_bootstrap.dart';
import '../l10n/app_localizations_en.dart';
import '../privacy/privacy_controller.dart';
import '../providers.dart';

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

final publicServerUrlProvider = Provider<String?>((ref) => parsePublicServerUrl(AppConfig.defaultServerUrl));

/// 连接页状态。
enum ConnectIssue { privacyUnavailable, registrationPolicyChanged, socialError }

class ConnectState {
  /// 构造。
  const ConnectState({
    this.busy = false,
    this.isRegister = false,
    this.error,
    this.pendingInfo,
    this.pendingBaseUrl,
    this.privacyPolicy,
  });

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
  bool get needsLogin => pendingInfo?.requiresLogin == true;

  /// 当前服务器是否开放自助注册。
  bool get canRegister => pendingInfo?.registrationOpen ?? false;
  bool get policyReady => pendingInfo != null && (!supportsPrivacy(pendingInfo!) || privacyPolicy != null);

  /// 复制并修改。
  ConnectState copyWith({
    bool? busy,
    bool? isRegister,
    Object? error,
    bool clearError = false,
    ServerInfo? pendingInfo,
    String? pendingBaseUrl,
    bool clearPending = false,
    bool clearPolicy = false,
    PrivacyPolicy? privacyPolicy,
  }) => ConnectState(
    busy: busy ?? this.busy,
    isRegister: isRegister ?? this.isRegister,
    error: clearError ? null : (error ?? this.error),
    pendingInfo: clearPending ? null : (pendingInfo ?? this.pendingInfo),
    pendingBaseUrl: clearPending ? null : (pendingBaseUrl ?? this.pendingBaseUrl),
    privacyPolicy: clearPending || clearPolicy ? null : (privacyPolicy ?? this.privacyPolicy),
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

  /// [register] 为 true 时，若公共服务器开放注册则直接显示注册表单。
  Future<void> discoverPublicServer({bool register = false}) async {
    final url = ref.read(publicServerUrlProvider);
    if (url == null) return;
    final operation = ++_operation;
    state = state.copyWith(busy: true, clearPending: true, clearError: true, isRegister: false);
    try {
      final info = await ref.read(authRepositoryProvider).fetchServerInfo(url);
      if (!ref.mounted || operation != _operation) return;
      if (!info.requiresLogin) {
        state = state.copyWith(error: const IncompatibleServerException('Public server requires account sign-in'));
        return;
      }
      state = state.copyWith(pendingInfo: info, pendingBaseUrl: url, isRegister: register && info.registrationOpen);
      final policy = await _policy(url, info);
      if (!ref.mounted || operation != _operation) return;
      state = state.copyWith(pendingInfo: info, pendingBaseUrl: url, privacyPolicy: policy);
    } catch (error) {
      if (ref.mounted && operation == _operation) {
        state = state.copyWith(error: state.pendingInfo == null ? error : ConnectIssue.privacyUnavailable);
      }
    } finally {
      if (ref.mounted && operation == _operation) state = state.copyWith(busy: false);
    }
  }

  Future<void> loginWithProvider(String provider) async {
    if (state.busy || !state.policyReady || !(state.pendingInfo?.oidcProviders.any((p) => p.id == provider) ?? false)) {
      return;
    }
    final operation = ++_operation;
    final info = state.pendingInfo!;
    final baseUrl = state.pendingBaseUrl!;
    state = state.copyWith(busy: true, clearError: true);
    try {
      final api = _factory(baseUrl);
      if (info.opaqueSessions) {
        try {
          final result = await ref.read(socialLoginProvider).runSession(api, provider);
          await _installOpaque(result, baseUrl, info, operation);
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
              mode: ConnectionMode.selfHosted,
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
    _factory = ref.read(apiFactoryProvider);
    _clock = ref.read(clockProvider);
    // 先完成恢复校验，再读取错误；不兼容会话不会暴露给 API providers。
    ref.read(sessionProvider);
    final error = ref.watch(sessionNoticeProvider) ?? ref.read(sessionProvider.notifier).restorationError;
    return ConnectState(error: error);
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
    state = const ConnectState();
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

  /// 登录失效后回到上次的服务器；找到登录表单时保留失效的说明。
  Future<void> signInAgain(String baseUrl) async {
    final reason = state.error;
    if (reason == null) return;
    await (baseUrl == ref.read(publicServerUrlProvider) ? discoverPublicServer() : probe(baseUrl));
    if (ref.mounted && state.needsLogin && state.error == null) state = state.copyWith(error: reason);
  }

  /// 单用户政策展示后开始学习，不写入通知、条款、年龄或用途授权。
  Future<void> startLearning() async {
    final info = state.pendingInfo;
    final baseUrl = state.pendingBaseUrl;
    if (state.busy || info == null || info.requiresLogin || baseUrl == null || !state.policyReady) {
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

  /// 登录多租户服务器。
  Future<void> login(String email, String password) async {
    if (state.busy || !state.policyReady) return;
    final baseUrl = state.pendingBaseUrl;
    if (baseUrl == null || baseUrl.isEmpty) return;
    final operation = ++_operation;
    final info = state.pendingInfo!;
    state = state.copyWith(busy: true, clearError: true);
    try {
      final auth = ref.read(authRepositoryProvider);
      if (!ref.mounted || operation != _operation) return;
      final request = LoginRequest(email: email.trim(), password: password);
      if (info.opaqueSessions) {
        final api = _factory(baseUrl);
        try {
          await _installOpaque(await api.loginSession(request), baseUrl, info, operation);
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
              mode: ConnectionMode.selfHosted,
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

  Future<void> _installOpaque(SessionResponse response, String baseUrl, ServerInfo info, int operation) async {
    final root = SessionCredential.issue(response, _clock.nowUtc());
    if (response.workspace != null) throw StateError('Account-root response required');
    final session = Session(
      mode: ConnectionMode.selfHosted,
      baseUrl: baseUrl,
      serverInfo: info,
      accountCredentials: root,
    );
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

  /// 在多租户服务器上自助注册新账号并登录。
  Future<void> register({
    required String email,
    required String password,
    required String displayName,
    String? tenantName,
    RegistrationConsent? consent,
  }) async {
    if (state.busy || !state.policyReady || !state.canRegister) return;
    final policy = state.privacyPolicy;
    if (policy != null &&
        policy.hosted &&
        (consent == null ||
            consent.noticeVersion != policy.noticeVersion ||
            consent.termsVersion != policy.termsVersion ||
            !policy.allowedRegions.contains(consent.adultRegion))) {
      return;
    }
    final baseUrl = state.pendingBaseUrl;
    if (baseUrl == null || baseUrl.isEmpty) return;
    final operation = ++_operation;
    final info = state.pendingInfo!;
    state = state.copyWith(busy: true, clearError: true);
    try {
      final auth = ref.read(authRepositoryProvider);
      if (!ref.mounted || operation != _operation) return;
      final trimmedTenant = tenantName?.trim();
      final request = RegisterRequest(
        email: email.trim(),
        password: password,
        displayName: displayName.trim(),
        tenantName: trimmedTenant != null && trimmedTenant.isNotEmpty ? trimmedTenant : null,
        consent: policy?.hosted == true ? consent : null,
      );
      if (info.opaqueSessions) {
        final api = _factory(baseUrl);
        try {
          await _installOpaque(await api.registerSession(request), baseUrl, info, operation);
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
              mode: ConnectionMode.selfHosted,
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
      if (e case ApiException(code: 'registration_policy_required')) {
        state = state.copyWith(clearPolicy: true);
        try {
          final policy = await _policy(baseUrl, info);
          if (ref.mounted && operation == _operation) {
            state = state.copyWith(privacyPolicy: policy, error: ConnectIssue.registrationPolicyChanged);
          }
        } catch (_) {
          if (ref.mounted && operation == _operation) {
            state = state.copyWith(error: ConnectIssue.privacyUnavailable);
          }
        }
      } else {
        _log.warning('Registration failed for $baseUrl', e, st);
        state = state.copyWith(error: e);
      }
    } finally {
      if (ref.mounted && operation == _operation) state = state.copyWith(busy: false);
    }
  }
}
