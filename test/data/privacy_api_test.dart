import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/domain/domain.dart';

import '../support/repository_http.dart';

void main() {
  test('privacy codecs preserve deployment prefix, revision and independent decisions', () async {
    final http = RepositoryHttp()..body = const PrivacyState(revision: 7).toJson();
    final api = MemoswishApi(
      baseUrl: 'https://operator.example/deployment',
      accessToken: 'synthetic-token',
      dio: Dio()..httpClientAdapter = http,
    );
    addTearDown(api.close);
    final initial = await api.privacyState();
    expect(initial.revision, 7);
    await api.updatePrivacy(
      PrivacyUpdate(expectedRevision: initial.revision, kind: 'external_ai', version: 'v2', decision: false),
    );
    expect(http.requests.map((r) => r.uri.path), ['/deployment/v1/privacy/state', '/deployment/v1/privacy/state']);
    expect(http.requests.last.data, {
      'expected_revision': 7,
      'kind': 'external_ai',
      'version': 'v2',
      'decision': false,
      'value': '',
    });
    expect(http.requests.last.headers['Authorization'], 'Bearer synthetic-token');
    expect(http.requests.last.followRedirects, false);
    expect((http.requests.last.data as Map).containsKey('tenant_id'), false);
    expect((http.requests.last.data as Map).containsKey('user_id'), false);
  });
  for (final status in [400, 401, 403, 409, 503]) {
    test('privacy HTTP $status is propagated and never converted to granted state', () async {
      final http = RepositoryHttp()
        ..status = status
        ..body = {'code': 'denied', 'message': 'Synthetic failure'};
      final api = MemoswishApi(baseUrl: 'https://operator.example', dio: Dio()..httpClientAdapter = http);
      addTearDown(api.close);
      await expectLater(
        api.updatePrivacy(
          const PrivacyUpdate(expectedRevision: 2, kind: 'external_tts', version: 'v1', decision: true),
        ),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', status)),
      );
      expect(http.requests.length, 1);
    });
  }
  test('policy request sends no bearer and malformed policy is an error', () async {
    final http = RepositoryHttp()..body = {'hosted': true, 'notice_version': 'n1', 'future': 1};
    final api = MemoswishApi(baseUrl: 'https://operator.example', dio: Dio()..httpClientAdapter = http);
    addTearDown(api.close);
    final policy = await api.privacyPolicy();
    expect(policy.hosted, true);
    expect(policy.purposeVersions, isEmpty);
    expect(http.requests.single.headers.containsKey('Authorization'), false);
    http.rawBody = '{invalid';
    await expectLater(api.privacyPolicy(), throwsA(isA<ProtocolException>()));
  });
}
