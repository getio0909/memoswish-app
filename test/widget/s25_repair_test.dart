import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/config.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/domain/ports/audio_session.dart';
import 'package:memoswish/engine/feedback/feedback_uploader.dart';
import 'package:memoswish/engine/lifecycle/feed_lifecycle.dart';
import 'package:memoswish/presentation/feed/feed_controller.dart';
import 'package:memoswish/presentation/providers.dart';

import '../support/audio_session.dart';
import '../support/fakes.dart';

class _Session extends TestAudioSession {}

class _HeldAssets extends FakeAssetRepository {
  _HeldAssets({super.cached}) : super(autoComplete: false);
  @override
  Future<String> fetch(AssetRef asset) {
    final path = cachedPath(asset.sha256);
    return path == null ? super.fetch(asset) : Future.value(path);
  }
}

class _FailingAssets extends FakeAssetRepository {
  bool fail = true;
  @override
  Future<String> fetch(AssetRef asset) => fail ? Future.error(StateError('Asset unavailable')) : super.fetch(asset);
}

class _Pages extends FakeFeedRepository {
  _Pages() : super([testPage(10)]);
  final contexts = <({String? session, String? cursor, String? request, int? limit, String? deck})>[];
  bool loseFirst = false;
  bool loseContinuation = false;
  String? emptyDeck;
  String? failedDeck;
  @override
  Future<RepositoryResult<FeedPage>> fetchPage({
    String? sessionId,
    String? cursor,
    String? requestId,
    int? limit,
    String? deckId,
  }) async {
    contexts.add((session: sessionId, cursor: cursor, request: requestId, limit: limit, deck: deckId));
    if ((cursor == null && loseFirst) || (cursor != null && loseContinuation)) {
      loseFirst = false;
      loseContinuation = false;
      throw StateError('Response lost after issuance');
    }
    if (deckId != null && deckId == failedDeck) throw StateError('Deck unavailable');
    final start = cursor == null ? 0 : int.parse(cursor.substring(1));
    final page = testPage(deckId != null && deckId == emptyDeck ? 0 : 10, firstSlot: start);
    return liveResult(
      FeedPage(
        sessionId: page.sessionId,
        items: page.items,
        nextCursor: page.nextCursor,
        generatedAt: page.generatedAt,
        prefetch: PrefetchManifest(windowBefore: 5, windowAfter: 5, entries: page.prefetch.entries),
      ),
    );
  }
}

class _Rejected extends FakeFeedbackRepository {
  @override
  Future<FeedbackAck> submit(FeedbackBatch batch) async => FeedbackAck(
    accepted: 0,
    duplicates: 0,
    rejected: [for (final event in batch.events) RejectedEvent(eventId: event.eventId, reason: 'invalid card')],
  );
}

class _Harness {
  _Harness({FakeAssetRepository? assets, _Pages? pages, FakeFeedbackRepository? feedback}) {
    repository = pages ?? _Pages();
    uploader = FeedbackUploader(
      repository: feedback ?? FakeFeedbackRepository(),
      store: MemoryFeedbackQueueStore(),
      clock: clock,
      scheduler: ManualScheduler(clock),
      clientId: 'repair',
      batchSize: 2,
      maxQueueLength: 2,
    );
    container = ProviderContainer(
      overrides: [
        sessionStoreProvider.overrideWithValue(MemorySessionStore()),
        clockProvider.overrideWithValue(clock),
        schedulerProvider.overrideWithValue(ManualScheduler(clock)),
        feedRepositoryProvider.overrideWithValue(repository),
        feedbackUploaderProvider.overrideWithValue(uploader),
        assetRepositoryProvider.overrideWithValue(assets ?? FakeAssetRepository()),
        audioPlayerFactoryProvider.overrideWithValue(() => players.call),
        audioSessionProvider.overrideWithValue(audio),
        audioTimingObserverProvider.overrideWithValue((id, stage, ms) => samples.add((id: id, stage: stage, ms: ms))),
      ],
    );
    subscription = container.listen(feedControllerProvider, (_, _) {});
    controller = container.read(feedControllerProvider.notifier)..start();
  }
  final clock = FakeClock();
  final audio = _Session();
  final players = FakePlayerFactory();
  final samples = <({int id, String stage, int ms})>[];
  late final _Pages repository;
  late final FeedbackUploader uploader;
  late final ProviderContainer container;
  late final ProviderSubscription<FeedViewState> subscription;
  late final FeedController controller;
  FeedViewState get state => container.read(feedControllerProvider);
  Future<void> close() async {
    await container.read(sessionResourcesProvider).retire();
    subscription.close();
    container.dispose();
    await uploader.dispose();
    await audio.close();
  }
}

Future<void> _drain() => Future<void>.delayed(Duration.zero);

void main() {
  for (final switchDeck in [false, true]) {
    test('interrupted ${switchDeck ? 'deck switch' : 'stop'} waits for OS end before new feed plays', () async {
      final h = _Harness();
      addTearDown(h.close);
      await _drain();
      h.audio.source.add(AudioSessionEvent.interruptionBegan);
      if (switchDeck) {
        h.controller.selectDeck('next');
      } else {
        h.controller.stop();
        h.controller.start();
      }
      await _drain();
      expect(h.state.lifecycle, isA<FeedPaused>());
      expect(h.players.players['tts']!.isPlaying, isFalse);
      expect(h.players.players['tts']!.calls.where((call) => call == 'play'), hasLength(1));
      h.audio.source.add(AudioSessionEvent.interruptionEnded);
      await _drain();
      (h.container.read(schedulerProvider) as ManualScheduler).advance(h.controller.mixer.loopGap);
      await _drain();
      expect(h.state.lifecycle, isA<FeedPlaying>());
      expect(h.players.players['tts']!.isPlaying, isTrue);
      h.audio.source.add(AudioSessionEvent.interruptionEnded);
      await _drain();
      expect(h.state.lifecycle, isA<FeedPlaying>());
      expect(h.players.players['tts']!.calls.where((call) => call == 'play'), hasLength(2));
    });
  }
  test('playback failure and explicit retry keep the original exposure sample', () async {
    final assets = _FailingAssets();
    final h = _Harness(assets: assets);
    addTearDown(h.close);
    await _drain();
    expect(h.state.lifecycle, isA<FeedPaused>());
    final sample = h.samples.singleWhere((event) => event.stage == 'settled').id;
    expect(h.samples.where((event) => event.stage == 'failed').single.id, sample);
    assets.fail = false;
    h.controller.resumeAudio();
    await _drain();
    expect(h.state.lifecycle, isA<FeedPlaying>());
    expect(h.samples.where((event) => event.stage == 'settled'), hasLength(1));
    expect(h.samples.where((event) => event.stage == 'play_requested').single.id, sample);
  });
  test('B download barrier prevents recovery of A and starts B once ready', () async {
    final assets = _HeldAssets(cached: {'sha0'});
    final h = _Harness(assets: assets);
    addTearDown(h.close);
    await _drain();
    final tts = h.players.players['tts']!;
    expect(tts.isPlaying, isTrue);
    expect(tts.loaded!.localPath, '/cache/sha0');
    h.controller.onSwipeSettled(1, 1);
    await _drain();
    expect(h.state.lifecycle, isA<FeedBuffering>());
    final plays = tts.calls.where((call) => call == 'play').length;
    h.audio.source.add(AudioSessionEvent.interruptionBegan);
    h.audio.source.add(AudioSessionEvent.interruptionEnded);
    await _drain();
    expect(h.state.currentIndex, 1);
    expect(h.state.lifecycle, isA<FeedBuffering>());
    expect(tts.isPlaying, isFalse);
    expect(tts.calls.where((call) => call == 'play').length, plays);
    assets.completeFetch('sha1');
    await _drain();
    expect(tts.loaded!.localPath, '/cache/sha1');
    expect(tts.isPlaying, isTrue);
    expect(tts.calls.where((call) => call == 'play').length, plays + 1);
  });

  test('buffered exposures, cancellation, retry and controller recreation retain distinct samples', () async {
    final assets = _HeldAssets();
    final h = _Harness(assets: assets);
    await _drain();
    h.clock.advance(const Duration(milliseconds: 10));
    h.controller.onSwipeSettled(1, 1);
    h.clock.advance(const Duration(milliseconds: 90));
    h.controller.onSwipeSettled(2, 1);
    h.controller.onSwipeStarted();
    h.controller.dispatch(const SwipeCancelled());
    await _drain();
    final settled = h.samples.where((event) => event.stage == 'settled').toList();
    expect(settled.map((event) => event.ms), [0, 10, 100]);
    expect(settled.map((event) => event.id).toSet(), hasLength(3));
    assets.completeFetch('sha0');
    assets.completeFetch('sha1');
    await _drain();
    expect(h.samples.where((event) => event.stage == 'enter'), isEmpty);
    assets.completeFetch('sha2');
    await _drain();
    expect(h.samples.where((event) => event.stage == 'play_requested').single.id, settled.last.id);
    await h.controller.replay();
    expect(h.samples.where((event) => event.stage == 'settled'), hasLength(3));
    expect(h.samples.where((event) => event.stage == 'play_requested').map((event) => event.id).toSet(), {
      settled.last.id,
    });
    await h.close();
    final next = _Harness();
    addTearDown(next.close);
    await _drain();
    final nextId = next.samples.firstWhere((event) => event.stage == 'settled').id;
    expect(settled.map((event) => event.id), isNot(contains(nextId)));
  });

  test('S11 limit and request context survive capacity backpressure and lost responses', () async {
    final pages = _Pages()..loseFirst = true;
    final h = _Harness(pages: pages);
    addTearDown(h.close);
    await _drain();
    expect(h.state.lifecycle, isA<FeedError>());
    h.controller.retry();
    await _drain();
    expect(pages.contexts[0], pages.contexts[1]);
    for (var index = 1; index <= 60; index++) {
      if (index == 4) pages.loseContinuation = true;
      h.controller.onSwipeSettled(index, 1);
      await _drain();
      if (index == 4) {
        final lost = pages.contexts.last;
        h.controller.retryMore();
        await _drain();
        expect(pages.contexts.last, lost);
      }
      if (index == 14 && AppConfig.retainedFeedItems == 20) {
        expect(h.controller.prefetch.available, 9);
        expect(h.controller.prefetch.needsNextPage, isFalse);
        final count = pages.contexts.length;
        h.controller.retryMore();
        await _drain();
        expect(pages.contexts, hasLength(count));
      }
      expect(h.state.currentIndex, index);
      expect(h.state.items.length, lessThanOrEqualTo(AppConfig.retainedFeedItems));
      expect(h.state.error, isNull);
      expect(h.state.audioInterrupted, false);
    }
    expect(pages.contexts.map((context) => context.limit).toSet(), {10});
    expect(pages.contexts.skip(2).map((context) => context.session).toSet(), {'sess_test'});
    expect(pages.contexts.skip(2).every((context) => context.request == null && context.deck == null), isTrue);
  });

  for (final transition in ['stop', 'empty', 'error']) {
    for (final consumption in ['ACK', 'rejection', 'poison']) {
      test('ended favorite has no phantom pending after $transition and $consumption', () async {
        final feedback = consumption == 'rejection' ? _Rejected() : FakeFeedbackRepository();
        if (consumption == 'poison') {
          feedback
            ..failuresRemaining = 100
            ..failure = const ApiException(statusCode: 400, code: 'bad_request', message: 'Poison batch');
        }
        final h = _Harness(feedback: feedback);
        addTearDown(h.close);
        await _drain();
        h.controller.onStudyPageVisible(0, h.state.entries.first, generation: h.controller.viewportGeneration);
        h.clock.advance(const Duration(seconds: 1));
        h.controller.onDoubleTap(0);
        expect(h.controller.pendingFavorites.keys, ['card0']);
        switch (transition) {
          case 'stop':
            h.controller.stop();
          case 'empty':
            h.repository.emptyDeck = 'empty';
            h.controller.selectDeck('empty');
          case 'error':
            h.repository.failedDeck = 'error';
            h.controller.selectDeck('error');
        }
        await _drain();
        await h.uploader.flush(force: true);
        await _drain();
        if (consumption == 'poison') {
          expect(h.uploader.pending, hasLength(1));
          expect(h.controller.pendingFavorites.keys, ['card0']);
        } else {
          expect(h.uploader.pending, isEmpty);
          expect(h.controller.pendingFavorites, isEmpty);
        }
      });
    }
  }
}
