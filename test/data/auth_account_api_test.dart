import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/domain/domain.dart';

import '../support/fakes.dart';

class FakeHttp implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  int status = 200;
  Object? body;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return ResponseBody.fromString(
      body == null ? '' : jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test('portable API preserves every embedded field and caller retry identity', () async {
    final http = FakeHttp();
    final api = MemoswishApi(
      baseUrl: 'https://learn.example',
      accessToken: 'original',
      dio: Dio()..httpClientAdapter = http,
    );
    final fixture = loadFixture('portable-deck-pack.json');
    http.body = fixture;
    final pack = await api.exportPortableDeck('deck');
    expect(pack.toJson(), fixture);
    expect(http.requests.single.path, 'https://learn.example/v1/decks/deck/export/portable');
    http.body = loadFixture('deck.json');
    await api.importPortableDeck(pack, requestId: 'original-request');
    expect(http.requests.last.path, 'https://learn.example/v1/decks/import/portable');
    expect(http.requests.last.headers['Idempotency-Key'], 'original-request');
    expect(http.requests.last.headers['Authorization'], 'Bearer original');
    final sent = http.requests.last.data as Map<String, dynamic>;
    expect(sent, fixture);
    expect(sent.containsKey('auto_tts'), false);
    http.status = 409;
    http.body = {'code': 'conflict', 'message': 'identity conflict'};
    await expectLater(api.importPortableDeck(pack, requestId: 'original-request'), throwsA(isA<ApiException>()));
    expect(http.requests.length, 3);
  });
  test('card deletion sends snapshot revision and preserves conflicts', () async {
    final http = FakeHttp();
    final api = MemoswishApi(baseUrl: 'https://learn.example', dio: Dio()..httpClientAdapter = http);
    final card = LearnCard.fromJson(loadFixture('card.json'));
    http.status = 204;
    await api.deleteCard(card);
    expect(http.requests.last.uri.queryParameters['expected_revision'], card.revision.toString());
    http.status = 409;
    http.body = {'code': 'conflict', 'message': 'revision mismatch; current revision 4'};
    await expectLater(api.deleteCard(card), throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 409)));
    expect(CardDraft.fromCard(card).toJson()['expected_revision'], card.revision);
    expect(
      CardDraft.fromJson({'deck_id': card.deckId, 'front': card.front.toJson()})
          .toJson()
          .containsKey('expected_revision'),
      isFalse,
    );
    final legacy = Map<String, dynamic>.from(card.bgm!.track.toJson())..remove('revision');
    expect(BgmTrack.fromJson(legacy).revision, 1);
  });
  late FakeHttp http;
  late MemoswishApi api;
  setUp(() {
    http = FakeHttp();
    api = MemoswishApi(
      baseUrl: 'https://learn.example/prefix',
      accessToken: 'original-app-jwt',
      dio: Dio()..httpClientAdapter = http,
    );
  });
  test('link start and complete retain same JWT and configured server prefix', () async {
    http.body = loadFixture('oidc-start-response.json');
    final request = const OidcStartRequest(
      returnUri: 'com.memoswish.app:/auth/callback',
      appState: 'state',
      codeChallenge: 's256',
    );
    await api.start('organization', request, link: true);
    expect(http.requests.single.path, 'https://learn.example/prefix/v1/auth/oidc/organization/link/start');
    expect(http.requests.single.data, request.toJson());
    http.body = loadFixture('auth-response.json');
    await api.complete('organization', const OidcCompleteRequest(code: 'handoff', codeVerifier: 'verifier'));
    expect(http.requests.last.path, 'https://learn.example/prefix/v1/auth/oidc/organization/complete');
    for (final request in http.requests) {
      expect(request.headers['Authorization'], 'Bearer original-app-jwt');
    }
  });
  test('identity list parses typed contract and unlink accepts no-body 202/204', () async {
    http.body = [loadFixture('linked-identity.json')];
    expect((await api.linkedIdentities()).single.provider, 'google');
    for (final status in [202, 204]) {
      http.status = status;
      http.body = null;
      await api.unlinkIdentity('google');
      expect(http.requests.last.method, 'DELETE');
    }
  });
  test('erasure preserves 202 vs 204 and rejects unexpected status', () async {
    for (final status in [202, 204]) {
      http.status = status;
      expect(await api.eraseAccount(), status);
    }
    http.status = 200;
    await expectLater(api.eraseAccount(), throwsA(isA<ProtocolException>()));
  });
  test('recent-auth denial remains forbidden and never fabricates success', () async {
    http.status = 403;
    http.body = {'code': 'forbidden', 'message': 'Interactive login required'};
    await expectLater(
      api.unlinkIdentity('apple'),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 403)),
    );
  });
  test('complete export retains every field and embedded asset byte', () async {
    http.body = {
      'scope': 'tenant',
      'assets': [
        {'data': '0001ff', 'encoding': 'hex'},
      ],
      'oauth_grants': [
        {
          'scopes': ['*'],
        },
      ],
      'future': {'x': 42},
    };
    expect(await api.exportAccountData(), http.body);
  });
}
