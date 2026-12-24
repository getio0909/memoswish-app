import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/domain/ports/audio_session.dart';
import 'package:memoswish/engine/lifecycle/feed_lifecycle.dart';
import 'package:memoswish/presentation/feed/feed_controller.dart';
import 'package:memoswish/presentation/privacy/privacy_controller.dart';
import 'package:memoswish/presentation/providers.dart';

import '../support/fakes.dart';

class _Assets extends FakeAssetRepository implements AssetReadinessSource {
  final invalidations = StreamController<String>.broadcast(sync: true);
  Future<void> close() => invalidations.close();
  @override
  Stream<String> get invalidatedAssets => invalidations.stream;
  @override
  AudioReadiness? assetStage(String digest) => AudioReadiness.verified;
}

class _Backend extends FakeAudioTrackPlayer implements AudioBackendReadiness {
  _Backend() : super('native');
  Completer<void>? disposing;
  @override
  Future<void> dispose() async {
    await disposing?.future;
    await super.dispose();
  }

  @override
  bool get backendReady => loaded != null;
  @override
  int get decodedBytes => 4;
}

class _HideApi extends MemoswishApi {
  _HideApi() : super(baseUrl: 'https://unused.example');
  @override
  Future<FeedPage> feed({String? sessionId, String? cursor, String? requestId, int? limit, String? deckId}) async =>
      testPage(10);
  @override
  Future<FeedPage> studyFeed(FeedQuery query, {bool practice = false}) => feed();
  @override
  Future<List<Deck>> decks() async => [];
  final entered = Completer<void>();
  final result = Completer<LearnerCardControl>();
  @override
  Future<LearnerCardControl> cardControl(String id) async =>
      LearnerCardControl(cardId: id, revision: 0, suspended: false);
  @override
  Future<LearnerCardControl> setCardControl(String id, CardControlCommand command) {
    entered.complete();
    return result.future;
  }
}

class _Harness {
  _Harness() {
    final clock = FakeClock();
    overrides = [
      studyAccessProvider.overrideWithValue(StudyAccess.confirmed),
      sessionStoreProvider.overrideWithValue(
        MemorySessionStore(
          session: Session(
            mode: ConnectionMode.selfHosted,
            baseUrl: 'https://unused.example',
            serverInfo: ServerInfo.fromJson(loadFixture('server-info.json')),
          ),
        ),
      ),
      clockProvider.overrideWithValue(clock),
      schedulerProvider.overrideWithValue(ManualScheduler(clock)),
      apiProvider.overrideWithValue(api),
      feedbackRepositoryProvider.overrideWithValue(FakeFeedbackRepository()),
      feedbackQueueStoreProvider.overrideWithValue(MemoryFeedbackQueueStore()),
      audioSessionProvider.overrideWithValue(SilentAudioSession()),
      audioBackendFactoryProvider.overrideWithValue((_) {
        final backend = _Backend();
        backends.add(backend);
        return backend;
      }),
      audioPayloadInspectorProvider.overrideWithValue((_) async => 4),
    ];
    container = ProviderContainer(overrides: [...overrides, assetRepositoryProvider.overrideWithValue(assets)]);
    subscription = container.listen(feedControllerProvider, (_, _) {});
  }
  final assets = _Assets();
  final api = _HideApi();
  final backends = <_Backend>[];
  late final List<Override> overrides;
  late final ProviderContainer container;
  late final ProviderSubscription<FeedViewState> subscription;
  FeedController get controller => container.read(feedControllerProvider.notifier);
  FeedViewState get state => container.read(feedControllerProvider);
  Future<void> close() async {
    await container.read(sessionResourcesProvider).retire();
    await container.read(feedbackUploaderProvider).dispose();
    subscription.close();
    container.dispose();
    await assets.close();
    api.close();
  }
}

void main() {
  test('editor snapshot invalidation and repeated rebuilds hand off the production preparation owner', () async {
    final h = _Harness();
    addTearDown(h.close);
    h.controller.start();
    await Future<void>.delayed(Duration.zero);
    final old = h.controller.mixer;
    final oldPool = old.preparation!;
    final barrier = Completer<void>();
    for (final backend in h.backends) {
      backend.disposing = barrier;
    }
    final count = h.backends.length;
    final oldReader = h.controller.openReader();
    // 与编辑器相同的 snapshot → repository → controller 依赖链。
    await h.container.read(feedSnapshotStoreProvider).retire();
    h.container.invalidate(feedSnapshotStoreProvider);
    h.controller.start();
    final replacement = h.controller.mixer;
    await Future<void>.delayed(Duration.zero);
    expect(replacement, isNot(same(old)));
    expect(replacement.preparation, isNot(same(oldPool)));
    expect(h.backends, hasLength(count));
    expect(replacement.preparation!.stats.resources, 0);
    expect(oldPool.stats.resources, greaterThan(0));
    oldReader();
    barrier.complete();
    await Future<void>.delayed(Duration.zero);
    expect(oldPool.stats.resources, 0);
    expect(h.state.items, isNotEmpty);
    for (var i = 0; i < 8; i++) {
      final previous = h.controller.mixer;
      h.container.invalidate(feedSnapshotStoreProvider);
      h.controller.start();
      await Future<void>.delayed(Duration.zero);
      expect(h.controller.mixer, isNot(same(previous)));
      expect(previous.preparation!.stats.resources, 0);
      expect(h.controller.audioPreparationStats!.resources, lessThanOrEqualTo(5));
      expect(h.controller.audioPreparationStats!.decodedBytes, lessThanOrEqualTo(64 * 1024 * 1024));
      expect(h.state.audioInterrupted, isFalse);
      expect(h.state.items, isNotEmpty);
    }
    expect(h.backends.where((b) => b.isPlaying).length, lessThanOrEqualTo(3));
  });

  for (final transition in ['retry', 'deck switch', 'stop/start']) {
    test('cache eviction releases prepared native resources after $transition', () async {
      final h = _Harness();
      addTearDown(h.close);
      h.controller.start();
      await Future<void>.delayed(Duration.zero);
      final mixer = h.controller.mixer;
      switch (transition) {
        case 'retry':
          h.controller.retry();
        case 'deck switch':
          h.controller.selectDeck('deck');
        case 'stop/start':
          h.controller.stop();
          h.controller.start();
      }
      await Future<void>.delayed(Duration.zero);
      expect(identical(h.controller.mixer, mixer), isTrue);
      final pool = h.controller.mixer.preparation!;
      // 在刷新后准备一个真实池资源，验证仓储事件确实到达原生释放边界。
      pool.retain({'evicted'});
      await pool.prepare(
        AudioSourceSpec(
          uri: Uri.parse('https://unused.example/evicted'),
          localPath: '/verified/evicted',
          preparationKey: 'evicted',
          assetDigest: 'evicted',
          durationHint: const Duration(seconds: 1),
        ),
      );
      final backend = h.backends.last;
      final bytes = pool.stats.decodedBytes;
      expect(pool.readiness('evicted'), AudioReadiness.prepared);
      h.assets.invalidations.add('evicted');
      await Future<void>.delayed(Duration.zero);
      expect(backend.calls.where((c) => c == 'dispose'), hasLength(1));
      expect(pool.readiness('evicted'), isNull);
      expect(pool.stats.decodedBytes, bytes - 4);
    });
  }

  for (final action in ['suspend', 'bury']) {
    test('reader closes exactly once after pending $action refresh', () async {
      final h = _Harness();
      addTearDown(h.close);
      h.controller.start();
      await Future<void>.delayed(Duration.zero);
      h.controller.onStudyPageVisible(0, h.state.entries.first, generation: h.controller.viewportGeneration);
      final cardId = h.controller.tracker.currentCardId!;
      final hiding = h.controller.hideCard(cardId, action, generation: h.controller.viewportGeneration);
      await Future<void>.delayed(Duration.zero);
      expect(h.api.entered.isCompleted, isTrue);
      final closeFirst = h.controller.openReader();
      final closeSecond = h.controller.openReader();
      final generation = h.controller.viewportGeneration;
      h.api.result.complete(
        LearnerCardControl(
          cardId: cardId,
          revision: 1,
          suspended: action == 'suspend',
          buriedUntil: action == 'bury' ? DateTime.utc(2026, 11, 12) : null,
        ),
      );
      await Future<void>.delayed(Duration.zero);
      await hiding;
      expect(h.controller.viewportGeneration, greaterThan(generation));
      expect(h.state.lifecycle, isA<FeedPaused>());
      closeFirst();
      closeFirst();
      await Future<void>.delayed(Duration.zero);
      expect(h.state.lifecycle, isA<FeedPaused>());
      closeSecond();
      await Future<void>.delayed(Duration.zero);
      expect(h.state.lifecycle, isA<FeedPlaying>());
      // 沿用现有自动重播间隔；推进注入时钟，不改变产品恢复时序。
      (h.container.read(schedulerProvider) as ManualScheduler).advance(h.controller.mixer.loopGap);
      await Future<void>.delayed(Duration.zero);
      expect(
        h.backends.any((b) => b.isPlaying),
        isTrue,
        reason: 'interrupted=${h.state.audioInterrupted}; backends=${h.backends.map((b) => b.calls)}',
      );
    });
  }

  test('retired owner events and reader callbacks cannot affect replacement resources', () async {
    final h = _Harness();
    addTearDown(h.close);
    h.controller.start();
    await Future<void>.delayed(Duration.zero);
    final oldMixer = h.controller.mixer;
    final closeOldReader = h.controller.openReader();
    await h.container.read(sessionResourcesProvider).retire();
    h.container.invalidate(feedSnapshotStoreProvider);
    final replacementAssets = _Assets();
    addTearDown(replacementAssets.close);
    h.container.updateOverrides([...h.overrides, assetRepositoryProvider.overrideWithValue(replacementAssets)]);
    h.controller.start();
    await Future<void>.delayed(Duration.zero);
    expect(identical(h.controller.mixer, oldMixer), isFalse);
    final closeNewReader = h.controller.openReader();
    closeOldReader();
    closeOldReader();
    h.assets.invalidations.add('sha0');
    await Future<void>.delayed(Duration.zero);
    expect(h.state.lifecycle, isA<FeedPaused>());
    closeNewReader();
    await Future<void>.delayed(Duration.zero);
    expect(h.state.lifecycle, isA<FeedPlaying>());
    expect(
      h.backends.any((b) => b.isPlaying),
      isTrue,
      reason: 'interrupted=${h.state.audioInterrupted}; backends=${h.backends.map((b) => b.calls)}',
    );
  });
}
