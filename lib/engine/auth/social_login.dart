import '../../core/clock.dart';
import '../../core/errors.dart';
import '../../domain/entities/account_scope.dart';
import '../../domain/entities/server.dart';
import '../../domain/ports/social_login.dart';

/// 取消和验证失败只提供安全的本地错误，不包含回调或凭据。
class SocialLoginException implements Exception {
  const SocialLoginException();
  @override
  String toString() => 'Social login cancelled or invalid';
}

/// 一次只接收一个浏览器结果；所有异步边界均校验事务世代。
class SocialLogin {
  SocialLogin({required this.browser, required this.secrets, required this.clock, this.callbackUri = returnUri});
  static const returnUri = 'com.memoswish.app:/auth/callback';
  final String callbackUri;
  final AuthBrowser browser;
  final LoginSecretSource secrets;
  final Clock clock;
  int _generation = 0;
  bool _busy = false;

  void cancel() {
    _generation++;
  }

  Future<AuthResponse> run(OidcGateway gateway, String provider, {bool link = false}) =>
      _run(gateway, provider, gateway.complete, link: link);
  Future<SessionResponse> runSession(OpaqueOidcGateway gateway, String provider) =>
      _run(gateway, provider, gateway.completeSession);
  Future<void> linkSession(OpaqueOidcGateway gateway, String provider) =>
      _run(gateway, provider, gateway.completeLink, link: true);

  Future<T> _run<T>(
    OidcGateway gateway,
    String provider,
    Future<T> Function(String, OidcCompleteRequest) complete, {
    bool link = false,
  }) async {
    if (_busy || !browser.supported) throw const SocialLoginException();
    _busy = true;
    final generation = ++_generation;
    final material = secrets.create();
    final server = Uri.parse(gateway.baseUrl);
    void check() {
      if (generation != _generation) throw const SocialLoginException();
    }

    try {
      // 浏览器 Cookie 与上游凭据要求 TLS；自托管免登仍可使用局域网 HTTP。
      if (!AccountScope.allowsCredentialTransport(server)) throw const CredentialTransportException();
      if (server.scheme != 'https' || server.userInfo.isNotEmpty || server.hasQuery || server.hasFragment) {
        throw const SocialLoginException();
      }
      final began = clock.nowUtc();
      final attempt = await gateway.start(
        provider,
        OidcStartRequest(returnUri: callbackUri, appState: material.state, codeChallenge: material.challenge),
        link: link,
      );
      check();
      final launch = Uri.tryParse(attempt.launchUrl ?? '');
      final expectedPath = '${server.path}/v1/auth/oidc/${Uri.encodeComponent(provider)}/start';
      if (launch == null ||
          launch.origin != server.origin ||
          launch.path != expectedPath ||
          launch.userInfo.isNotEmpty ||
          launch.hasFragment ||
          launch.queryParameters['attempt'] != attempt.attemptId ||
          attempt.expiresIn <= 0) {
        throw const SocialLoginException();
      }
      final callback = await browser.authenticate(launch, Uri.parse(callbackUri).scheme);
      check();
      final target = Uri.parse(callbackUri);
      final params = callback.queryParametersAll;
      if (callback.scheme != target.scheme ||
          callback.hasAuthority ||
          callback.authority != target.authority ||
          callback.path != target.path ||
          callback.hasFragment ||
          params.length != 2 ||
          params['state']?.length != 1 ||
          params['state']!.single != material.state ||
          params['code']?.length != 1 ||
          params['code']!.single.isEmpty ||
          !clock.nowUtc().isBefore(began.add(Duration(seconds: attempt.expiresIn)))) {
        throw const SocialLoginException();
      }
      final result = await complete(
        provider,
        OidcCompleteRequest(code: params['code']!.single, codeVerifier: material.verifier),
      );
      check();
      return result;
    } finally {
      _busy = false;
    }
  }
}
