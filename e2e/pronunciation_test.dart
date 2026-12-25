@Tags(['integration'])
library;

import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/json.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/data/cache/asset_disk_cache.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/engine/audio/dual_track_mixer.dart';
import 'package:memoswish/engine/feedback/implicit_feedback_tracker.dart';
import 'package:uuid/uuid.dart';

import '../test/compatibility/frozen/v2_22/domain/entities/card.dart' as legacy;
import '../test/compatibility/frozen/v2_22/domain/entities/content_lifecycle.dart' as legacy;
import '../test/support/fakes.dart';

void main() {
  late MemoswishApi api;

  setUp(() {
    final url = Platform.environment['MEMOSWISH_E2E_URL'];
    if (url == null || url.trim().isEmpty) throw StateError('Integration prerequisite missing: MEMOSWISH_E2E_URL');
    api = MemoswishApi(baseUrl: url, accessToken: Platform.environment['MEMOSWISH_E2E_TOKEN']);
    addTearDown(api.close);
  });

  test('a 2.29 card save retains pronunciation tags on unchanged text', () async {
    final deck = await api.createContentDeck('Pronunciation compatibility', '', 'en-US');
    final created = await api.saveContentCard(
      CardSave(
        card: CardDraft(
          deckId: deck.id,
          front: const CardFace(
            title: 'represent',
            titleLang: 'en-US',
            blocks: [TextBlock(text: 'to act for', lang: 'en-GB')],
          ),
          back: const CardFace(
            title: '代表',
            titleLang: 'zh-CN',
            blocks: [
              QuoteBlock(text: 'I represent my team.', lang: 'en-US', source: 'Lesson'),
              TextBlock(text: 'Text to move', lang: 'en-GB'),
              TextBlock(text: 'Text to edit', lang: 'en-US'),
            ],
          ),
        ),
        publish: true,
      ),
    );

    Future<void> saveWithLegacyCodec(JsonMap editedCard) async {
      // 该冻结检查点的 CardFace、ContentBlock、LearnCard、CardDraft 和 CardSave 编解码与 2.29 一致。
      final oldCard = legacy.LearnCard.fromJson(editedCard);
      final payload = legacy.CardSave(card: legacy.CardDraft.fromCard(oldCard), publish: true).toJson();
      final draft = asJsonMap(payload['card']);
      for (final side in ['front', 'back']) {
        final face = asJsonMap(draft[side]);
        expect(face, isNot(contains('title_lang')));
        for (final block in asJsonList(face['blocks'])) {
          expect(asJsonMap(block), isNot(contains('lang')));
        }
      }
      await api.dio.postUri<Object?>(
        api.resolve('/v1/content/cards'),
        data: payload,
        options: Options(headers: api.authHeaders),
      );
    }

    final original = await api.card(created.id);
    await saveWithLegacyCodec(original.toJson()..['tags'] = ['edited']);
    final saved = await api.card(created.id);
    expect(saved.revision, original.revision + 1);
    expect(saved.tags, ['edited']);
    expect(saved.front.toJson(), original.front.toJson());
    expect(saved.back.toJson(), original.back.toJson());

    final revised = saved.toJson();
    final back = asJsonMap(revised['back']);
    back['title'] = '新标题';
    back['blocks'] = [
      {'type': 'text', 'text': 'I represent my team.'},
      {'type': 'text', 'text': 'Edited text'},
      {'type': 'text', 'text': 'Text to move'},
    ];
    revised['back'] = back;
    await saveWithLegacyCodec(revised);
    final updated = await api.card(created.id);
    expect(updated.back.title, '新标题');
    expect(updated.back.titleLang, isNull);
    expect(updated.back.blocks.map((block) => (block as TextBlock).lang), [null, null, null]);
    expect(updated.front.toJson(), original.front.toJson());
  });

  test('uploaded recording is prefetched and survives reopening the verified asset cache', () async {
    final frame = List<int>.filled(104, 0)..setRange(0, 4, [0xff, 0xfb, 0x10, 0xc4]);
    final bytes = Uint8List.fromList([for (var i = 0; i < 8; i++) ...frame]);
    final upload = await api.dio.postUri<Object?>(
      api.resolve('/v1/media/pronunciation'),
      data: bytes,
      options: Options(headers: api.authHeaders, contentType: 'audio/mpeg'),
    );
    final asset = AssetRef.fromJson(asJsonMap(upload.data));
    final deck = await api.createContentDeck('Recorded pronunciation', '', 'en-US');
    final card = await api.saveContentCard(
      CardSave(
        card: CardDraft(
          deckId: deck.id,
          front: CardFace(title: 'represent', titleLang: 'en-US', titlePronunciationAudio: asset),
        ),
        publish: true,
      ),
    );
    final page = await api.feed(deckId: deck.id, limit: 1);
    final delivered = page.items.single.card;
    expect(delivered.id, card.id);
    expect(delivered.assets.any((entry) => entry.sha256 == asset.sha256), isTrue);
    final recording = delivered.front.titlePronunciationAudio!;
    expect(page.prefetch.entries.single.assets.any((entry) => entry == recording), isTrue);

    final dir = await Directory.systemTemp.createTemp('memoswish-pronunciation-');
    addTearDown(() => dir.delete(recursive: true));
    final cache = AssetDiskCache(api: api, directory: dir);
    final path = await cache.fetch(recording);
    expect(await File(path).readAsBytes(), bytes);
    await cache.retire();
    final offline = MemoswishApi(baseUrl: api.baseUrl)..beforeWorkspaceRequest = () => throw StateError('Offline');
    addTearDown(offline.close);
    final reopened = AssetDiskCache(api: offline, directory: dir);
    await reopened.init();
    expect(await reopened.fetch(recording), path);
    await reopened.retire();
  });

  for (final attempt in ['baseline', 'pronunciation', 'missingVoice']) {
    test('repeated narration counts as an ordinary review and never adds a favorite with $attempt', () async {
      final deck = await api.createContentDeck('Narration feedback $attempt', '', 'en-US');
      await api.saveContentCard(
        CardSave(
          card: CardDraft(
            deckId: deck.id,
            front: const CardFace(title: 'Example', titleLang: 'en-US'),
          ),
          publish: true,
        ),
      );
      final page = await api.feed(deckId: deck.id, limit: 1);
      final item = page.items.single;
      final clock = FakeClock(start: page.generatedAt);
      final scheduler = ManualScheduler(clock);
      final players = FakePlayerFactory();
      final mixer = DualTrackMixer(
        playerFactory: players.call,
        clock: clock,
        scheduler: scheduler,
        resolveSource: (asset, {durationHint}) =>
            AudioSourceSpec(uri: api.resolve(asset.url), localPath: asset.key, durationHint: durationHint),
      );
      addTearDown(mixer.dispose);
      final tracker = ImplicitFeedbackTracker(clock: clock, newEventId: const Uuid().v4)
        ..begin(cardId: item.card.id, deliveryId: item.deliveryId, slot: item.slot);
      final subscription = mixer.events.where((event) => event is TtsLoopCompleted).listen((_) {
        tracker.markLoopCompleted();
      });
      addTearDown(subscription.cancel);
      await mixer.enterCard(testCard(item.card.id, tts: testAsset('narration')));
      final tts = players.players['tts']!;
      tts.complete();
      await Future<void>.delayed(Duration.zero);
      scheduler.advance(mixer.loopGap);
      await Future<void>.delayed(Duration.zero);
      expect(tts.isPlaying, isTrue);
      const position = Duration(milliseconds: 400);
      tts.emitPosition(position);

      Future<void> pronounce() async {
        expect(tts.isPlaying, isFalse);
        if (attempt == 'missingVoice') throw PlatformException(code: 'missingVoice');
      }

      if (attempt == 'pronunciation') {
        await mixer.withPronunciation(pronounce);
      } else if (attempt == 'missingVoice') {
        await expectLater(mixer.withPronunciation(pronounce), throwsA(isA<PlatformException>()));
      }
      expect(tts.isPlaying, isTrue);
      expect(tts.position, position);
      tts.complete();
      await Future<void>.delayed(Duration.zero);
      final event = tracker.end(direction: SwipeDirection.next, velocity: 0)!;
      expect(event.loopCount, 2);

      final ack = await api.submitFeedback(
        FeedbackBatch(
          sessionId: page.sessionId,
          clientId: 'pronunciation-test',
          sentAt: clock.nowUtc(),
          events: [event],
        ),
      );
      expect(ack.accepted, 1);
      final history = await api.reviewHistory(const LibraryQuery(limit: 100));
      expect(history.items.singleWhere((review) => review.eventId == event.eventId).rating, 3);
      expect((await api.library(LibraryQuery(cardId: item.card.id))).items.single.favorite.starred, isFalse);
    });
  }
}
