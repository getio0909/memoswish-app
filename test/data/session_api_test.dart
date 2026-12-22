import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/domain/domain.dart';

import '../support/fakes.dart';
import 'auth_account_api_test.dart' show FakeHttp;

void main() {
  test('session endpoints use additive contracts, body refresh and root-only revocation', () async {
    final http = FakeHttp()..body = loadFixture('session-response.json');
    final api = MemoswishApi(
      baseUrl: 'https://learn.example/base',
      accessToken: 'root-sentinel',
      dio: Dio()..httpClientAdapter = http,
    );
    addTearDown(api.close);
    await api.loginSession(const LoginRequest(email: 'user@example.invalid', password: 'password-sentinel'));
    expect(http.requests.last.uri.path, '/base/v1/auth/sessions');
    await api.registerSession(
      const RegisterRequest(email: 'user@example.invalid', password: 'password-sentinel', displayName: 'Test'),
    );
    expect(http.requests.last.uri.path, '/base/v1/auth/sessions/register');
    await api.rotateSession('refresh-sentinel');
    expect(http.requests.last.data, {'refresh_token': 'refresh-sentinel'});
    expect(http.requests.last.uri.query, isEmpty);
    await api.selectWorkspace('tenant');
    expect(http.requests.last.data, {'tenant_id': 'tenant'});
    http.body = [loadFixture('membership-summary.json')];
    expect((await api.memberships()).single.tenantId, isNotEmpty);
    http.status = 204;
    http.body = null;
    await api.revokeSession(everywhere: true);
    expect(http.requests.last.method, 'DELETE');
    expect(http.requests.last.uri.path, '/base/v1/auth/sessions');
    await api.revokeSession();
    expect(http.requests.last.uri.path, '/base/v1/auth/sessions/current');
    await api.completeLink('organization', const OidcCompleteRequest(code: 'handoff', codeVerifier: 'verifier'));
    expect(http.requests.last.uri.path, '/base/v1/auth/sessions/oidc/organization/link/complete');
    for (final request in http.requests) {
      expect(request.followRedirects, false);
      expect(request.uri.query, isEmpty);
    }
  });
  test('opaque OIDC completion consumes SessionResponse without a legacy DTO', () async {
    final http = FakeHttp()..body = loadFixture('session-response.json');
    final api = MemoswishApi(baseUrl: 'https://learn.example', dio: Dio()..httpClientAdapter = http);
    addTearDown(api.close);
    final result = await api.completeSession(
      'google',
      const OidcCompleteRequest(code: 'handoff', codeVerifier: 'verifier'),
    );
    expect(result.refreshToken, isNotEmpty);
    expect(http.requests.single.uri.path, '/v1/auth/sessions/oidc/google/complete');
  });
  for (final status in [401, 500]) {
    test('auth diagnostics do not expose echoed credentials for HTTP $status', () async {
      final http = FakeHttp()
        ..status = status
        ..body = {'code': 'refresh-sentinel', 'message': 'access-sentinel'};
      final api = MemoswishApi(baseUrl: 'https://learn.example', dio: Dio()..httpClientAdapter = http);
      addTearDown(api.close);
      try {
        await api.rotateSession('refresh-sentinel');
        fail('Expected failure');
      } catch (error, stack) {
        expect(error, isA<ApiException>());
        expect('$error\n$stack', isNot(contains('sentinel')));
      }
    });
  }
  test('real cross-origin redirect cannot forward access or refresh credentials', () async {
    final origin = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final foreign = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() async {
      await origin.close(force: true);
      await foreign.close(force: true);
    });
    var leaked = false;
    foreign.listen((request) async {
      leaked = true;
      await request.response.close();
    });
    origin.listen((request) async {
      expect(request.uri.query, isEmpty);
      expect(jsonDecode(await utf8.decoder.bind(request).join()), {'refresh_token': 'refresh-sentinel'});
      request.response.statusCode = 307;
      request.response.headers.set('location', 'http://127.0.0.1:${foreign.port}/steal');
      await request.response.close();
    });
    final api = MemoswishApi(baseUrl: 'http://127.0.0.1:${origin.port}', accessToken: 'access-sentinel');
    addTearDown(api.close);
    await expectLater(api.rotateSession('refresh-sentinel'), throwsA(isA<ApiException>()));
    expect(leaked, false);
  });
  test('registration conflicts keep a machine code while other auth errors stay redacted', () async {
    final http = FakeHttp()
      ..status = 409
      ..body = {'code': 'conflict', 'message': 'email user@example.invalid already registered'};
    final api = MemoswishApi(baseUrl: 'https://learn.example', dio: Dio()..httpClientAdapter = http);
    addTearDown(api.close);
    const request = RegisterRequest(email: 'user@example.invalid', password: 'password-sentinel', displayName: 'Test');
    for (final register in [() => api.registerSession(request), () => api.register(request)]) {
      await expectLater(
        register(),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'status', 409)
              .having((e) => e.code, 'code', 'conflict')
              .having((e) => e.message, 'message', isNot(contains('example.invalid'))),
        ),
      );
    }
    http.status = 429;
    http.body = {'code': 'quota_exceeded', 'message': 'source authentication work busy'};
    await expectLater(
      api.registerSession(request),
      throwsA(
        isA<ApiException>()
            .having((e) => e.statusCode, 'status', 429)
            .having((e) => e.code, 'code', 'http_429')
            .having((e) => e.message, 'message', isNot(contains('busy'))),
      ),
    );
    http.status = 409;
    http.body = {'code': 'conflict', 'message': 'session conflict'};
    await expectLater(
      api.loginSession(const LoginRequest(email: 'user@example.invalid', password: 'password-sentinel')),
      throwsA(isA<ApiException>().having((e) => e.code, 'code', 'http_409')),
    );
  });
}
