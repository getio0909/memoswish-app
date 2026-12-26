import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/data/audio/desktop_audio_session.dart';
import 'package:memoswish/domain/ports/audio_session.dart';
import 'package:memoswish/engine/audio/audio_coordinator.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final event in ['device added', 'device removed', 'device state', 'duplicate default', 'other role']) {
    test('Windows confirmed duck survives unrelated $event and explicit resume', () async {
      final native = _WindowsNativeProbe();
      final failures = <Object>[];
      final audio = AudioCoordinator(session: WindowsAudioSession(), onBlocked: (_) {}, onFailure: failures.add);
      addTearDown(() async {
        await audio.dispose();
        native.close();
      });
      audio.beginCard(1);
      audio.setIntent(true, generation: 1);
      await Future<void>.delayed(Duration.zero);
      await native.change(ducked: true);
      final epoch = native.epoch;
      await native.endpointEvent(event, defaultEndpoint: 'A');
      expect(native.registrations, 1);
      expect(native.epoch, epoch);
      expect(native.snapshot()['causes'], ['duck']);
      audio.resumeExplicitly();
      await Future<void>.delayed(Duration.zero);
      expect(audio.canResume(1), isFalse);
      expect(audio.blockers, {PlaybackBlocker.focus});
      // 不注入重复 duck 开始，只有真正 unduck 才恢复。
      await native.change(ducked: false);
      await Future<void>.delayed(Duration.zero);
      expect(audio.canResume(1), isTrue);
      expect(failures, isEmpty);
    });
  }
  for (final recovery in ['unduck', 'explicit resume']) {
    for (final policy in ['noisy', 'permanentLoss']) {
      test('Windows carried duck is unconfirmed after own-session change: $recovery $policy', () async {
        final native = _WindowsNativeProbe();
        final failures = <Object>[];
        final audio = AudioCoordinator(session: WindowsAudioSession(), onBlocked: (_) {}, onFailure: failures.add);
        addTearDown(() async {
          await audio.dispose();
          native.close();
        });
        audio.beginCard(1);
        audio.setIntent(true, generation: 1);
        await Future<void>.delayed(Duration.zero);
        await native.change(ducked: true, muted: true);
        final old = native.snapshot();
        if (policy == 'noisy') {
          await native.endpointEvent('default changed', defaultEndpoint: 'B');
        } else {
          await native.route(muted: false, event: policy);
        }
        expect(native.registrations, 2);
        expect(native.snapshot()['causes'], ['unconfirmedDuck']);
        expect(audio.canResume(1), isFalse);
        expect(audio.blockers, {PlaybackBlocker.focus, PlaybackBlocker.explicitResume});
        await native.emit({...old, 'revision': 100});
        expect(audio.canResume(1), isFalse);
        if (recovery == 'unduck') {
          await native.change(ducked: false);
          expect(audio.blockers, {PlaybackBlocker.explicitResume});
        }
        audio.setReader(true);
        audio.setBackground(true);
        audio.resumeExplicitly();
        expect(audio.blockers, {PlaybackBlocker.reader, PlaybackBlocker.background});
        audio.setReader(false);
        audio.setBackground(false);
        await Future<void>.delayed(Duration.zero);
        expect(audio.canResume(1), isTrue);
        if (recovery == 'explicit resume') {
          // 完整快照中的 mute 仍独立生效，unmute 不能把已绕过的原因重新加回。
          await native.change(muted: true);
          audio.resumeExplicitly();
          expect(audio.blockers, {PlaybackBlocker.focus});
          await native.change(muted: false);
          await Future<void>.delayed(Duration.zero);
          expect(audio.canResume(1), isTrue);
          // 新注册撤销旧绕过；当前注册的新 duck 回调再次确认，不能再绕过。
          await native.route(muted: false);
          expect(audio.blockers, {PlaybackBlocker.focus, PlaybackBlocker.explicitResume});
          audio.resumeExplicitly();
          await Future<void>.delayed(Duration.zero);
          expect(audio.canResume(1), isTrue);
          await native.change(ducked: true);
          expect(native.snapshot()['causes'], ['duck']);
          audio.resumeExplicitly();
          expect(audio.canResume(1), isFalse);
          await native.change(ducked: false);
          await Future<void>.delayed(Duration.zero);
          expect(audio.canResume(1), isTrue);
        }
        expect(failures, isEmpty);
      });
    }
  }
  test('Windows carried duck remains in the next activation after a stopped route change', () async {
    final native = _WindowsNativeProbe();
    final audio = AudioCoordinator(session: WindowsAudioSession(), onBlocked: (_) {}, onFailure: (_) {});
    addTearDown(() async {
      await audio.dispose();
      native.close();
    });
    audio.setIntent(true);
    await Future<void>.delayed(Duration.zero);
    await native.change(ducked: true);
    audio.setIntent(false);
    await Future<void>.delayed(Duration.zero);
    await native.route(muted: false);
    audio.setIntent(true);
    await Future<void>.delayed(Duration.zero);
    expect(audio.blockers, {PlaybackBlocker.focus, PlaybackBlocker.explicitResume});
    audio.resumeExplicitly();
    await Future<void>.delayed(Duration.zero);
    expect(audio.blocked, isFalse);
    expect(native.snapshot()['causes'], ['unconfirmedDuck']);
    await native.change(ducked: false);
    expect(native.snapshot()['causes'], isEmpty);
  });
  for (final restart in ['deck switch', 'retry', 'stop-start']) {
    test('Windows ongoing duck blocks $restart until native recovery', () async {
      final native = _WindowsNativeProbe();
      final failures = <Object>[];
      final audio = AudioCoordinator(session: WindowsAudioSession(), onBlocked: (_) {}, onFailure: failures.add);
      addTearDown(() async {
        await audio.dispose();
        native.close();
      });
      audio.beginCard(1);
      audio.setIntent(true, generation: 1);
      await Future<void>.delayed(Duration.zero);
      expect(audio.canResume(1), isTrue);
      await native.change(ducked: true);
      expect(audio.canResume(1), isFalse);
      audio.setIntent(false);
      if (restart == 'stop-start') await Future<void>.delayed(Duration.zero);
      audio.beginCard(2);
      audio.setIntent(true, generation: 2);
      audio.resumeExplicitly();
      await native.change(ducked: true);
      await Future<void>.delayed(Duration.zero);
      expect(audio.blockers, {PlaybackBlocker.focus});
      expect(audio.canResume(2), isFalse);
      expect(native.activations, 2);
      await native.change(ducked: false);
      await Future<void>.delayed(Duration.zero);
      expect(audio.canResume(2), isTrue);
      expect(native.activations, 2);
      expect(failures, isEmpty);
    });
  }
  for (final replacementMuted in [false, true]) {
    for (final recovery in ['explicit resume', 'retry', 'stop-start']) {
      test('Windows muted endpoint A -> B snapshot: muted=$replacementMuted recovery=$recovery', () async {
        final native = _WindowsNativeProbe();
        final failures = <Object>[];
        final audio = AudioCoordinator(session: WindowsAudioSession(), onBlocked: (_) {}, onFailure: failures.add);
        addTearDown(() async {
          await audio.dispose();
          native.close();
        });
        audio.beginCard(1);
        audio.setIntent(true, generation: 1);
        await Future<void>.delayed(Duration.zero);
        await native.change(muted: true);
        final old = native.snapshot();
        expect(audio.blockers, {PlaybackBlocker.focus});
        await native.route(muted: replacementMuted, ducked: false);
        expect(audio.blockers, {PlaybackBlocker.explicitResume, if (replacementMuted) PlaybackBlocker.focus});
        // 旧 endpoint 的开始与结束都不能覆盖 B 的权威状态或撤销显式恢复。
        await native.emit({...old, 'revision': 100, 'causes': <String>[]});
        await native.emit({
          ...old,
          'revision': 101,
          'causes': ['mute'],
        });
        audio.setReader(true);
        if (recovery != 'explicit resume') {
          audio.setIntent(false);
          if (recovery == 'stop-start') await Future<void>.delayed(Duration.zero);
          audio.beginCard(2);
          audio.setIntent(true, generation: 2);
        }
        audio.resumeExplicitly();
        await Future<void>.delayed(Duration.zero);
        expect(audio.blocked, isTrue);
        expect(audio.blockers, contains(PlaybackBlocker.reader));
        audio.setReader(false);
        await Future<void>.delayed(Duration.zero);
        final card = recovery == 'explicit resume' ? 1 : 2;
        expect(audio.canResume(card), !replacementMuted);
        if (replacementMuted) {
          expect(audio.blockers, {PlaybackBlocker.focus});
          await native.change(muted: false);
          await Future<void>.delayed(Duration.zero);
          expect(audio.canResume(card), isTrue);
        }
        expect(failures, isEmpty);
      });
    }
  }
  test('Windows route while epoch is ended preserves explicit recovery in next snapshot', () async {
    final native = _WindowsNativeProbe();
    final audio = AudioCoordinator(session: WindowsAudioSession(), onBlocked: (_) {}, onFailure: (_) {});
    addTearDown(() async {
      await audio.dispose();
      native.close();
    });
    audio.setIntent(true);
    await Future<void>.delayed(Duration.zero);
    await native.change(muted: true);
    audio.setIntent(false);
    await Future<void>.delayed(Duration.zero);
    await native.route(muted: false, ducked: false);
    expect(audio.blockers, isEmpty);
    audio.setIntent(true);
    await Future<void>.delayed(Duration.zero);
    expect(audio.blockers, {PlaybackBlocker.explicitResume});
    audio.resumeExplicitly();
    await Future<void>.delayed(Duration.zero);
    expect(audio.blocked, isFalse);
  });
  test('Windows route snapshot supersedes a late activation response from endpoint A', () async {
    final response = Completer<Map<String, Object?>>();
    final native = _WindowsNativeProbe()
      ..muted = true
      ..activation = response;
    final audio = AudioCoordinator(session: WindowsAudioSession(), onBlocked: (_) {}, onFailure: (_) {});
    addTearDown(() async {
      await audio.dispose();
      native.close();
    });
    audio.setIntent(true);
    await Future<void>.delayed(Duration.zero);
    final old = native.snapshot();
    await native.route(muted: false, ducked: false);
    native.activation = null;
    response.complete(old);
    await Future<void>.delayed(Duration.zero);
    expect(audio.blockers, {PlaybackBlocker.explicitResume});
    audio.resumeExplicitly();
    await Future<void>.delayed(Duration.zero);
    expect(audio.blocked, isFalse);
  });
  for (final muteFirst in [false, true]) {
    for (final unmuteFirst in [false, true]) {
      test('Windows activation snapshot respects overlap: muteFirst=$muteFirst unmuteFirst=$unmuteFirst', () async {
        final native = _WindowsNativeProbe()..ducked = true;
        if (muteFirst) {
          native.ducked = false;
          native.muted = true;
        }
        final failures = <Object>[];
        final grants = <bool>[];
        final audio = AudioCoordinator(session: WindowsAudioSession(), onBlocked: grants.add, onFailure: failures.add);
        addTearDown(() async {
          await audio.dispose();
          native.close();
        });
        // 无开始事件，激活响应必须在授予播放前补齐当前原生状态。
        audio.beginCard(1);
        audio.setIntent(true, generation: 1);
        await Future<void>.delayed(Duration.zero);
        expect(audio.blockers, {PlaybackBlocker.focus});
        expect(audio.canResume(1), isFalse);
        expect(grants, [true]);
        await native.change(ducked: true, muted: true);
        audio.setIntent(false);
        await Future<void>.delayed(Duration.zero);
        audio.beginCard(2);
        audio.setIntent(true, generation: 2);
        await native.change(muted: unmuteFirst ? false : null, ducked: unmuteFirst ? null : false);
        await Future<void>.delayed(Duration.zero);
        expect(audio.canResume(2), isFalse);
        expect(audio.blockers, {PlaybackBlocker.focus});
        audio.setReader(true);
        audio.setBackground(true);
        await native.change(muted: false, ducked: false);
        await Future<void>.delayed(Duration.zero);
        expect(audio.blockers, {PlaybackBlocker.reader, PlaybackBlocker.background});
        expect(audio.canResume(2), isFalse);
        audio.setReader(false);
        await Future<void>.delayed(Duration.zero);
        expect(audio.canResume(2), isFalse);
        audio.setBackground(false);
        await Future<void>.delayed(Duration.zero);
        expect(audio.canResume(2), isTrue);
        // 每张卡的请求各自报告一次结果，第二张仍被占用时也要通知。
        expect(grants, [true, true, false]);
        expect(failures, isEmpty);
      });
    }
  }
  for (final wasInterrupted in [false, true]) {
    test('Windows newer native edge supersedes an in-flight snapshot: wasInterrupted=$wasInterrupted', () async {
      final response = Completer<Map<String, Object?>>();
      final native = _WindowsNativeProbe()
        ..ducked = wasInterrupted
        ..activation = response;
      final failures = <Object>[];
      final audio = AudioCoordinator(session: WindowsAudioSession(), onBlocked: (_) {}, onFailure: failures.add);
      addTearDown(() async {
        await audio.dispose();
        native.close();
      });
      audio.beginCard(1);
      audio.setIntent(true, generation: 1);
      await Future<void>.delayed(Duration.zero);
      expect(native.activations, 1);
      await native.change(ducked: !wasInterrupted);
      native.activation = null;
      response.complete({
        'granted': true,
        'epoch': 1,
        'revision': 0,
        'causes': [if (wasInterrupted) 'duck'],
      });
      await Future<void>.delayed(Duration.zero);
      expect(audio.canResume(1), wasInterrupted);
      if (!wasInterrupted) {
        await native.change(ducked: false);
        await Future<void>.delayed(Duration.zero);
        expect(audio.canResume(1), isTrue);
      }
      expect(failures, isEmpty);
    });
  }
  test('Windows registration failure recovers on explicit retry with the same live event sink', () async {
    const methods = MethodChannel('memoswish/audio_session');
    const events = MethodChannel('memoswish/audio_session/events');
    const codec = StandardMethodCodec();
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    var unavailable = true;
    var registered = false;
    var listening = false;
    var listens = 0;
    var activations = 0;
    var configurations = 0;
    Future<void> emit(Object? value, {bool error = false}) async {
      final done = Completer<void>();
      await messenger.handlePlatformMessage(
        events.name,
        error
            ? codec.encodeErrorEnvelope(code: 'audio_events_unavailable', message: 'Windows audio events unavailable')
            : codec.encodeSuccessEnvelope(value),
        (_) => done.complete(),
      );
      await done.future;
    }

    messenger.setMockMethodCallHandler(events, (call) async {
      if (call.method == 'listen') {
        listens++;
        listening = true;
        registered = !unavailable;
        // 原生失败发送 stream error，但保留 sink；configure 随后重试注册。
        if (!registered) scheduleMicrotask(() => unawaited(emit(null, error: true)));
      } else if (call.method == 'cancel') {
        listening = registered = false;
      }
      return null;
    });
    messenger.setMockMethodCallHandler(methods, (call) async {
      switch (call.method) {
        case 'configure':
          configurations++;
          return registered = listening && !unavailable;
        case 'activate':
          activations++;
          return {'granted': listening && registered, 'epoch': activations, 'revision': 0, 'causes': <String>[]};
        case 'deactivate':
          return null;
      }
      throw StateError('Unexpected native call');
    });
    final failures = <Object>[];
    final audio = AudioCoordinator(session: WindowsAudioSession(), onBlocked: (_) {}, onFailure: failures.add);
    addTearDown(() async {
      await audio.dispose();
      messenger.setMockMethodCallHandler(methods, null);
      messenger.setMockMethodCallHandler(events, null);
    });
    audio.beginCard(1);
    audio.setIntent(true, generation: 1);
    await Future<void>.delayed(Duration.zero);
    expect(failures, isNotEmpty);
    expect(audio.canResume(1), isFalse);
    expect(activations, 0);
    unavailable = false;
    audio.resumeExplicitly();
    await Future<void>.delayed(Duration.zero);
    expect(configurations, 2);
    expect(listens, 1);
    expect(audio.canResume(1), isTrue);
    await emit({
      'granted': true,
      'epoch': 1,
      'revision': 1,
      'causes': ['duck'],
    });
    expect(audio.canResume(1), isFalse);
    await emit({'granted': true, 'epoch': 1, 'revision': 2, 'causes': <String>[]});
    await Future<void>.delayed(Duration.zero);
    expect(audio.canResume(1), isTrue);
    expect(activations, 1);
  });
  test('an initial missing event backend can be retried after the dependency recovers', () async {
    var unavailable = true;
    final monitor = _AudioProcess();
    final session = LinuxAudioSession(
      launch: (arguments) async {
        if (arguments.singleOrNull == 'subscribe') {
          if (unavailable) throw const ProcessException('pactl', ['subscribe'], 'Unavailable');
          return monitor;
        }
        return _AudioProcess(
          arguments.first == 'get-default-sink' ? 'test-sink' : '[{"name":"test-sink","mute":false}]',
        );
      },
    );
    final listener = session.events.listen((_) {});
    await expectLater(session.configure(), throwsStateError);
    unavailable = false;
    await session.configure();
    expect((await session.activate()).granted, isTrue);
    await listener.cancel();
    await session.deactivate();
    expect(monitor.killed, isTrue);
  });
  test('explicit recovery reattaches a lost subscription and retirement drains owned processes', () async {
    final monitors = <_AudioProcess>[];
    final queries = <_AudioProcess>[];
    final session = LinuxAudioSession(
      launch: (arguments) async {
        if (arguments.singleOrNull == 'subscribe') {
          final process = _AudioProcess();
          monitors.add(process);
          return process;
        }
        final process = _AudioProcess(
          arguments.first == 'get-default-sink' ? 'test-sink' : '[{"name":"test-sink","mute":false}]',
        );
        queries.add(process);
        return process;
      },
    );
    final events = <AudioSessionUpdate>[];
    final listener = session.events.listen(events.add);
    await session.configure();
    expect((await session.activate()).granted, isTrue);
    monitors.single.kill();
    await Future<void>.delayed(Duration.zero);
    expect(events.whereType<AudioSessionEdge>().map((e) => e.event), contains(AudioSessionEvent.permanentLoss));
    expect((await session.activate()).granted, isTrue);
    expect(monitors, hasLength(2));
    await listener.cancel();
    await session.deactivate();
    expect(monitors.every((p) => p.killed), isTrue);
    expect(queries.every((p) => p.killed), isTrue);
    expect((await session.activate()).granted, isFalse);
  });

  test('Linux epoch restart snapshots mute and preserves stopped-route explicit recovery', () async {
    var route = 'headphones';
    var muted = false;
    final monitor = _AudioProcess();
    final session = LinuxAudioSession(
      launch: (arguments) async {
        if (arguments.singleOrNull == 'subscribe') return monitor;
        return _AudioProcess(
          arguments.first == 'get-default-sink'
              ? route
              : jsonEncode([
                  {'name': route, 'mute': muted},
                ]),
        );
      },
    );
    final errors = <Object>[];
    final audio = AudioCoordinator(session: session, onBlocked: (_) {}, onFailure: errors.add);
    addTearDown(audio.dispose);
    audio.setIntent(true);
    await Future<void>.delayed(Duration.zero);
    expect(audio.blocked, isFalse);
    muted = true;
    monitor._out.add(utf8.encode("Event 'change' on sink #1\n"));
    await Future<void>.delayed(Duration.zero);
    expect(audio.blockers, {PlaybackBlocker.focus});
    audio.setIntent(false);
    audio.setIntent(true);
    await Future<void>.delayed(Duration.zero);
    expect(audio.blockers, {PlaybackBlocker.focus});
    muted = false;
    monitor._out.add(utf8.encode("Event 'change' on sink #1\n"));
    await Future<void>.delayed(Duration.zero);
    expect(audio.blocked, isFalse);
    audio.setIntent(false);
    await Future<void>.delayed(Duration.zero);
    route = 'speaker';
    monitor._out.add(utf8.encode("Event 'change' on server #1\n"));
    await Future<void>.delayed(Duration.zero);
    audio.setIntent(true);
    await Future<void>.delayed(Duration.zero);
    expect(audio.blockers, {PlaybackBlocker.explicitResume});
    audio.resumeExplicitly();
    await Future<void>.delayed(Duration.zero);
    expect(audio.blocked, isFalse);
    expect(errors, isEmpty);
  });
  test('oversized OS snapshot fails closed without exposing a partial device list', () async {
    final monitor = _AudioProcess();
    final session = LinuxAudioSession(
      launch: (arguments) async {
        if (arguments.singleOrNull == 'subscribe') return monitor;
        return _AudioProcess(arguments.first == 'get-default-sink' ? 'test-sink' : ' ' * (256 * 1024 + 1));
      },
    );
    final listener = session.events.listen((_) {});
    await expectLater(session.configure(), throwsStateError);
    await listener.cancel();
    await session.deactivate();
    expect(monitor.killed, isTrue);
  });
  test('route changes, disappearing outputs and mute interruptions have distinct recovery rules', () {
    const initial = LinuxAudioSnapshot('headphones/port', true, false);
    expect(linuxAudioChanges(null, initial), isEmpty);
    expect(linuxAudioChanges(initial, const LinuxAudioSnapshot('speaker/port', true, false)), [
      AudioSessionEvent.noisy,
    ]);
    expect(linuxAudioChanges(initial, const LinuxAudioSnapshot('headphones/port', false, false)), [
      AudioSessionEvent.noisy,
    ]);
    expect(linuxAudioChanges(initial, const LinuxAudioSnapshot('headphones/port', true, true)), [
      AudioSessionEvent.interruptionBegan,
    ]);
    expect(linuxAudioChanges(const LinuxAudioSnapshot('headphones/port', true, true), initial), [
      AudioSessionEvent.interruptionEnded,
    ]);
  });
  test('PulseAudio profile rejects missing sinks and unavailable active ports', () {
    expect(LinuxAudioSnapshot.parse('missing', '[]').available, isFalse);
    expect(
      LinuxAudioSnapshot.parse(
        'sink',
        '[{"name":"sink","mute":true,"active_port":"headphones","ports":[{"name":"headphones","availability":"not available"}]}]',
      ).available,
      isFalse,
    );
    expect(() => LinuxAudioSnapshot.parse('sink', '{}'), throwsFormatException);
  });
  test('Windows native response rejects invalid epochs, revisions and unknown causes', () {
    final valid = {'epoch': 1, 'revision': 0, 'granted': true, 'causes': <String>[]};
    for (final invalid in [
      {...valid, 'epoch': 0},
      {...valid, 'revision': -1},
      {
        ...valid,
        'causes': ['unsupported'],
      },
      {'granted': true, 'interrupted': false},
    ]) {
      expect(() => windowsAudioSnapshot(invalid), throwsStateError);
    }
  });
  test('Windows events preserve transient, noisy and permanent policies; unknown end stays explicit', () {
    expect(mapDesktopAudioEvent('interruptionBegan'), AudioSessionEvent.interruptionBegan);
    expect(mapDesktopAudioEvent('interruptionEnded'), AudioSessionEvent.interruptionEnded);
    expect(mapDesktopAudioEvent('noisy'), AudioSessionEvent.noisy);
    expect(mapDesktopAudioEvent('permanentLoss'), AudioSessionEvent.permanentLoss);
    expect(mapDesktopAudioEvent('unsupported'), AudioSessionEvent.unknownEnd);
  });
}

// 模拟原生聚合边沿与激活快照，不把重复 duck 当作新的恢复保障。
class _WindowsNativeProbe {
  static const _methods = MethodChannel('memoswish/audio_session');
  static const _events = MethodChannel('memoswish/audio_session/events');
  static const _codec = StandardMethodCodec();
  final _messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  bool ducked = false;
  bool unconfirmedDuck = false;
  bool muted = false;
  String endpoint = 'A';
  int registrations = 1;
  int activations = 0;
  int epoch = 0;
  int revision = 0;
  bool active = false;
  String? pendingEvent;
  Map<String, Object?> snapshot({String? event}) => {
    'epoch': epoch,
    'revision': revision,
    'granted': active,
    'causes': [if (ducked) unconfirmedDuck ? 'unconfirmedDuck' : 'duck', if (muted) 'mute'],
    'event': ?event,
  };
  Completer<Map<String, Object?>>? activation;

  _WindowsNativeProbe() {
    _messenger.setMockMethodCallHandler(_events, (_) async => null);
    _messenger.setMockMethodCallHandler(_methods, (call) async {
      switch (call.method) {
        case 'configure':
          return true;
        case 'activate':
          activations++;
          epoch++;
          revision = 0;
          active = true;
          final current = snapshot(event: pendingEvent);
          pendingEvent = null;
          return activation?.future ?? current;
        case 'deactivate':
          active = false;
          return null;
      }
      throw StateError('Unexpected native call');
    });
  }

  Future<void> change({bool? ducked, bool? muted}) async {
    final before = (this.ducked, this.muted, unconfirmedDuck);
    this.ducked = ducked ?? this.ducked;
    if (ducked != null) unconfirmedDuck = false;
    this.muted = muted ?? this.muted;
    final after = (this.ducked, this.muted, unconfirmedDuck);
    if (before == after || !active) return;
    revision++;
    final done = Completer<void>();
    await _messenger.handlePlatformMessage(
      _events.name,
      _codec.encodeSuccessEnvelope(snapshot()),
      (_) => done.complete(),
    );
    await done.future;
  }

  Future<void> endpointEvent(String event, {required String defaultEndpoint}) async {
    if (event == 'other role' || defaultEndpoint == endpoint) return;
    endpoint = defaultEndpoint;
    await route(muted: false);
  }

  Future<void> route({required bool muted, bool? ducked, String event = 'noisy'}) async {
    registrations++;
    this.muted = muted;
    this.ducked = ducked ?? this.ducked;
    unconfirmedDuck = this.ducked;
    if (!active) pendingEvent = event;
    epoch++;
    revision = 0;
    await emit(snapshot(event: event));
  }

  Future<void> emit(Map<String, Object?> value) async {
    final done = Completer<void>();
    await _messenger.handlePlatformMessage(_events.name, _codec.encodeSuccessEnvelope(value), (_) => done.complete());
    await done.future;
  }

  void close() {
    _messenger.setMockMethodCallHandler(_methods, null);
    _messenger.setMockMethodCallHandler(_events, null);
  }
}

class _AudioProcess implements Process {
  _AudioProcess([String? output]) {
    if (output != null) {
      scheduleMicrotask(() {
        _out.add(utf8.encode(output));
        kill();
      });
    }
  }
  final _out = StreamController<List<int>>();
  final _err = StreamController<List<int>>();
  final _exit = Completer<int>();
  bool killed = false;
  @override
  int get pid => 123;
  @override
  IOSink get stdin => throw UnsupportedError('Not used');
  @override
  Stream<List<int>> get stdout => _out.stream;
  @override
  Stream<List<int>> get stderr => _err.stream;
  @override
  Future<int> get exitCode => _exit.future;
  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) {
    if (killed) return false;
    killed = true;
    _exit.complete(0);
    unawaited(_out.close());
    unawaited(_err.close());
    return true;
  }
}
