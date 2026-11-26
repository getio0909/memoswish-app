import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/data/api/content_repository.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/domain/domain.dart';

import '../support/fakes.dart';

class DelayedContentHttp implements HttpClientAdapter {
  final reached = Completer<void>(), release = Completer<void>();
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    reached.complete();
    await release.future;
    return ResponseBody.fromString(
      jsonEncode(loadFixture('card.json')),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test('retiring A rejects its late mutation and never invalidates B learning cache', () async {
    final http = DelayedContentHttp();
    final api = MemoswishApi(baseUrl: 'https://a.example', dio: Dio()..httpClientAdapter = http);
    var invalidations = 0;
    final repo = ApiContentRepository(
      api,
      onMutation: () async {
        invalidations++;
      },
    );
    final write = repo.save(CardSave(card: CardDraft.fromCard(LearnCard.fromJson(loadFixture('card.json')))));
    final rejected = expectLater(write, throwsA(isA<RequestException>()));
    await http.reached.future;
    final drain = repo.retire();
    http.release.complete();
    await drain;
    await rejected;
    expect(invalidations, 1);
    await expectLater(repo.card('same-id'), throwsA(isA<RequestException>()));
    api.close();
  });
  test('unknown publication stays ineligible and source claims remain unverified data', () {
    final c = LearnCard.fromJson({
      ...loadFixture('card.json'),
      'content': {
        'publication': 'future-state',
        'observed_generation': 'builtin-heuristic',
        'provenance': {'method': 'future-method', 'source_generation_claim': 'source-claim'},
      },
    });
    expect(c.published, false);
    expect(c.content!.observedGeneration, 'builtin-heuristic');
    expect(c.content!.provenance.sourceGenerationClaim, 'source-claim');
    expect(LearnCard.fromJson(c.toJson()).toJson(), c.toJson());
  });
  test('source identity digest representation survives codec and legacy defaults to verbatim', () {
    final legacy = ContentProvenance.fromJson({'source_id': 'sha256:literal-source'});
    expect(legacy.sourceIdIsDigest, false);
    expect(legacy.toJson().containsKey('source_id_is_digest'), false);
    final digest = ContentProvenance.fromJson({'source_id': 'sha256:${'a' * 64}', 'source_id_is_digest': true});
    expect(digest.sourceIdIsDigest, true);
    expect(ContentProvenance.fromJson(digest.toJson()).toJson(), digest.toJson());
  });
}
