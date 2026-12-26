import 'dart:async';

import 'package:audio_session/audio_session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/data/audio/audio_session_adapter.dart';
import 'package:memoswish/domain/ports/audio_session.dart';
import 'package:memoswish/engine/audio/audio_coordinator.dart';

Future<void> _drain() => Future<void>.delayed(Duration.zero);

void main() {
  for (final restart in ['deck switch', 'retry', 'stop-start']) {
    test('Android transient loss then $restart reacquires after abandonment without obsolete gain', () async {
      final backend = _AndroidBackend();
      final failures = <Object>[];
      final audio = AudioCoordinator(
        session: PlatformAudioSession(backend: backend, isAndroid: true),
        onBlocked: (_) {},
        onFailure: failures.add,
      );
      audio.beginCard(1);
      audio.setIntent(true, generation: 1);
      await _drain();
      backend.lose();
      expect(audio.canResume(1), isFalse);
      audio.setIntent(false);
      if (restart != 'stop-start') {
        audio.beginCard(2);
        audio.setIntent(true, generation: 2);
      }
      // abandon 后系统恢复，不向已释放的请求发送 gain。
      backend.recoverOnAbandon = true;
      await _drain();
      expect(backend.abandons, 1);
      expect(backend.deliveredGains, 0);
      if (restart == 'stop-start') {
        audio.beginCard(2);
        audio.setIntent(true, generation: 2);
      }
      await _drain();
      expect(audio.canResume(2), isTrue);
      expect(backend.requests, 2);
      expect(failures, isEmpty);
      await audio.dispose();
      expect(backend.losses.hasListener, isFalse);
      await backend.close();
    });
  }
  test('Android fresh denial stays explicit; reader and background retain independent ownership', () async {
    final backend = _AndroidBackend();
    final errors = <Object>[];
    final audio = AudioCoordinator(
      session: PlatformAudioSession(backend: backend, isAndroid: true),
      onBlocked: (_) {},
      onFailure: errors.add,
    );
    audio.setIntent(true);
    await _drain();
    backend.lose();
    audio.setIntent(false);
    await _drain();
    expect(audio.blockers, isEmpty);
    audio.setIntent(true);
    await _drain();
    expect(errors.single.toString(), contains('Audio focus denied'));
    audio.resumeExplicitly();
    await _drain();
    expect(audio.blocked, isTrue);
    expect(errors, hasLength(2));
    backend.interrupted = false;
    audio.setReader(true);
    audio.setBackground(true);
    audio.resumeExplicitly();
    await _drain();
    expect(audio.blockers, {PlaybackBlocker.reader, PlaybackBlocker.background});
    audio.setReader(false);
    await _drain();
    expect(audio.blocked, isTrue);
    audio.setBackground(false);
    await _drain();
    expect(audio.blocked, isFalse);
    await audio.dispose();
    await backend.close();
  });
  for (final permanent in [false, true]) {
    test('Android activation snapshot includes in-flight loss, permanent=$permanent', () async {
      final response = Completer<bool>();
      final backend = _AndroidBackend()..response = response;
      final audio = AudioCoordinator(
        session: PlatformAudioSession(backend: backend, isAndroid: true),
        onBlocked: (_) {},
        onFailure: (_) {},
      );
      addTearDown(() async {
        await audio.dispose();
        await backend.close();
      });
      audio.setIntent(true);
      await _drain();
      backend.losses.add(
        AudioInterruptionEvent(true, permanent ? AudioInterruptionType.unknown : AudioInterruptionType.pause),
      );
      response.complete(true);
      await _drain();
      expect(audio.blocked, isTrue);
      if (permanent) {
        expect(audio.blockers, {PlaybackBlocker.explicitResume});
        expect(backend.registered, isFalse);
        backend.response = null;
        audio.resumeExplicitly();
        await _drain();
        expect(backend.requests, 2);
      } else {
        expect(audio.blockers, {PlaybackBlocker.focus});
        backend.recover();
        await _drain();
        expect(backend.requests, 1);
        expect(backend.deliveredGains, 1);
      }
      expect(audio.blocked, isFalse);
    });
  }
  test('a finished pronunciation cannot give back the sound the next card has already taken', () async {
    final backend = _AndroidBackend();
    final session = PlatformAudioSession(backend: backend, isAndroid: true);
    await session.configure();
    final pronunciation = await session.activate();
    final card = await session.activate();
    final abandons = backend.abandons;
    await session.deactivate(epoch: pronunciation.epoch);
    expect(backend.abandons, abandons);
    await session.deactivate(epoch: card.epoch);
    expect(backend.abandons, abandons + 1);
    await backend.close();
  });

  test('platform interruption mapping preserves transient and permanent semantics', () {
    for (final android in [false, true]) {
      for (final type in [AudioInterruptionType.pause, AudioInterruptionType.duck]) {
        expect(
          mapAudioInterruption(AudioInterruptionEvent(true, type), isAndroid: android),
          AudioSessionEvent.interruptionBegan,
        );
        expect(
          mapAudioInterruption(AudioInterruptionEvent(false, type), isAndroid: android),
          AudioSessionEvent.interruptionEnded,
        );
      }
      expect(
        mapAudioInterruption(AudioInterruptionEvent(true, AudioInterruptionType.unknown), isAndroid: android),
        android ? AudioSessionEvent.permanentLoss : AudioSessionEvent.interruptionBegan,
      );
      expect(
        mapAudioInterruption(AudioInterruptionEvent(false, AudioInterruptionType.unknown), isAndroid: android),
        AudioSessionEvent.unknownEnd,
      );
    }
  });
}

// 模拟 audio_session 的请求/放弃契约：放弃后没有可交付的 gain 监听者。
class _AndroidBackend implements PlatformAudioSessionBackend {
  final losses = StreamController<AudioInterruptionEvent>.broadcast(sync: true);
  @override
  Stream<AudioInterruptionEvent> get interruptions => losses.stream;
  final noises = StreamController<void>.broadcast(sync: true);
  Completer<bool>? response;
  bool registered = false;
  bool cachedRequest = false;
  bool interrupted = false;
  bool recoverOnAbandon = false;
  int requests = 0;
  int abandons = 0;
  int deliveredGains = 0;
  @override
  Stream<void> get noisy => noises.stream;
  @override
  Future<void> configure() async {}
  @override
  Future<bool> setActive(bool active) async {
    if (active) {
      requests++;
      if (cachedRequest) return true;
      cachedRequest = true;
      registered = !interrupted;
      return response == null ? registered : response!.future;
    }
    abandons++;
    registered = false;
    cachedRequest = false;
    if (recoverOnAbandon) recover();
    return true;
  }

  void lose() {
    interrupted = true;
    if (registered) losses.add(AudioInterruptionEvent(true, AudioInterruptionType.pause));
  }

  void recover() {
    interrupted = false;
    if (registered) {
      deliveredGains++;
      losses.add(AudioInterruptionEvent(false, AudioInterruptionType.pause));
    }
  }

  Future<void> close() async {
    await losses.close();
    await noises.close();
  }
}
