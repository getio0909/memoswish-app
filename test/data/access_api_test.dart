import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/domain/domain.dart';

import 'auth_account_api_test.dart' show FakeHttp;

void main() {
  test('access pagination and tenant-bound mutation use root bearer without automatic replay', () async {
    final http = FakeHttp()..body = {'items': [], 'next_cursor': 'stable-id'};
    final api = MemoswishApi(
      baseUrl: 'https://learn.invalid/base',
      accessToken: 'root-secret',
      dio: Dio()..httpClientAdapter = http,
    );
    addTearDown(api.close);
    final page = await api.accessPage(AccessKind.apiTokens, after: 'previous-id');
    expect(page.nextCursor, 'stable-id');
    expect(http.requests.single.uri.queryParameters, {'after': 'previous-id', 'limit': '50'});
    http.status = 204;
    http.body = null;
    await api.revokeAccess(
      AccessKind.apiTokens,
      const AccessSummary(id: 'target', kind: 'api-tokens', status: 'active', tenantId: 'tenant with spaces'),
    );
    final req = http.requests.last;
    expect(req.uri.path, '/base/v1/account/access/api-tokens/target');
    expect(req.uri.queryParameters, {'tenant_id': 'tenant with spaces'});
    expect(req.headers['Authorization'], 'Bearer root-secret');
    expect(req.followRedirects, false);
    http.status = 500;
    http.body = {'code': 'internal', 'message': 'failure'};
    await expectLater(
      api.revokeAccess(AccessKind.sessions, const AccessSummary(id: 'other', kind: 'sessions', status: 'active')),
      throwsA(isA<ApiException>()),
    );
    expect(http.requests.length, 3);
  });
  test('access optional fields and unknown status preserve JSON identity', () {
    final raw = <String, dynamic>{'id': 'a', 'kind': 'future', 'status': 'unknown'};
    expect(AccessSummary.fromJson(raw).toJson(), raw);
    expect(AccessPage.fromJson({'items': []}).toJson(), {'items': []});
    for (final limited in [false, true]) {
      final token = <String, dynamic>{
        'id': 'mixed',
        'kind': 'api-tokens',
        'status': 'active',
        'scopes': ['content:read'],
        'scopes_limited': limited,
      };
      expect(AccessSummary.fromJson(token).toJson(), token);
    }
  });
}
