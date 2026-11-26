import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/engine/audio/dual_track_mixer.dart';

import '../support/fakes.dart';

BgmBinding _music(String id, {BgmPolicy policy = BgmPolicy.switchOnTheme}) => BgmBinding(
  track: BgmTrack(
    id: id,
    title: id,
    asset: testAsset(id),
    durationMs: 1000,
    bpm: 60,
    energy: 0.1,
    license: 'generated',
  ),
  themeKey: id,
  baseVolume: 0.5,
  policy: policy,
);

AudioSourceSpec _verified(String id) =>
    AudioSourceSpec(uri: Uri.parse('https://unused.example/$id'), localPath: '/verified/$id.wav', debugLabel: id);

void main() {
  test('slow BGM keeps its identity and obeys ducking volume silence and switching', () async {
    final clock = FakeClock();
    final scheduler = ManualScheduler(clock);
    final players = FakePlayerFactory();
    final entered = Completer<void>();
    final pending = Completer<AudioSourceSpec>();
    final mixer = DualTrackMixer(
      playerFactory: players.call,
      clock: clock,
      scheduler: scheduler,
      resolveSource: (asset, {durationHint}) {
        if (asset.sha256 == 'slow') {
          if (!entered.isCompleted) entered.complete();
          return pending.future;
        }
        return _verified(asset.sha256);
      },
    );
    addTearDown(mixer.dispose);
    final loading = mixer.enterCard(testCard('slow', bgm: _music('slow')));
    await entered.future;
    scheduler.advance(mixer.crossfade * 3);
    await Future<void>.delayed(Duration.zero);
    expect(players.players['bgm-a']!.loaded, isNull);
    pending.complete(_verified('slow'));
    await loading;
    final bgm = players.players['bgm-a']!;
    expect(mixer.currentBgmTrackId, 'slow');
    expect(bgm.isPlaying, true);
    expect(bgm.volume, 0);
    scheduler.advance(mixer.crossfade * 2);
    await Future<void>.delayed(Duration.zero);
    expect(bgm.volume, closeTo(0.5, 1e-6));
    mixer.setUserBgmVolume(0.5);
    await Future<void>.delayed(Duration.zero);
    expect(bgm.volume, closeTo(0.25, 1e-6));
    await mixer.enterCard(testCard('speech', tts: testAsset('tts')));
    scheduler.advance(const Duration(milliseconds: 150));
    await Future<void>.delayed(Duration.zero);
    expect(bgm.volume, lessThanOrEqualTo(0.25 * 0.3));
    await mixer.enterCard(testCard('silence', bgm: _music('silent', policy: BgmPolicy.silence)));
    scheduler.advance(mixer.crossfade * 2);
    await Future<void>.delayed(Duration.zero);
    expect(mixer.currentBgmTrackId, isNull);
    expect(bgm.isPlaying, false);
    expect(bgm.volume, 0);
    await mixer.enterCard(testCard('next', bgm: _music('next')));
    scheduler.advance(mixer.crossfade * 2);
    await Future<void>.delayed(Duration.zero);
    expect(mixer.currentBgmTrackId, 'next');
    await mixer.enterCard(testCard('switch', bgm: _music('switched')));
    scheduler.advance(mixer.crossfade * 2);
    await Future<void>.delayed(Duration.zero);
    expect(mixer.currentBgmTrackId, 'switched');
    expect(players.players['bgm-b']!.isPlaying, true);
    expect(bgm.isPlaying, false);
  });

  for (final transition in ['silence', 'switch', 'failure']) {
    test('slow incoming BGM after $transition cannot clear or restart a newer slot owner', () async {
      final clock = FakeClock();
      final scheduler = ManualScheduler(clock);
      final players = FakePlayerFactory();
      final entered = Completer<void>();
      final pending = Completer<AudioSourceSpec>();
      final mixer = DualTrackMixer(
        playerFactory: players.call,
        clock: clock,
        scheduler: scheduler,
        resolveSource: (asset, {durationHint}) {
          if (asset.sha256 == 'slow') {
            entered.complete();
            return pending.future;
          }
          return _verified(asset.sha256);
        },
      );
      addTearDown(mixer.dispose);
      await mixer.enterCard(testCard('first', bgm: _music('first')));
      scheduler.advance(mixer.crossfade * 2);
      await Future<void>.delayed(Duration.zero);
      final loading = mixer.enterCard(testCard('slow', bgm: _music('slow')));
      await entered.future;
      scheduler.advance(mixer.crossfade * 3);
      await Future<void>.delayed(Duration.zero);
      if (transition != 'failure') {
        await mixer.enterCard(
          testCard(
            'new',
            bgm: _music('new', policy: transition == 'silence' ? BgmPolicy.silence : BgmPolicy.switchOnTheme),
          ),
        );
        pending.complete(_verified('slow'));
      } else {
        pending.completeError(const FormatException('Asset integrity verification failed'));
      }
      await loading;
      scheduler.advance(mixer.crossfade * 2);
      await Future<void>.delayed(Duration.zero);
      expect(mixer.currentBgmTrackId, transition == 'switch' ? 'new' : isNull);
      expect(players.players.values.any((p) => p.loaded?.debugLabel == 'slow'), false);
      expect(players.players.values.where((p) => p.isPlaying).length, transition == 'switch' ? 1 : 0);
    });
  }

  for (final autoLoop in [false, true]) {
    for (final outcome in ['success', 'failure', 'swipe', 'stop']) {
      test('TTS readiness belongs to current card (autoLoop=$autoLoop, outcome=$outcome)', () async {
        final clock = FakeClock();
        final scheduler = ManualScheduler(clock);
        final players = FakePlayerFactory();
        final entered = Completer<void>();
        final pending = Completer<AudioSourceSpec>();
        final mixer = DualTrackMixer(
          playerFactory: players.call,
          clock: clock,
          scheduler: scheduler,
          autoLoop: autoLoop,
          resolveSource: (asset, {durationHint}) {
            if (asset.sha256 == 'new') {
              entered.complete();
              return pending.future;
            }
            return _verified(asset.sha256);
          },
        );
        addTearDown(mixer.dispose);
        await mixer.enterCard(testCard('old', tts: testAsset('old')));
        final tts = players.players['tts']!;
        await mixer.pause();
        final loading = mixer.enterCard(testCard('new', tts: testAsset('new')));
        await entered.future;
        tts.calls.clear();
        await mixer.resume();
        await mixer.replay();
        scheduler.advance(mixer.loopGap * 2);
        await Future<void>.delayed(Duration.zero);
        await Future<void>.delayed(Duration.zero);
        expect(tts.loaded!.localPath, '/verified/old.wav');
        expect(tts.isPlaying, false);
        expect(tts.calls, isNot(contains('play')));
        expect(mixer.isSpeaking, false);
        await mixer.pause();
        if (outcome == 'swipe') await mixer.enterCard(testCard('latest', tts: testAsset('latest')));
        if (outcome == 'stop') await mixer.stopAll();
        if (outcome == 'failure') {
          pending.completeError(const FormatException('Asset integrity verification failed'));
        } else {
          pending.complete(_verified('new'));
        }
        await loading;
        expect(tts.isPlaying, false);
        await mixer.resume();
        await mixer.replay();
        scheduler.advance(mixer.loopGap * 2);
        await Future<void>.delayed(Duration.zero);
        await Future<void>.delayed(Duration.zero);
        if (outcome == 'success' || outcome == 'swipe') {
          expect(tts.isPlaying, true);
          expect(tts.loaded!.debugLabel, outcome == 'success' ? 'new' : 'latest');
        } else {
          expect(tts.isPlaying, false);
          expect(tts.calls, isNot(contains('play')));
          expect(mixer.isSpeaking, false);
          expect(mixer.loopCount, 0);
        }
      });
    }
  }

  for (final bgm in [false, true]) {
    for (final transition in ['swipe', 'pause', 'stop', 'dispose', 'corrupt']) {
      test('verified ${bgm ? 'BGM' : 'TTS'} completion after $transition cannot play stale audio', () async {
        final clock = FakeClock();
        final scheduler = ManualScheduler(clock);
        final players = FakePlayerFactory();
        final entered = Completer<void>();
        final pending = Completer<AudioSourceSpec>();
        final mixer = DualTrackMixer(
          playerFactory: players.call,
          clock: clock,
          scheduler: scheduler,
          resolveSource: (asset, {durationHint}) {
            if (!entered.isCompleted) entered.complete();
            return pending.future;
          },
        );
        var card = testCard('old', tts: bgm ? null : testAsset('old'));
        if (bgm) {
          card = testCard(
            'old',
            bgm: BgmBinding(
              track: BgmTrack(
                id: 'old',
                title: 'old',
                asset: testAsset('old'),
                durationMs: 1000,
                bpm: 60,
                energy: 0.1,
                license: 'generated',
              ),
              themeKey: 'old',
              baseVolume: 0.5,
            ),
          );
        }
        final loading = mixer.enterCard(card);
        await entered.future;
        switch (transition) {
          case 'swipe':
            await mixer.enterCard(testCard('new'));
          case 'pause':
            await mixer.pause();
          case 'stop':
            await mixer.stopAll();
          case 'dispose':
            await mixer.dispose();
          case 'corrupt':
            break;
        }
        expect(players.players.values.every((p) => p.loaded == null), true);
        if (transition == 'corrupt') {
          pending.completeError(const FormatException('Asset integrity verification failed'));
        } else {
          pending.complete(
            AudioSourceSpec(uri: Uri.parse('https://foreign.example/unused'), localPath: '/verified/old.wav'),
          );
        }
        await loading;
        expect(players.players.values.every((p) => !p.calls.contains('play')), true);
        if (transition != 'pause') expect(players.players.values.every((p) => p.loaded == null), true);
        await mixer.dispose();
      });
    }
  }
}
