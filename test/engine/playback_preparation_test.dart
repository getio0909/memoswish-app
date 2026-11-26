import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/domain/entities/card.dart';
import 'package:memoswish/domain/ports/audio_track_player.dart';
import 'package:memoswish/engine/audio/dual_track_mixer.dart';
import 'package:memoswish/engine/audio/playback_preparation.dart';

import '../support/fakes.dart';

class _Backend extends FakeAudioTrackPlayer implements AudioBackendReadiness {
  _Backend() : super('native');
  Completer<void>? loading;
  Completer<void>? disposing;
  final enteredLoad = Completer<void>();
  final enteredDispose = Completer<void>();
  bool ready = true;
  @override
  bool get backendReady => ready;
  @override
  int? get decodedBytes => 4;
  @override
  Future<Duration?> load(AudioSourceSpec source) async {
    enteredLoad.complete();
    await loading?.future;
    return super.load(source);
  }

  @override
  Future<void> dispose() async {
    enteredDispose.complete();
    await disposing?.future;
    await super.dispose();
  }
}

AudioSourceSpec _source(String key) => AudioSourceSpec(
  uri: Uri.parse('https://unused.example/$key'),
  localPath: '/verified/$key',
  preparationKey: key,
  assetDigest: key,
  durationHint: const Duration(seconds: 1),
);
Future<void> _flush() => Future<void>.delayed(Duration.zero);

void main() {
  test('failed native handoff keeps the old reservation and rejects every replacement', () async {
    final generations = PlaybackPreparationGenerations();
    final backend = _FailedDisposal();
    final first = generations.open(playerFactory: (_) => backend, inspect: (_) async => 4);
    final track = first.createPlayer('tts');
    await track.load(_source('owned'));
    var allocated = 0;
    for (var i = 0; i < 3; i++) {
      final next = generations.open(
        playerFactory: (_) {
          allocated++;
          return _Backend();
        },
        inspect: (_) async => 4,
      );
      final replacement = next.createPlayer('tts');
      await expectLater(replacement.load(_source('replacement-$i')), throwsStateError);
      expect(next.stats.resources, 0);
      await replacement.dispose();
    }
    expect(allocated, 0);
    expect(first.stats.resources, 1);
    expect(first.stats.decodedBytes, 4);
    await expectLater(generations.dispose(), throwsStateError);
    await backend.closeStreams();
  });
  test('last logical track closes its factory and replacement waits for native disposal', () async {
    final generations = PlaybackPreparationGenerations();
    final backend = _Backend()..disposing = Completer<void>();
    final first = generations.open(playerFactory: (_) => backend, inspect: (_) async => 4);
    final track = first.createPlayer('tts');
    await track.load(_source('first'));
    final closing = track.dispose();
    await backend.enteredDispose.future;
    var created = 0;
    final second = generations.open(
      playerFactory: (_) {
        created++;
        return _Backend();
      },
      inspect: (_) async => 4,
    );
    final next = second.createPlayer('tts');
    final loading = next.load(_source('next'));
    await _flush();
    expect(created, 0);
    expect(first.stats.resources, 1);
    expect(first.stats.decodedBytes, 4);
    expect(second.stats.resources, 0);
    backend.disposing!.complete();
    await closing;
    await loading;
    expect(() => first.createPlayer('old'), throwsStateError);
    expect(first.stats.resources, 0);
    expect(created, 1);
    await next.dispose();
    await generations.dispose();
  });
  test('mixer constructor failure disposes each partially created logical track', () async {
    final players = <FakeAudioTrackPlayer>[];
    final clock = FakeClock();
    expect(
      () => DualTrackMixer(
        playerFactory: (name) {
          if (name == 'bgm-b') throw StateError('Injected construction failure');
          final player = FakeAudioTrackPlayer(name);
          players.add(player);
          return player;
        },
        resolveSource: (asset, {durationHint}) => _source(asset.sha256),
        clock: clock,
        scheduler: ManualScheduler(clock),
      ),
      throwsStateError,
    );
    await _flush();
    expect(players, hasLength(2));
    for (final player in players) {
      expect(player.calls.where((call) => call == 'dispose'), hasLength(1));
    }
  });

  test('lookahead preserves continue, adopts theme BGM and releases silence crossfade resources', () async {
    final backends = <_Backend>[];
    final pool = BoundedPlaybackPreparation(
      playerFactory: (_) {
        final b = _Backend();
        backends.add(b);
        return b;
      },
      inspect: (_) async => 4,
    );
    final clock = FakeClock();
    final scheduler = ManualScheduler(clock);
    final mixer = DualTrackMixer(
      playerFactory: pool.createPlayer,
      resolveSource: (asset, {durationHint}) => _source(asset.sha256),
      clock: clock,
      scheduler: scheduler,
      autoLoop: false,
    );
    BgmBinding music(String id, BgmPolicy policy) => BgmBinding(
      track: BgmTrack(
        id: id,
        title: id,
        asset: testAsset('bgm-$id'),
        durationMs: 30000,
        bpm: 90,
        energy: 0.3,
        license: 'generated',
      ),
      policy: policy,
      themeKey: id,
      baseVolume: 0.6,
    );
    final first = testCard('first', tts: testAsset('first'), bgm: music('old', BgmPolicy.continue_));
    final next = testCard('next', tts: testAsset('next'), bgm: music('unused', BgmPolicy.continue_));
    await mixer.enterCard(first, preparationIdentity: 'first');
    await mixer.prepareNext(next, 'next');
    expect(backends, hasLength(3));
    mixer.retainPreparation(next, 'next');
    await mixer.leaveCard();
    await mixer.enterCard(next, preparationIdentity: 'next');
    expect(mixer.currentBgmTrackId, 'old');
    expect(backends, hasLength(3));
    final switched = testCard('switch', tts: testAsset('switch'), bgm: music('new', BgmPolicy.switchOnTheme));
    await mixer.prepareNext(switched, 'switch');
    expect(backends, hasLength(5));
    mixer.retainPreparation(switched, 'switch');
    await mixer.leaveCard();
    await mixer.enterCard(switched, preparationIdentity: 'switch');
    expect(mixer.currentBgmTrackId, 'new');
    expect(backends, hasLength(5));
    scheduler.advance(mixer.crossfade * 2);
    await _flush();
    expect(pool.stats.resources, 2);
    final silence = testCard('silence', bgm: music('silence', BgmPolicy.silence));
    await mixer.prepareNext(silence, 'silence');
    await mixer.enterCard(silence, preparationIdentity: 'silence');
    scheduler.advance(mixer.crossfade * 2);
    await _flush();
    expect(pool.stats.resources, 0);
    expect(backends, hasLength(5));
    await mixer.dispose();
  });
  test('interruption synchronously revokes a native play waiting for device readiness', () async {
    final backend = _RevocableBackend();
    final pool = BoundedPlaybackPreparation(playerFactory: (_) => backend, inspect: (_) async => 4);
    final clock = FakeClock();
    final mixer = DualTrackMixer(
      playerFactory: pool.createPlayer,
      resolveSource: (asset, {durationHint}) => _source(asset.sha256),
      clock: clock,
      scheduler: ManualScheduler(clock),
    );
    final entering = mixer.enterCard(testCard('card', tts: testAsset('speech')));
    await backend.enteredPlay.future;
    final paused = mixer.pause();
    expect(backend.revoked, isTrue);
    backend.releasePlay.complete();
    await entering;
    await paused;
    expect(backend.calls, isNot(contains('play')));
    expect(mixer.loopCount, 0);
    await mixer.dispose();
  });
  test('one resource cannot be claimed by two logical playback owners', () async {
    final backend = _Backend();
    final pool = BoundedPlaybackPreparation(playerFactory: (_) => backend, inspect: (_) async => 4);
    final a = pool.createPlayer('a'), b = pool.createPlayer('b');
    await a.load(_source('same'));
    await expectLater(b.load(_source('same')), throwsStateError);
    await b.dispose();
    await a.play();
    expect(backend.isPlaying, isTrue);
    await a.dispose();
    expect(backend.calls.where((c) => c == 'dispose'), hasLength(1));
  });
  test('current TTS stops immediately while a different speculative native load is blocked', () async {
    final current = _Backend();
    final next = _Backend()..loading = Completer<void>();
    var created = 0;
    final pool = BoundedPlaybackPreparation(
      playerFactory: (_) => created++ == 0 ? current : next,
      inspect: (_) async => 4,
    );
    final track = pool.createPlayer('tts');
    await track.load(_source('current'));
    await track.play();
    pool.retain({'next'});
    final preparing = pool.prepare(_source('next'));
    await next.enteredLoad.future;
    final stopping = track.stop();
    expect(current.isPlaying, isFalse);
    expect(pool.stats.decodedBytes, 8);
    next.loading!.complete();
    await preparing;
    await stopping;
    await track.dispose();
    expect(pool.stats.resources, 0);
  });
  test('failed disposal keeps the reservation and fails closed without retry spin', () async {
    final backend = _FailedDisposal();
    final pool = BoundedPlaybackPreparation(playerFactory: (_) => backend, inspect: (_) async => 4);
    final track = pool.createPlayer('tts');
    await track.load(_source('held'));
    await expectLater(track.stop(), throwsStateError);
    expect(pool.stats.resources, 1);
    expect(pool.stats.decodedBytes, 4);
    await expectLater(pool.dispose(), throwsStateError);
    await backend.closeStreams();
  });
  test('verified, preparing, prepared and playing are distinct; adoption performs one load', () async {
    final backend = _Backend()..loading = Completer<void>();
    final pool = BoundedPlaybackPreparation(playerFactory: (_) => backend, inspect: (_) async => 4);
    final track = pool.createPlayer('tts');
    pool.retain({'delivery/rev/tts/digest'});
    final preparing = pool.prepare(_source('delivery/rev/tts/digest'));
    await backend.enteredLoad.future;
    expect(pool.readiness('delivery/rev/tts/digest'), AudioReadiness.preparing);
    expect(pool.stats.decodedBytes, 4);
    expect(backend.isPlaying, isFalse);
    backend.loading!.complete();
    await preparing;
    expect(pool.readiness('delivery/rev/tts/digest'), AudioReadiness.prepared);
    await track.load(_source('delivery/rev/tts/digest'));
    await track.setVolume(1);
    await track.play();
    expect(pool.readiness('delivery/rev/tts/digest'), AudioReadiness.playing);
    expect(backend.calls.where((c) => c.startsWith('load:')), hasLength(1));
    await track.dispose();
    expect(pool.stats.resources, 0);
    expect(pool.stats.decodedBytes, 0);
  });

  for (final transition in ['swipe', 'eviction', 'logout']) {
    test('late load after $transition cannot become prepared or play', () async {
      final backend = _Backend()..loading = Completer<void>();
      final pool = BoundedPlaybackPreparation(playerFactory: (_) => backend, inspect: (_) async => 4);
      pool.retain({'old'});
      final pending = pool.prepare(_source('old'));
      final rejected = expectLater(pending, throwsStateError);
      await backend.enteredLoad.future;
      final Future<void>? close;
      if (transition == 'swipe') {
        pool.retain({'new'});
        close = null;
      } else if (transition == 'eviction') {
        pool.invalidateAsset('old');
        close = null;
      } else {
        close = pool.dispose();
      }
      backend.loading!.complete();
      await rejected;
      await close;
      await _flush();
      expect(pool.stats.resources, 0);
      expect(pool.stats.decodedBytes, 0);
      expect(backend.calls, isNot(contains('play')));
      await pool.dispose();
    });
  }

  test('reservation and player count remain charged until native disposal completes', () async {
    final backend = _Backend()..disposing = Completer<void>();
    final pool = BoundedPlaybackPreparation(playerFactory: (_) => backend, inspect: (_) async => 32 * 1024 * 1024);
    pool.retain({'old'});
    await pool.prepare(_source('old'));
    pool.retain({});
    await backend.enteredDispose.future;
    expect(pool.stats.resources, 1);
    expect(pool.stats.retiring, 1);
    expect(pool.stats.decodedBytes, 32 * 1024 * 1024);
    backend.disposing!.complete();
    await pool.clear();
    expect(pool.stats.resources, 0);
    expect(pool.stats.decodedBytes, 0);
    await pool.dispose();
  });

  test('per-source and aggregate admission reject before allocating an extra backend', () async {
    final backends = <_Backend>[];
    var size = 32 * 1024 * 1024;
    final pool = BoundedPlaybackPreparation(
      playerFactory: (_) {
        final b = _Backend();
        backends.add(b);
        return b;
      },
      inspect: (_) async => size,
    );
    final a = pool.createPlayer('a'), b = pool.createPlayer('b'), c = pool.createPlayer('c');
    await a.load(_source('a'));
    await b.load(_source('b'));
    expect(pool.stats.decodedBytes, 64 * 1024 * 1024);
    await expectLater(c.load(_source('c')), throwsStateError);
    expect(backends, hasLength(2));
    size++;
    await expectLater(c.load(_source('oversized')), throwsStateError);
    expect(backends, hasLength(2));
    await Future.wait([a.dispose(), b.dispose(), c.dispose()]);
    expect(pool.stats.decodedBytes, 0);
  });

  test('one preparer, five total resources and at most two speculative requests', () async {
    final backends = <_Backend>[];
    final first = _Backend()..loading = Completer<void>();
    final pool = BoundedPlaybackPreparation(
      playerFactory: (_) {
        final b = backends.isEmpty ? first : _Backend();
        backends.add(b);
        return b;
      },
      inspect: (_) async => 4,
    );
    final tracks = [pool.createPlayer('tts'), pool.createPlayer('a'), pool.createPlayer('b')];
    final current = [for (var i = 0; i < 3; i++) tracks[i].load(_source('current-$i'))];
    await first.enteredLoad.future;
    pool.retain({'next-tts', 'next-bgm', 'too-far'});
    final next = [pool.prepare(_source('next-tts')), pool.prepare(_source('next-bgm'))];
    await expectLater(pool.prepare(_source('too-far')), throwsStateError);
    expect(pool.stats.resources, 5);
    expect(pool.stats.preparers, 1);
    expect(backends, hasLength(1));
    first.loading!.complete();
    await Future.wait([...current, ...next]);
    expect(pool.stats.resources, 5);
    await Future.wait(tracks.map((t) => t.dispose()));
    expect(pool.stats.resources, 0);
  });

  test('a completed load without backend readiness evidence is rejected', () async {
    final backend = _Backend()..ready = false;
    final pool = BoundedPlaybackPreparation(playerFactory: (_) => backend, inspect: (_) async => 4);
    final track = pool.createPlayer('tts');
    await expectLater(track.load(_source('not-ready')), throwsStateError);
    await track.dispose();
    expect(pool.stats.resources, 0);
    expect(backend.calls, isNot(contains('play')));
  });

  test('a different account owner never adopts identical preparation identity or digest', () async {
    final aBackends = <_Backend>[], bBackends = <_Backend>[];
    BoundedPlaybackPreparation make(List<_Backend> out) => BoundedPlaybackPreparation(
      playerFactory: (_) {
        final b = _Backend();
        out.add(b);
        return b;
      },
      inspect: (_) async => 4,
    );
    final a = make(aBackends), b = make(bBackends);
    a.retain({'same'});
    await a.prepare(_source('same'));
    final track = b.createPlayer('tts');
    await track.load(_source('same'));
    await a.dispose();
    await track.play();
    expect(bBackends.single.isPlaying, isTrue);
    expect(aBackends.single.calls, isNot(contains('play')));
    await track.dispose();
  });

  test('mixer adopts next TTS, revised or skipped delivery is not reused', () async {
    final backends = <_Backend>[];
    final pool = BoundedPlaybackPreparation(
      playerFactory: (_) {
        final b = _Backend();
        backends.add(b);
        return b;
      },
      inspect: (_) async => 4,
    );
    final clock = FakeClock();
    final mixer = DualTrackMixer(
      playerFactory: pool.createPlayer,
      resolveSource: (asset, {durationHint}) => _source(asset.sha256),
      clock: clock,
      scheduler: ManualScheduler(clock),
    );
    final one = testCard('one', tts: testAsset('one'));
    final two = testCard('two', tts: testAsset('two'));
    await mixer.enterCard(one, preparationIdentity: 'delivery-1');
    await mixer.prepareNext(two, 'delivery-2');
    expect(backends, hasLength(2));
    mixer.retainPreparation(two, 'delivery-2');
    await mixer.leaveCard();
    await mixer.enterCard(two, preparationIdentity: 'delivery-2');
    expect(backends, hasLength(2));
    await mixer.prepareNext(one, 'delivery-3');
    mixer.retainPreparation(one, 'revised-delivery-3');
    await mixer.leaveCard();
    await mixer.enterCard(one, preparationIdentity: 'revised-delivery-3');
    expect(backends, hasLength(4));
    await mixer.dispose();
    expect(pool.stats.resources, 0);
  });

  test('10000 swipes keep resources, bytes and native ownership bounded', () async {
    var live = 0, peak = 0;
    final pool = BoundedPlaybackPreparation(
      playerFactory: (_) {
        live++;
        if (live > peak) peak = live;
        return _CountingBackend(() => live--);
      },
      inspect: (_) async => 4,
    );
    final track = pool.createPlayer('tts');
    for (var i = 0; i < 10000; i++) {
      await track.stop();
      pool.retain({'next-$i'});
      await pool.prepare(_source('next-$i'));
      await track.load(_source('next-$i'));
      await track.play();
      expect(pool.stats.resources, 1);
      expect(pool.stats.decodedBytes, 4);
    }
    await track.dispose();
    expect(live, 0);
    expect(peak, 1);
  });
}

class _CountingBackend extends _Backend {
  _CountingBackend(this.onDispose);
  final void Function() onDispose;
  @override
  Future<void> dispose() async {
    await super.dispose();
    onDispose();
  }
}

class _FailedDisposal extends _Backend {
  @override
  Future<void> dispose() async => throw StateError('Native disposal failed');
  Future<void> closeStreams() => super.dispose();
}

class _RevocableBackend extends _Backend implements AudioPlaybackRevocation {
  final enteredPlay = Completer<void>();
  final releasePlay = Completer<void>();
  bool revoked = false;
  @override
  void revokePlayback() => revoked = true;
  @override
  Future<void> play() async {
    enteredPlay.complete();
    await releasePlay.future;
    if (!revoked) await super.play();
  }
}
