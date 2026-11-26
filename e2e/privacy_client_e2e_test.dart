@Tags(['integration'])
@Timeout(Duration(seconds: 60))
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/domain/domain.dart';

import '../test/support/legacy_environment.dart';

void main() {
  rejectLegacyEnvironment(Platform.environment);
  test('P2.5 public policy and own state use live codecs; stale changes fail closed', () async {
    final url = Platform.environment['MEMOSWISH_E2E_URL'];
    if (url == null || url.trim().isEmpty) throw StateError('Integration prerequisite missing: MEMOSWISH_E2E_URL');
    final api = MemoswishApi(baseUrl: url, accessToken: Platform.environment['MEMOSWISH_E2E_TOKEN']);
    addTearDown(api.close);
    final public = MemoswishApi(baseUrl: url);
    addTearDown(public.close);
    final policy = await public.privacyPolicy();
    expect(policy.toJson().containsKey('purpose_versions'), true);
    final state = await api.privacyState();
    expect(state.revision, greaterThanOrEqualTo(0));
    // 故意使用不存在的修订或版本，不能授予用途，也不修改其他 E2E 的资格证据。
    await expectLater(
      api.updatePrivacy(
        const PrivacyUpdate(
          expectedRevision: -1,
          kind: 'external_ai',
          version: 'unpublished-test-policy',
          decision: true,
        ),
      ),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', anyOf(400, 409))),
    );
    final after = await api.privacyState();
    expect(after.toJson(), state.toJson());
  });
}
