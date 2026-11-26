import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/config.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/domain/domain.dart';

import '../support/fakes.dart';
import 'auth_account_api_test.dart' show FakeHttp;

void main() {
  const login = LoginRequest(email: 'user@example.invalid', password: 'sentinel');
  const register = RegisterRequest(email: 'user@example.invalid', password: 'sentinel', displayName: 'Test');
  const complete = OidcCompleteRequest(code: 'handoff', codeVerifier: 'verifier');
  final blocked = throwsA(isA<CredentialTransportException>());

  test('credential bodies never reach the adapter over remote HTTP', () async {
    final http = FakeHttp();
    final api = MemoswishApi(baseUrl: 'HTTP://remote.example:8443/api', dio: Dio()..httpClientAdapter = http);
    addTearDown(api.close);
    final verification = PasswordVerificationRequest(email: login.email, password: login.password);
    for (final send in <Future<dynamic> Function()>[
      () => api.login(login),
      () => api.register(register),
      () => api.loginSession(login),
      () => api.registerSession(register),
      () => api.rotateSession('refresh'),
      () => api.requestPasswordVerification(verification),
      () => api.requestPasswordVerification(verification, resend: true),
      () => api.verifyPasswordEmail(PasswordChallengeRequest(email: login.email, token: 'proof')),
      () => api.resetPassword(PasswordResetRequest(email: login.email, token: 'proof', newPassword: 'new')),
      () => api.changePassword(const PasswordChangeRequest(currentPassword: 'old', newPassword: 'new')),
      () => api.complete('provider', complete),
      () => api.completeSession('provider', complete),
      () => api.completeLink('provider', complete),
    ]) {
      await expectLater(send(), blocked);
    }
    expect(http.requests, isEmpty);
    http.body = loadFixture('server-info.json');
    await api.serverInfo();
    http.body = {'accepted': true};
    await api.requestPasswordReset(PasswordEmailRequest(email: login.email));
    await api.sendDiagnostic(DiagnosticReport.fromJson(loadFixture('diagnostic-report.json')), CancelToken());
    http.body = [];
    await api.decks();
    expect(http.requests.map((r) => r.uri.path), [
      '/api/v1/server-info',
      '/api/v1/auth/password/reset',
      '/api/v1/diagnostics/reports',
      '/api/v1/decks',
    ]);
  });

  for (final field in [
    'password',
    'current_password',
    'new_password',
    'token',
    'access_token',
    'refresh_token',
    'code',
    'code_verifier',
    'id_token',
    'authorization_code',
  ]) {
    test('a single $field protects the entire request', () async {
      final http = FakeHttp();
      final api = MemoswishApi(baseUrl: 'http://remote.example', dio: Dio()..httpClientAdapter = http);
      addTearDown(api.close);
      await expectLater(
        api.dio.postUri<void>(api.resolve('/v1/auth/oidc/provider/complete'), data: {field: 'sentinel'}),
        throwsA(isA<DioException>().having((e) => e.error, 'reason', isA<CredentialTransportException>())),
      );
      expect(http.requests, isEmpty);
    });
  }

  for (final header in ['Authorization', 'Proxy-Authorization', 'Cookie']) {
    test('merged $header header protects public endpoints', () async {
      final http = FakeHttp();
      final dio = Dio(BaseOptions(headers: {header: 'sentinel'}))..httpClientAdapter = http;
      final api = MemoswishApi(baseUrl: 'http://remote.example', dio: dio);
      addTearDown(api.close);
      await expectLater(api.serverInfo(), blocked);
      expect(http.requests, isEmpty);
    });
  }

  test('bearer is blocked on every send channel before dispatch', () async {
    final http = FakeHttp();
    final dir = await Directory.systemTemp.createTemp();
    addTearDown(() => dir.delete(recursive: true));
    final api = MemoswishApi(
      baseUrl: 'http://[2001:db8::2]:8787',
      accessToken: 'bearer',
      dio: Dio()..httpClientAdapter = http,
      assetDio: Dio()..httpClientAdapter = http,
    );
    addTearDown(api.close);
    for (final send in <Future<dynamic> Function()>[
      api.me,
      api.refreshToken,
      api.revokeSession,
      () => api.explainCard('one'),
      () => api.submitFeedback(FeedbackBatch.fromJson(loadFixture('feedback-batch.json'))),
      () => api.leaveWorkspace(const WorkspaceConfirmation(confirmedTenantId: 'one')),
      () => api.sendDiagnostic(DiagnosticReport.fromJson(loadFixture('diagnostic-report.json')), CancelToken()),
      () => api.download(Uri.parse('http://storage.example/asset?X-Amz-Signature=proof'), '${dir.path}/signed'),
      () => api.download(api.resolve('/assets/private'), '${dir.path}/asset'),
    ]) {
      await expectLater(send(), blocked);
    }
    expect(http.requests, isEmpty);
  });

  for (final origin in [
    'HTTPS://remote.example:80',
    'https://[2001:db8::1]:8787',
    'HTTP://localhost.:443',
    AppConfig.androidEmulatorServerUrl,
    'http://[::1]:80',
  ]) {
    test('password login is allowed at $origin', () async {
      final http = FakeHttp()..body = loadFixture('auth-response.json');
      final api = MemoswishApi(baseUrl: origin, dio: Dio()..httpClientAdapter = http);
      addTearDown(api.close);
      await api.login(login);
      expect(http.requests.single.followRedirects, false);
    });
  }
}
