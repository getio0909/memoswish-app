import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/domain/domain.dart';

import '../support/fakes.dart';
import 'auth_account_api_test.dart' show FakeHttp;

void main() {
  test('confirmation codecs preserve required fields instead of assuming empty confirmation', () {
    for (final malformed in [
      <String, Object?>{'confirmed_user_id': 'u'},
      <String, Object?>{'confirmed_user_id': 'u', 'confirmed_exclusive_workspaces': null},
      <String, Object?>{
        'confirmed_user_id': 'u',
        'confirmed_exclusive_workspaces': [3],
      },
    ]) {
      expect(() => CloseAccountRequest.fromJson(malformed), throwsA(isA<ProtocolException>()));
    }
    expect(
      CloseAccountRequest.fromJson({'confirmed_user_id': 'u', 'confirmed_exclusive_workspaces': []})
          .confirmedExclusiveWorkspaces,
      isEmpty,
    );
    expect(() => WorkspaceConfirmation.fromJson({}), throwsA(isA<ProtocolException>()));
    expect(() => TransferOwnershipRequest.fromJson({'successor_user_id': 4}), throwsA(isA<ProtocolException>()));
  });
  test('typed lifecycle POSTs carry exact confirmations, prefix and original credentials', () async {
    final http = FakeHttp()..status = 204;
    final api = MemoswishApi(
      baseUrl: 'https://learn.example/prefix',
      accessToken: 'app',
      dio: Dio()..httpClientAdapter = http,
    );
    const workspace = WorkspaceConfirmation(confirmedTenantId: 'a');
    await api.leaveWorkspace(workspace);
    await api.deleteWorkspace(workspace);
    await api.closeAccount(const CloseAccountRequest(confirmedUserId: 'u', confirmedExclusiveWorkspaces: ['a', 'b']));
    await api.transferOwnership(const TransferOwnershipRequest(successorUserId: 'peer'));
    expect(http.requests.map((r) => r.uri.path), [
      '/prefix/v1/workspace/leave',
      '/prefix/v1/workspace/delete',
      '/prefix/v1/account/close',
      '/prefix/v1/workspace/transfer-ownership',
    ]);
    for (final request in http.requests) {
      expect(request.method, 'POST');
      expect(request.headers['Authorization'], 'Bearer app');
    }
    expect(http.requests[2].data, {
      'confirmed_user_id': 'u',
      'confirmed_exclusive_workspaces': ['a', 'b'],
    });
    http.status = 409;
    http.body = {'code': 'use_explicit_command', 'message': 'Use explicit command'};
    await expectLater(
      api.closeAccount(const CloseAccountRequest(confirmedUserId: 'u', confirmedExclusiveWorkspaces: [])),
      throwsA(isA<ApiException>().having((e) => e.code, 'code', 'use_explicit_command')),
    );
    expect(http.requests.length, 5);
    http.status = 200;
    http.body = loadFixture('personal-account-export.json');
    expect((await api.exportPersonalAccount()).workspaces.single.exclusive, true);
    http.body = loadFixture('workspace-export.json');
    expect((await api.exportWorkspace()).assets.single.data, '6869');
    http.status = 200;
    http.body = null;
    await expectLater(api.leaveWorkspace(workspace), throwsA(isA<ProtocolException>()));
  });
}
