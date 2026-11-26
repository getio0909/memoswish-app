import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/domain/ports/audio_session.dart';
import 'package:memoswish/engine/audio/audio_coordinator.dart';

import '../support/audio_session.dart';

class _Session extends TestAudioSession {}

Future<void> _drain() => Future<void>.delayed(Duration.zero);

void main() {
  for (final cause in [
    AudioInterruptionCause.duck,
    AudioInterruptionCause.unconfirmedDuck,
    AudioInterruptionCause.mute,
  ]) {
    test('explicit resume overrides only an unconfirmed duck: $cause', () async {
      final session = _Session()..causes.add(cause);
      final audio = AudioCoordinator(session: session, onBlocked: (_) {}, onFailure: (_) {});
      addTearDown(() async {
        await audio.dispose();
        await session.close();
      });
      audio.setIntent(true);
      await _drain();
      expect(audio.blockers, {PlaybackBlocker.focus});
      audio.resumeExplicitly();
      await _drain();
      expect(audio.blocked, cause != AudioInterruptionCause.unconfirmedDuck);
      session.updates.add(
        AudioSessionSnapshot(epoch: session.epoch, revision: ++session.revision, granted: true, causes: {cause}),
      );
      await _drain();
      expect(audio.blocked, cause != AudioInterruptionCause.unconfirmedDuck);
      session.causes.clear();
      session.updates.add(AudioSessionSnapshot(epoch: session.epoch, revision: ++session.revision, granted: true));
      await _drain();
      expect(audio.blocked, isFalse);
      // 新的未确认原因不能复用已结束原因的绕过决定。
      session.updates.add(
        AudioSessionSnapshot(
          epoch: session.epoch,
          revision: ++session.revision,
          granted: true,
          causes: {AudioInterruptionCause.unconfirmedDuck},
        ),
      );
      expect(audio.blocked, isTrue);
      audio.resumeExplicitly();
      await _drain();
      expect(audio.blocked, isFalse);
      audio.setIntent(false);
      await _drain();
      session.causes.add(AudioInterruptionCause.unconfirmedDuck);
      audio.setIntent(true);
      await _drain();
      expect(audio.blocked, isTrue);
    });
  }
  test('ended epoch edges and snapshots cannot block or release a new session', () async {
    final session = _Session();
    final audio = AudioCoordinator(session: session, onBlocked: (_) {}, onFailure: (_) {});
    audio.setIntent(true);
    await _drain();
    final old = session.epoch;
    session.source.add(AudioSessionEvent.interruptionBegan);
    audio.setIntent(false);
    await _drain();
    expect(audio.blockers, isEmpty);
    session.causes.clear();
    audio.setIntent(true);
    await _drain();
    expect(audio.blocked, isFalse);
    session.updates.add(AudioSessionEdge(epoch: old, revision: 100, event: AudioSessionEvent.interruptionBegan));
    session.updates.add(
      AudioSessionSnapshot(
        epoch: old,
        revision: 101,
        granted: true,
        causes: {AudioInterruptionCause.focus},
        event: AudioSessionEvent.noisy,
      ),
    );
    expect(audio.blocked, isFalse);
    session.source.add(AudioSessionEvent.interruptionBegan);
    session.updates.add(AudioSessionEdge(epoch: old, revision: 102, event: AudioSessionEvent.interruptionEnded));
    expect(audio.blockers, {PlaybackBlocker.focus});
    session.source.add(AudioSessionEvent.interruptionEnded);
    await _drain();
    expect(audio.blocked, isFalse);
    await audio.dispose();
    await session.close();
  });
  test('reader blocker cannot clear background, noisy, interruption or retired ownership', () async {
    final session = _Session();
    final audio = AudioCoordinator(session: session, onBlocked: (_) {}, onFailure: (_) {});
    audio.beginCard(1);
    audio.setIntent(true, generation: 1);
    await _drain();
    audio.setReader(true);
    session.source.add(AudioSessionEvent.interruptionBegan);
    audio.setBackground(true);
    session.source.add(AudioSessionEvent.noisy);
    audio.setReader(false);
    session.source.add(AudioSessionEvent.interruptionEnded);
    audio.resumeExplicitly();
    await _drain();
    expect(audio.blockers, {PlaybackBlocker.background});
    expect(audio.canResume(1), isFalse);
    audio.setReader(true);
    audio.setBackground(false);
    await _drain();
    expect(audio.canResume(1), isFalse);
    audio.setReader(false);
    await _drain();
    expect(audio.canResume(1), isTrue);
    await audio.dispose();
    audio.setReader(false);
    expect(audio.state, AudioAdmissionState.retired);
    await session.close();
  });
  test('card generations own readiness separately from an active focus session', () async {
    final session = _Session();
    final coordinator = AudioCoordinator(session: session, onBlocked: (_) {}, onFailure: (_) {});
    coordinator.beginCard(1);
    await _drain();
    expect(coordinator.state, AudioAdmissionState.active);
    expect(coordinator.canResume(1), isFalse);
    coordinator.setIntent(true, generation: 1);
    expect(coordinator.canResume(1), isTrue);
    coordinator.beginCard(2);
    coordinator.setIntent(true, generation: 1);
    expect(coordinator.canResume(1), isFalse);
    expect(coordinator.canResume(2), isFalse);
    coordinator.setIntent(true, generation: 2);
    session.source.add(AudioSessionEvent.interruptionBegan);
    expect(coordinator.state, AudioAdmissionState.interrupted);
    expect(coordinator.canResume(2), isFalse);
    session.source.add(AudioSessionEvent.interruptionEnded);
    await _drain();
    expect(coordinator.canResume(2), isTrue);
    expect(session.activations, 1);
    await coordinator.dispose();
    expect(coordinator.state, AudioAdmissionState.retired);
    expect(coordinator.canResume(2), isFalse);
    await session.close();
  });
  test('late old gain cannot bypass new activation, background or noisy restrictions', () async {
    final session = _Session();
    final coordinator = AudioCoordinator(session: session, onBlocked: (_) {}, onFailure: (_) {});
    coordinator.beginCard(1);
    coordinator.setIntent(true, generation: 1);
    await _drain();
    session.source.add(AudioSessionEvent.interruptionBegan);
    session.source.add(AudioSessionEvent.noisy);
    coordinator.setBackground(true);
    coordinator.setIntent(false);
    coordinator.beginCard(2);
    coordinator.setIntent(true, generation: 2);
    session.source.add(AudioSessionEvent.interruptionEnded);
    await _drain();
    expect(coordinator.blockers, {PlaybackBlocker.background, PlaybackBlocker.explicitResume});
    expect(session.activations, 1);
    coordinator.setBackground(false);
    await _drain();
    expect(coordinator.blocked, isTrue);
    session.activation = Completer<bool>();
    coordinator.resumeExplicitly();
    await _drain();
    expect(coordinator.state, AudioAdmissionState.activating);
    session.source.add(AudioSessionEvent.interruptionEnded);
    expect(coordinator.canResume(2), isFalse);
    session.activation!.complete(true);
    await _drain();
    expect(coordinator.canResume(2), isTrue);
    expect(session.activations, 2);
    await coordinator.dispose();
    await session.close();
  });
  for (final lateEnd in [false, true]) {
    test('restart replaces OS causes from fresh snapshot, lateEnd=$lateEnd', () async {
      final session = _Session();
      final coordinator = AudioCoordinator(session: session, onBlocked: (_) {}, onFailure: (_) {});
      coordinator.setIntent(true);
      await _drain();
      session.source.add(AudioSessionEvent.interruptionBegan);
      coordinator.setIntent(false);
      coordinator.setIntent(true);
      if (lateEnd) session.source.add(AudioSessionEvent.interruptionEnded);
      await _drain();
      expect(coordinator.blocked, !lateEnd);
      expect(session.deactivations, 1);
      expect(session.activations, 2);
      if (!lateEnd) {
        expect(coordinator.blockers, {PlaybackBlocker.focus});
        session.source.add(AudioSessionEvent.interruptionEnded);
        await _drain();
        expect(coordinator.blocked, isFalse);
        expect(session.activations, 2);
      }
      await coordinator.dispose();
      await session.close();
    });
  }
  test('OS interruption begins and ends without playback intent', () async {
    final session = _Session();
    final coordinator = AudioCoordinator(session: session, onBlocked: (_) {}, onFailure: (_) {});
    session.source.add(AudioSessionEvent.interruptionBegan);
    coordinator.beginCard(1);
    coordinator.setIntent(true, generation: 1);
    await _drain();
    expect(coordinator.canResume(1), isFalse);
    expect(session.activations, 1);
    coordinator.setIntent(false);
    await _drain();
    session.source.add(AudioSessionEvent.interruptionEnded);
    expect(coordinator.blockers, isEmpty);
    coordinator.beginCard(2);
    coordinator.setIntent(true, generation: 2);
    await _drain();
    expect(coordinator.canResume(2), isTrue);
    await coordinator.dispose();
    await session.close();
  });
  for (final backgroundFirst in [true, false]) {
    test('background and focus compose, backgroundFirst=$backgroundFirst', () async {
      final session = _Session();
      final changes = <bool>[];
      final coordinator = AudioCoordinator(session: session, onBlocked: changes.add, onFailure: (_) {});
      coordinator.setIntent(true);
      await _drain();
      expect(coordinator.blocked, isFalse);
      if (backgroundFirst) coordinator.setBackground(true);
      session.source.add(AudioSessionEvent.interruptionBegan);
      session.source.add(AudioSessionEvent.interruptionBegan);
      if (!backgroundFirst) coordinator.setBackground(true);
      session.source.add(AudioSessionEvent.interruptionEnded);
      await _drain();
      expect(coordinator.blocked, isTrue);
      expect(session.deactivations, 0);
      coordinator.setBackground(false);
      await _drain();
      expect(coordinator.blocked, isFalse);
      expect(changes, [false, true, false]);
      expect(session.configurations, 1);
      await coordinator.dispose();
      await session.close();
    });
  }
  test('noisy and unknown ending require explicit foreground resume', () async {
    final session = _Session();
    final coordinator = AudioCoordinator(session: session, onBlocked: (_) {}, onFailure: (_) {});
    coordinator.setIntent(true);
    await _drain();
    for (final event in [AudioSessionEvent.noisy, AudioSessionEvent.unknownEnd, AudioSessionEvent.permanentLoss]) {
      session.source.add(event);
      session.source.add(AudioSessionEvent.interruptionEnded);
      coordinator.setBackground(true);
      coordinator.resumeExplicitly();
      await _drain();
      expect(coordinator.blocked, isTrue);
      coordinator.setBackground(false);
      await _drain();
      expect(coordinator.blocked, isFalse);
    }
    await coordinator.dispose();
    await session.close();
  });
  test('focus denial is observable and cannot start playback', () async {
    final session = _Session()..granted = false;
    final errors = <Object>[];
    final coordinator = AudioCoordinator(session: session, onBlocked: (_) {}, onFailure: errors.add);
    coordinator.setIntent(true);
    await _drain();
    expect(coordinator.blocked, isTrue);
    expect(errors.single.toString(), contains('Audio focus denied'));
    session.granted = true;
    coordinator.resumeExplicitly();
    await _drain();
    expect(coordinator.blocked, isFalse);
    await coordinator.dispose();
    await session.close();
  });
  test('late activation after background or retirement never grants playback', () async {
    final session = _Session()..activation = Completer<bool>();
    final changes = <bool>[];
    final coordinator = AudioCoordinator(session: session, onBlocked: changes.add, onFailure: (_) {});
    coordinator.setIntent(true);
    await _drain();
    coordinator.setBackground(true);
    final closing = coordinator.dispose();
    session.activation!.complete(true);
    await closing;
    expect(coordinator.blocked, isTrue);
    expect(changes, [true]);
    expect(session.deactivations, greaterThan(0));
    await session.close();
  });
}
