import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/engine/audio/dual_track_mixer.dart';

import '../support/fakes.dart';

class _NativePlayer extends FakeAudioTrackPlayer {
  _NativePlayer(super.name, this.blockStage);
  final String blockStage;
  final entered = Completer<void>();
  final release = Completer<void>();
  bool first = true;
  Future<void> _barrier(String stage) async {
    if (blockStage == stage && first) {
      first = false;
      entered.complete();
      await release.future;
    }
  }

  @override
  Future<Duration?> load(AudioSourceSpec source) async {
    await _barrier('load');
    return super.load(source);
  }

  @override
  Future<void> play() async {
    await _barrier('play');
    await super.play();
  }
}

void main() {
  test('volume tick storm coalesces without delaying interruption pause', () async {
    final clock = FakeClock();
    final scheduler = ManualScheduler(clock);
    final players = <String, _BlockedVolumePlayer>{};
    final mixer = DualTrackMixer(
      playerFactory: (name) => players[name] = _BlockedVolumePlayer(name),
      resolveSource: (asset, {durationHint}) =>
          AudioSourceSpec(uri: Uri.parse('https://unused.example'), localPath: '/verified'),
      clock: clock,
      scheduler: scheduler,
    );
    final binding = BgmBinding(
      track: BgmTrack(
        id: 'bgm',
        title: 'bgm',
        asset: testAsset('bgm'),
        durationMs: 30000,
        bpm: 90,
        energy: 0.3,
        license: 'generated',
      ),
      policy: BgmPolicy.continue_,
      themeKey: 'theme',
      baseVolume: 0.6,
    );
    await mixer.enterCard(testCard('card', bgm: binding));
    final bgm = players['bgm-a']!..block = true;
    scheduler.advance(const Duration(seconds: 10));
    await bgm.enteredVolume.future;
    expect(bgm.operations, 1);
    expect(mixer.pendingPlayerOperations, lessThanOrEqualTo(1));
    expect(bgm.peak, 1);
    await mixer.pause();
    expect(bgm.isPlaying, isFalse);
    bgm.releaseVolume.complete();
    await Future<void>.delayed(Duration.zero);
    expect(bgm.operations, lessThanOrEqualTo(2));
    expect(bgm.peak, 1);
    await mixer.dispose();
  });
  for (final stage in ['load', 'play']) {
    for (final transition in ['pause', 'stop', 'switch', 'dispose']) {
      test('late native $stage after $transition cannot revive an obsolete track', () async {
        final clock = FakeClock();
        final tts = _NativePlayer('tts', stage);
        final mixer = DualTrackMixer(
          playerFactory: (name) => name == 'tts' ? tts : FakeAudioTrackPlayer(name),
          resolveSource: (asset, {durationHint}) =>
              AudioSourceSpec(uri: Uri.parse('https://unused.example'), localPath: '/verified/${asset.sha256}'),
          clock: clock,
          scheduler: ManualScheduler(clock),
        );
        final old = mixer.enterCard(testCard('old', tts: testAsset('old')));
        await tts.entered.future;
        final Future<void> changed;
        switch (transition) {
          case 'pause':
            changed = mixer.pause();
          case 'stop':
            changed = mixer.stopAll();
          case 'switch':
            changed = mixer.enterCard(testCard('new', tts: testAsset('new'))).then((_) {});
          default:
            changed = mixer.dispose();
        }
        tts.release.complete();
        await old;
        await changed;
        expect(tts.isPlaying, transition == 'switch');
        if (transition == 'switch') expect(tts.loaded!.localPath, '/verified/new');
        expect(mixer.loopCount, 0);
        if (transition != 'dispose') await mixer.dispose();
      });
    }
  }
  test('interrupted tail is excluded from completed loops, fresh replay counts', () async {
    final clock = FakeClock();
    final players = FakePlayerFactory();
    final mixer = DualTrackMixer(
      playerFactory: players.call,
      resolveSource: (asset, {durationHint}) =>
          AudioSourceSpec(uri: Uri.parse('https://unused.example'), localPath: '/verified/source'),
      clock: clock,
      scheduler: ManualScheduler(clock),
    );
    await mixer.enterCard(testCard('card', tts: testAsset('tts')));
    await mixer.pause();
    players.players['tts']!.complete();
    expect(mixer.loopCount, 0);
    await mixer.resume();
    players.players['tts']!.complete();
    expect(mixer.loopCount, 0);
    await mixer.replay();
    players.players['tts']!.complete();
    expect(mixer.loopCount, 1);
    await mixer.dispose();
  });
}

class _BlockedVolumePlayer extends FakeAudioTrackPlayer {
  _BlockedVolumePlayer(super.name);
  bool block = false;
  int pending = 0;
  int peak = 0;
  int operations = 0;
  final enteredVolume = Completer<void>();
  final releaseVolume = Completer<void>();
  @override
  Future<void> setVolume(double value) async {
    if (block) {
      operations++;
      pending++;
      if (pending > peak) peak = pending;
      if (!enteredVolume.isCompleted) enteredVolume.complete();
      await releaseVolume.future;
      pending--;
    }
    await super.setVolume(value);
  }
}
