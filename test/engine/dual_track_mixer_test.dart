// 双轨混音器测试：TTS 重启、自动循环、BGM 策略（continue / switch_on_theme / silence）与闪避。

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/engine/audio/dual_track_mixer.dart';

import '../support/fakes.dart';

BgmBinding _bgm(String id, String theme, {BgmPolicy policy = BgmPolicy.continue_, double base = 0.6}) => BgmBinding(
  track: BgmTrack(
    id: id,
    title: id,
    asset: testAsset('bgm-$id', kind: 'bgm'),
    durationMs: 30000,
    bpm: 90,
    energy: 0.3,
    license: 'generated',
  ),
  policy: policy,
  themeKey: theme,
  baseVolume: base,
);

void main() {
  late FakeClock clock;
  late ManualScheduler scheduler;
  late FakePlayerFactory players;
  late DualTrackMixer mixer;
  late List<MixerEvent> events;

  Future<void> advance(Duration duration) async {
    scheduler.advance(duration);
    await Future<void>.delayed(Duration.zero);
  }

  FakeAudioTrackPlayer tts() => players.players['tts']!;
  FakeAudioTrackPlayer bgmA() => players.players['bgm-a']!;
  FakeAudioTrackPlayer bgmB() => players.players['bgm-b']!;

  setUp(() {
    clock = FakeClock();
    scheduler = ManualScheduler(clock);
    players = FakePlayerFactory();
    mixer = DualTrackMixer(
      playerFactory: players.call,
      clock: clock,
      scheduler: scheduler,
      resolveSource: (asset, {durationHint}) => AudioSourceSpec(
        uri: Uri.parse('http://x${asset.url}'),
        localPath: '/cache/${asset.sha256}',
        durationHint: durationHint,
        debugLabel: asset.sha256,
      ),
    );
    events = [];
    mixer.events.listen(events.add);
  });

  tearDown(() => mixer.dispose());

  group('decideBgm (pure)', () {
    test('no binding keeps current music', () {
      expect(decideBgm(bgmActive: true, currentThemeKey: 'a', next: null), isA<BgmKeep>());
    });
    test('starts when nothing is playing', () {
      expect(decideBgm(bgmActive: false, currentThemeKey: null, next: _bgm('x', 'a')), isA<BgmStart>());
    });
    test('continue never restarts', () {
      expect(decideBgm(bgmActive: true, currentThemeKey: 'a', next: _bgm('y', 'b')), isA<BgmKeep>());
    });
    test('switch_on_theme crossfades only when theme changes', () {
      final same = _bgm('y', 'a', policy: BgmPolicy.switchOnTheme);
      final other = _bgm('y', 'b', policy: BgmPolicy.switchOnTheme);
      expect(decideBgm(bgmActive: true, currentThemeKey: 'a', next: same), isA<BgmKeep>());
      expect(decideBgm(bgmActive: true, currentThemeKey: 'a', next: other), isA<BgmCrossfade>());
    });
    test('silence fades out active music', () {
      final s = _bgm('y', 'a', policy: BgmPolicy.silence);
      expect(decideBgm(bgmActive: true, currentThemeKey: 'a', next: s), isA<BgmSilence>());
      expect(decideBgm(bgmActive: false, currentThemeKey: null, next: s), isA<BgmKeep>());
    });
  });

  test('entering a card loads local TTS, starts speech and ducks BGM within 150ms', () async {
    // 先让 BGM 在无 TTS 的卡上淡入到基础音量
    await mixer.enterCard(testCard('c0', bgm: _bgm('focus', 'calm')));
    await advance(const Duration(milliseconds: 700));
    expect(bgmA().volume, closeTo(0.6, 1e-6));

    final card = testCard('c1', tts: testAsset('t1'), bgm: _bgm('focus', 'calm'));
    await mixer.enterCard(card);
    expect(tts().loaded!.isLocal, isTrue);
    expect(tts().isPlaying, isTrue);
    expect(bgmA().isPlaying, isTrue);
    expect(bgmA().loop, isTrue);
    expect(mixer.isSpeaking, isTrue);
    expect(events.whereType<TtsSpeechStarted>(), hasLength(1));

    // 闪避：150ms 内压到 20%~30%
    await advance(const Duration(milliseconds: 150));
    mixer.tick();
    await Future<void>.delayed(Duration.zero);
    expect(bgmA().volume, lessThanOrEqualTo(0.3 * 0.6 + 1e-6));
    expect(bgmA().volume, greaterThanOrEqualTo(0.2 * 0.6 - 1e-6));
  });

  test('TTS completion counts loops, releases ducking and auto-loops after the gap', () async {
    await mixer.enterCard(testCard('c1', tts: testAsset('t1'), bgm: _bgm('focus', 'calm')));
    await advance(const Duration(milliseconds: 700));
    final ducked = bgmA().volume;
    tts().complete();
    await Future<void>.delayed(Duration.zero);
    expect(mixer.isSpeaking, isFalse);
    expect(mixer.loopCount, 1);
    expect(events.whereType<TtsLoopCompleted>().single.loopCount, 1);

    // hold 120 + release 400 之后恢复到 base
    await advance(const Duration(milliseconds: 600));
    expect(bgmA().volume, greaterThan(ducked));
    expect(bgmA().volume, closeTo(0.6, 1e-6));

    // 循环间隔 1500ms 后再次朗读
    await advance(const Duration(milliseconds: 1000));
    await Future<void>.delayed(Duration.zero);
    expect(mixer.isSpeaking, isTrue);
    expect(tts().calls, contains('seek:0'));
    expect(events.whereType<TtsSpeechStarted>(), hasLength(2));
  });

  test('local pronunciation ducks BGM without reporting a narration loop', () async {
    await mixer.enterCard(testCard('word', bgm: _bgm('focus', 'calm')));
    await advance(const Duration(milliseconds: 700));
    final utterance = Completer<void>();
    final speech = mixer.withPronunciation(() => utterance.future);
    await advance(const Duration(milliseconds: 150));
    mixer.tick();
    await advance(Duration.zero);
    expect(bgmA().volume, closeTo(0.15, 1e-6));
    utterance.complete();
    await speech;
    await advance(const Duration(milliseconds: 550));
    expect(bgmA().volume, closeTo(0.6, 1e-6));
    expect(events.whereType<TtsLoopCompleted>(), isEmpty);
  });

  test('local pronunciation pauses narration and does not resume a departed card', () async {
    await mixer.enterCard(testCard('word', tts: testAsset('narration')));
    final began = Completer<void>();
    final utterance = Completer<void>();
    final speech = mixer.withPronunciation(() {
      began.complete();
      return utterance.future;
    });
    await began.future;
    expect(tts().isPlaying, isFalse);
    await mixer.leaveCard();
    utterance.complete();
    await speech;
    expect(tts().isPlaying, isFalse);
    expect(events.whereType<TtsLoopCompleted>(), isEmpty);
  });

  test('narration completed after a pronunciation pause counts as a full loop', () async {
    await mixer.enterCard(testCard('word', tts: testAsset('narration')));
    const position = Duration(milliseconds: 400);
    tts().emitPosition(position);
    await mixer.withPronunciation(() async {
      expect(tts().isPlaying, isFalse);
      expect(mixer.loopCount, 0);
    });
    expect(tts().isPlaying, isTrue);
    expect(tts().position, position);
    tts().complete();
    await advance(Duration.zero);
    expect(events.whereType<TtsLoopCompleted>().single.loopCount, 1);
  });

  test('switching cards restarts TTS and keeps BGM under continue policy', () async {
    await mixer.enterCard(testCard('c1', tts: testAsset('t1'), bgm: _bgm('focus', 'calm')));
    final loadsBefore = bgmA().calls.where((c) => c.startsWith('load')).length;
    await mixer.enterCard(testCard('c2', tts: testAsset('t2'), bgm: _bgm('other', 'calm')));
    expect(tts().loaded!.debugLabel, 't2');
    expect(tts().calls.where((c) => c == 'stop'), isNotEmpty);
    expect(bgmA().calls.where((c) => c.startsWith('load')).length, loadsBefore);
    expect(mixer.currentBgmTrackId, 'focus');
  });

  test('switch_on_theme crossfades to the second BGM slot', () async {
    await mixer.enterCard(testCard('c1', tts: testAsset('t1'), bgm: _bgm('focus', 'calm')));
    await advance(const Duration(milliseconds: 700));
    await mixer.enterCard(
      testCard(
        'c2',
        tts: testAsset('t2'),
        bgm: _bgm('hype', 'energetic', policy: BgmPolicy.switchOnTheme),
      ),
    );
    expect(mixer.currentBgmTrackId, 'hype');
    expect(bgmB().loaded!.debugLabel, 'bgm-hype');
    // 淡出完成后旧曲目停止
    await advance(const Duration(milliseconds: 700));
    expect(bgmA().calls.last, 'stop');
    expect(events.whereType<BgmChanged>().map((e) => e.trackId), ['focus', 'hype']);
  });

  test('silence policy fades BGM out', () async {
    await mixer.enterCard(testCard('c1', tts: testAsset('t1'), bgm: _bgm('focus', 'calm')));
    await advance(const Duration(milliseconds: 700));
    await mixer.enterCard(testCard('c2', bgm: _bgm('focus', 'calm', policy: BgmPolicy.silence)));
    await advance(const Duration(milliseconds: 700));
    expect(mixer.currentBgmTrackId, isNull);
    expect(bgmA().volume, 0);
  });

  test('mute silences both tracks; user BGM volume scales base volume', () async {
    await mixer.enterCard(testCard('c1', bgm: _bgm('focus', 'calm')));
    await advance(const Duration(milliseconds: 700));
    expect(bgmA().volume, closeTo(0.6, 1e-6));
    mixer.setUserBgmVolume(0.5);
    await Future<void>.delayed(Duration.zero);
    expect(bgmA().volume, closeTo(0.3, 1e-6));
    await mixer.setMuted(true);
    expect(bgmA().volume, 0);
    expect(tts().volume, 0);
  });

  test('pause / resume stops ticking and resumes interrupted speech', () async {
    await mixer.enterCard(testCard('c1', tts: testAsset('t1'), bgm: _bgm('focus', 'calm')));
    await mixer.pause();
    expect(tts().isPlaying, isFalse);
    expect(bgmA().isPlaying, isFalse);
    expect(scheduler.activeTasks, 0);
    await mixer.resume();
    expect(bgmA().isPlaying, isTrue);
    expect(mixer.isSpeaking, isTrue);
  });

  test('stale completion from a previous card does not leak into the new card', () async {
    await mixer.enterCard(testCard('c1', tts: testAsset('t1')));
    await mixer.enterCard(testCard('c2'));
    tts().complete();
    expect(mixer.loopCount, 0);
    expect(events.whereType<TtsLoopCompleted>(), isEmpty);
  });
}
