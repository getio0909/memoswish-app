import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/domain/domain.dart';

import '../support/fakes.dart';
import 'auth_account_api_test.dart' show FakeHttp;

void main() {
  test('explanation identity survives wire encoding; lookup never issues a paid command', () async {
    final http = FakeHttp()..body = loadFixture('card-explanation.json');
    final api = MemoswishApi(
      baseUrl: 'https://learn.example/prefix',
      accessToken: 'app',
      dio: Dio()..httpClientAdapter = http,
    );
    await api.explainCard('card', requestId: 'original', question: 'why', locale: 'en-US');
    expect(http.requests.single.data, {'request_id': 'original', 'question': 'why', 'locale': 'en-US'});
    await api.explainCard('card');
    expect((http.requests.last.data as Map).containsKey('request_id'), isFalse);
    await api.explainCard('card', question: 'I found it.', task: ExplainTask.checkSentence);
    expect(http.requests.last.data, {'question': 'I found it.', 'task': 'check_sentence'});
    http.body = {'request_id': 'original', 'disposition': 'unresolved'};
    expect((await api.explanationOperation('original')).disposition, ExplainDisposition.unresolved);
    expect(http.requests.last.method, 'GET');
    expect(http.requests.last.uri.path, '/prefix/v1/explanations/original');
    await api.reconcileExplanation('original', const ExplainReconcileRequest(inputTokens: 10, outputTokens: 2));
    expect(http.requests.last.data, {'input_tokens': 10, 'output_tokens': 2});
    expect(http.requests.last.uri.path, '/prefix/v1/explanations/original/reconcile');
    http.status = 409;
    http.body = {'code': 'conflict', 'message': 'resource conflict'};
    await expectLater(
      api.explainCard('card', requestId: 'original', question: 'changed'),
      throwsA(isA<ApiException>()),
    );
    expect(http.requests.length, 6);
  });
  test('legacy defaults, future dispositions and optional accounting remain conservative', () {
    expect(ExplainRequest.fromJson({}).toJson(), isEmpty);
    expect(CardExplanation.fromJson(loadFixture('card-explanation.json')).operation, isNull);
    final future = ExplainOperation.fromJson({'request_id': 'x', 'disposition': 'future', 'extra': true});
    expect(future.disposition, ExplainDisposition.unresolved);
    for (final disposition in ExplainDisposition.values) {
      final op = ExplainOperation.fromJson({'request_id': 'x', 'disposition': disposition.name});
      expect(op.toJson()['disposition'], disposition.name);
    }
    expect(() => ExplainOperation.fromJson({'disposition': 'settled'}), throwsA(isA<ProtocolException>()));
    expect(() => ExplainReconcileRequest.fromJson({'input_tokens': 0.5}), throwsA(isA<ProtocolException>()));
  });
}
