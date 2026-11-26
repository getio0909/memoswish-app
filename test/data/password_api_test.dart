import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/domain/domain.dart';

import 'auth_account_api_test.dart' show FakeHttp;

void main() {
  test('password HTTP requests keep secrets in bodies and never retry mutations or follow redirects', () async {
    final http = FakeHttp()..body = {'accepted': true};
    final api = MemoswishApi(
      baseUrl: 'https://learn.invalid/base',
      accessToken: 'root-sentinel',
      dio: Dio()..httpClientAdapter = http,
    );
    addTearDown(api.close);
    const proof = PasswordVerificationRequest(email: 'user@example.invalid', password: 'password-sentinel');
    await api.requestPasswordVerification(proof);
    await api.requestPasswordVerification(proof, resend: true);
    await api.requestPasswordReset(const PasswordEmailRequest(email: 'user@example.invalid'));
    http.status = 204;
    http.body = null;
    await api.verifyPasswordEmail(
      const PasswordChallengeRequest(email: 'user@example.invalid', token: 'token-sentinel'),
    );
    await api.resetPassword(
      const PasswordResetRequest(email: 'user@example.invalid', token: 'token-sentinel', newPassword: 'next-sentinel'),
    );
    await api.changePassword(
      const PasswordChangeRequest(currentPassword: 'password-sentinel', newPassword: 'next-sentinel'),
    );
    expect(http.requests.map((r) => r.uri.path), [
      '/base/v1/auth/password/verification',
      '/base/v1/auth/password/verification/resend',
      '/base/v1/auth/password/reset',
      '/base/v1/auth/password/verification/confirm',
      '/base/v1/auth/password/reset/confirm',
      '/base/v1/account/password',
    ]);
    for (final request in http.requests) {
      expect(request.uri.query, isEmpty);
      expect(request.followRedirects, false);
    }
    expect(proof.toString(), isNot(contains('password-sentinel')));
    final before = http.requests.length;
    http.status = 500;
    http.body = {'code': 'token-sentinel', 'message': 'password-sentinel'};
    await expectLater(
      api.changePassword(
        const PasswordChangeRequest(currentPassword: 'password-sentinel', newPassword: 'next-sentinel'),
      ),
      throwsA(isA<ApiException>().having((e) => e.toString(), 'redacted', isNot(contains('sentinel')))),
    );
    expect(http.requests.length, before + 1);
  });
}
