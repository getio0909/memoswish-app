import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/domain/domain.dart';

import 'auth_account_api_test.dart' show FakeHttp;

void main() {
  test('retention HTTP commands distinguish unchanged reset and numeric override', () async {
    final http = FakeHttp()..body = {'revision': 3, 'effective_retention': 0.9};
    final api = MemoswishApi(baseUrl: 'https://learn.invalid', dio: Dio()..httpClientAdapter = http);
    addTearDown(api.close);
    for (final (command, expected) in [
      (const RetentionCommand.unchanged(expectedRevision: 3), {'expected_revision': 3}),
      (
        const RetentionCommand(expectedRevision: 3, desiredRetention: null),
        {'expected_revision': 3, 'desired_retention': null},
      ),
      (
        const RetentionCommand(expectedRevision: 3, desiredRetention: 0.85),
        {'expected_revision': 3, 'desired_retention': 0.85},
      ),
    ]) {
      await api.setRetention(command);
      expect(http.requests.last.data, expected);
    }
  });

  test('learning commands use explicit CAS, encoded paths, and never retry or redirect', () async {
    final http = FakeHttp()..body = {'revision': 1, 'desired_retention': 0.85, 'effective_retention': 0.85};
    final api = MemoswishApi(
      baseUrl: 'https://learn.invalid',
      accessToken: 'synthetic',
      dio: Dio()..httpClientAdapter = http,
    );
    addTearDown(api.close);
    final prefs = await api.setRetention(const RetentionCommand(expectedRevision: 0, desiredRetention: 0.85));
    expect(prefs.revision, 1);
    http.body = {'card_id': 'card-a', 'revision': 1, 'suspended': false, 'buried_until': '2026-11-12T12:00:00Z'};
    final control = await api.setCardControl('card-a', const CardControlCommand(expectedRevision: 0, action: 'bury'));
    expect(control.buriedUntil, DateTime.utc(2026, 11, 12, 12));
    expect(http.requests.last.uri.path, '/v1/learning/cards/card-a/control');
    await expectLater(api.cardControl('unsafe/card'), throwsFormatException);
    for (final request in http.requests) {
      expect(request.followRedirects, false);
      expect(request.uri.query, isEmpty);
    }
    final count = http.requests.length;
    http.status = 409;
    http.body = {'code': 'conflict', 'message': 'Revision changed'};
    await expectLater(
      api.setCardControl('card-a', const CardControlCommand(expectedRevision: 0, action: 'bury')),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 409)),
    );
    expect(http.requests.length, count + 1);
    http.status = 200;
    http.body = {'items': [], 'next_after': 'next/a'};
    final page = await api.hiddenCards(after: 'previous/a');
    expect(page.nextAfter, 'next/a');
    expect(http.requests.last.uri.queryParameters['after'], 'previous/a');
  });
}
