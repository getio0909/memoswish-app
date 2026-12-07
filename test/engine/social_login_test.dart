import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/data/auth/browser_login.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/domain/ports/social_login.dart';
import 'package:memoswish/engine/auth/social_login.dart';

import '../support/fakes.dart';

class TestBrowser implements AuthBrowser {
  @override
  bool supported = true;
  Uri Function(Uri)? result;
  Completer<Uri>? pending;
  @override
  Future<Uri> authenticate(Uri launch, String scheme) async => pending != null
      ? pending!.future
      : result?.call(launch) ?? Uri.parse('${SocialLogin.returnUri}?code=handoff&state=state');
}

class TestSecrets implements LoginSecretSource {
  @override
  LoginSecrets create() => const LoginSecrets('state', 'verifier', 'challenge');
}

class TestGateway implements OidcGateway {
  @override
  String baseUrl = 'https://learn.example';
  OidcStartRequest? request;
  OidcCompleteRequest? completion;
  bool? linking;
  String? launch;
  Completer<AuthResponse>? finishing;
  AuthResponse get response => AuthResponse.fromJson(loadFixture('auth-response.json'));
  @override
  Future<OidcStartResponse> start(String provider, OidcStartRequest request, {required bool link}) async {
    this.request = request;
    linking = link;
    return OidcStartResponse(
      attemptId: 'attempt',
      expiresIn: 300,
      launchUrl: launch ?? '$baseUrl/v1/auth/oidc/$provider/start?attempt=attempt&launch=secret',
    );
  }

  @override
  Future<AuthResponse> complete(String provider, OidcCompleteRequest request) async {
    completion = request;
    return finishing != null ? finishing!.future : response;
  }
}

void main() {
  late TestBrowser browser;
  late TestGateway gateway;
  late FakeClock clock;
  late SocialLogin flow;
  setUp(() {
    browser = TestBrowser();
    gateway = TestGateway();
    clock = FakeClock();
    flow = SocialLogin(browser: browser, secrets: TestSecrets(), clock: clock);
  });
  test('random material is fresh, independent and S256 encoded', () {
    final source = SecureLoginSecrets();
    final a = source.create();
    final b = source.create();
    expect(a.verifier.length, 43);
    expect(a.state.length, 43);
    expect(a.verifier, isNot(a.state));
    expect(a.verifier, isNot(b.verifier));
    expect(a.challenge, base64UrlEncode(sha256.convert(ascii.encode(a.verifier)).bytes).replaceAll('=', ''));
  });
  for (final provider in ['google', 'apple', 'organization']) {
    test('$provider completes handoff with verifier and configured callback', () async {
      final result = await flow.run(gateway, provider, link: provider == 'apple');
      expect(result.accessToken, gateway.response.accessToken);
      expect(gateway.request!.returnUri, 'com.memoswish.app:/auth/callback');
      expect(Uri.parse(gateway.request!.returnUri).hasAuthority, false);
      expect(gateway.request!.appState, 'state');
      expect(gateway.request!.codeChallenge, 'challenge');
      expect(gateway.request!.nativeClientId, isNull);
      expect(gateway.completion!.code, 'handoff');
      expect(gateway.completion!.codeVerifier, 'verifier');
      expect(gateway.linking, provider == 'apple');
    });
  }
  for (final suffix in ['', '/']) {
    final address = 'https://learn.example.com/team/learn$suffix';
    test('mounted social login opens only the configured installation at $address', () async {
      gateway.baseUrl = normalizeBaseUrl(address);
      const start = '/v1/auth/oidc/google/start?attempt=attempt&launch=secret';
      const mountedLaunch = 'https://learn.example.com/team/learn$start';
      Uri? opened;
      browser.result = (launch) {
        opened = launch;
        return Uri.parse('${SocialLogin.returnUri}?code=handoff&state=state');
      };
      for (final path in ['', '/team/learn-other']) {
        gateway.launch = 'https://learn.example.com$path$start';
        await expectLater(flow.run(gateway, 'google'), throwsA(isA<SocialLoginException>()));
        expect(opened, isNull);
        expect(gateway.completion, isNull);
      }
      gateway.launch = mountedLaunch;
      expect((await flow.run(gateway, 'google')).accessToken, gateway.response.accessToken);
      expect(opened.toString(), mountedLaunch);
      expect(gateway.completion!.code, 'handoff');
      expect(gateway.completion!.codeVerifier, 'verifier');
    });
  }
  for (final callbackUri in ['com.memoswish.app:/auth/callback', 'com.memoswish.app.commercial:/auth/callback']) {
    test('edition callback rejects sibling scheme before exchange $callbackUri', () async {
      final sibling = callbackUri.contains('commercial')
          ? SocialLogin.returnUri
          : 'com.memoswish.app.commercial:/auth/callback';
      final editionFlow = SocialLogin(browser: browser, secrets: TestSecrets(), clock: clock, callbackUri: callbackUri);
      browser.result = (_) => Uri.parse('$sibling?code=handoff&state=state');
      await expectLater(editionFlow.run(gateway, 'google'), throwsA(isA<SocialLoginException>()));
      expect(gateway.request!.returnUri, callbackUri);
      expect(gateway.completion, isNull);
      browser.result = (_) => Uri.parse('$callbackUri?code=handoff&state=state');
      await editionFlow.run(gateway, 'google');
      expect(gateway.completion!.codeVerifier, 'verifier');
    });
  }
  for (final callback in [
    'dev.learntok.app:/auth/callback?code=handoff&state=state',
    'dev.learntok.commercial:/auth/callback?code=handoff&state=state',
    '${SocialLogin.returnUri}?code=handoff&state=wrong',
    '${SocialLogin.returnUri}?code=handoff&state=state&state=state',
    '${SocialLogin.returnUri}?code=one&code=two&state=state',
    '${SocialLogin.returnUri}?code=&state=state',
    '${SocialLogin.returnUri}?code=handoff&state=state#fragment',
    'other:/auth/callback?code=handoff&state=state',
    'com.memoswish.app://auth/callback?code=handoff&state=state',
    'com.memoswish.app:///auth/callback?code=handoff&state=state',
    'com.memoswish.app:/auth/other?code=handoff&state=state',
    'com.memoswish.app://evil/callback?code=handoff&state=state',
    'com.memoswish.app://auth/other?code=handoff&state=state',
    '${SocialLogin.returnUri}?error=denied&state=state',
  ]) {
    test('rejects malformed or wrong-state callback $callback', () async {
      browser.result = (_) => Uri.parse(callback);
      await expectLater(flow.run(gateway, 'google'), throwsA(isA<SocialLoginException>()));
      expect(gateway.completion, isNull);
    });
  }
  test('rejects wrong server launch before opening browser', () async {
    gateway.launch = 'https://evil.example/v1/auth/oidc/google/start?attempt=attempt';
    await expectLater(flow.run(gateway, 'google'), throwsA(isA<SocialLoginException>()));
    expect(gateway.completion, isNull);
  });
  test('expired callback is never redeemed', () async {
    browser.result = (_) {
      clock.advance(const Duration(minutes: 5));
      return Uri.parse('${SocialLogin.returnUri}?code=handoff&state=state');
    };
    await expectLater(flow.run(gateway, 'google'), throwsA(isA<SocialLoginException>()));
    expect(gateway.completion, isNull);
  });
  test('cancel/server change invalidates pending callback and forbids concurrent browser', () async {
    browser.pending = Completer<Uri>();
    final pending = flow.run(gateway, 'google');
    final checked = expectLater(pending, throwsA(isA<SocialLoginException>()));
    await Future<void>.value();
    await expectLater(flow.run(gateway, 'apple'), throwsA(isA<SocialLoginException>()));
    flow.cancel();
    browser.pending!.complete(Uri.parse('${SocialLogin.returnUri}?code=handoff&state=state'));
    await checked;
    expect(gateway.completion, isNull);
  });
  test('cancel during complete cannot install stale session', () async {
    gateway.finishing = Completer<AuthResponse>();
    final pending = flow.run(gateway, 'google');
    final checked = expectLater(pending, throwsA(isA<SocialLoginException>()));
    while (gateway.completion == null) {
      await Future<void>.value();
    }
    flow.cancel();
    gateway.finishing!.complete(gateway.response);
    await checked;
  });
  test('browser cancellation permits a fresh attempt', () async {
    browser.result = (_) => throw const SocialLoginException();
    await expectLater(flow.run(gateway, 'google'), throwsA(isA<SocialLoginException>()));
    browser.result = null;
    expect((await flow.run(gateway, 'google')).accessToken, gateway.response.accessToken);
  });
  test('unsupported desktop and insecure server never start', () async {
    browser.supported = false;
    await expectLater(flow.run(gateway, 'google'), throwsA(isA<SocialLoginException>()));
    expect(gateway.request, isNull);
    browser.supported = true;
    gateway.baseUrl = 'http://learn.example';
    await expectLater(flow.run(gateway, 'google'), throwsA(isA<CredentialTransportException>()));
    expect(gateway.request, isNull);
    gateway.baseUrl = 'http://localhost';
    await expectLater(flow.run(gateway, 'google'), throwsA(isA<SocialLoginException>()));
    expect(gateway.request, isNull);
  });
  test('old callback cannot replay into a new random state', () async {
    final fresh = SocialLogin(browser: browser, secrets: SecureLoginSecrets(), clock: clock);
    await expectLater(fresh.run(gateway, 'google'), throwsA(isA<SocialLoginException>()));
    expect(gateway.completion, isNull);
  });
}
