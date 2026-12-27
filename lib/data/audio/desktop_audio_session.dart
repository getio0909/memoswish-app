/// 桌面系统事件的窄适配器；不在适配器中决定恢复播放。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import '../../domain/ports/audio_session.dart';

AudioSessionEvent mapDesktopAudioEvent(Object? value) => switch (value) {
  'interruptionBegan' => AudioSessionEvent.interruptionBegan,
  'interruptionEnded' => AudioSessionEvent.interruptionEnded,
  'noisy' => AudioSessionEvent.noisy,
  'permanentLoss' => AudioSessionEvent.permanentLoss,
  _ => AudioSessionEvent.unknownEnd,
};

AudioSessionSnapshot windowsAudioSnapshot(Object? value) {
  if (value is! Map ||
      value['epoch'] is! int ||
      value['revision'] is! int ||
      value['granted'] is! bool ||
      value['causes'] is! List ||
      (value['epoch'] as int) <= 0 ||
      (value['revision'] as int) < 0) {
    throw StateError('Invalid Windows audio interruption snapshot');
  }
  final causes = <AudioInterruptionCause>{};
  for (final cause in value['causes'] as List) {
    causes.add(switch (cause) {
      'mute' => AudioInterruptionCause.mute,
      'duck' => AudioInterruptionCause.duck,
      'unconfirmedDuck' => AudioInterruptionCause.unconfirmedDuck,
      _ => throw StateError('Invalid Windows audio interruption cause'),
    });
  }
  return AudioSessionSnapshot(
    epoch: value['epoch'] as int,
    revision: value['revision'] as int,
    granted: value['granted'] as bool,
    causes: causes,
    event: value['event'] == null ? null : mapDesktopAudioEvent(value['event']),
  );
}

class WindowsAudioSession implements AudioSessionPort {
  static const _methods = MethodChannel('memoswish/audio_session');
  static const _nativeEvents = EventChannel('memoswish/audio_session/events');
  StreamSubscription<dynamic>? _subscription;
  Future<void>? _stopping;
  int? _epoch;
  late final StreamController<AudioSessionUpdate> _events = StreamController<AudioSessionUpdate>.broadcast(
    sync: true,
    onListen: () {
      _subscription = _nativeEvents
          .receiveBroadcastStream()
          .map(windowsAudioSnapshot)
          .listen(_events.add, onError: _events.addError);
    },
    onCancel: () {
      _stopping = _subscription?.cancel();
      unawaited(_stopping);
      _subscription = null;
    },
  );
  @override
  Stream<AudioSessionUpdate> get events => _events.stream;
  @override
  Future<void> configure() async {
    if (await _methods.invokeMethod<bool>('configure') != true) {
      throw StateError('Desktop audio event registration failed');
    }
  }

  @override
  Future<AudioSessionSnapshot> activate() async {
    final snapshot = windowsAudioSnapshot(await _methods.invokeMethod<Object?>('activate'));
    _epoch = snapshot.epoch;
    return snapshot;
  }

  @override
  Future<void> deactivate({int? epoch}) async {
    if (epoch != null && epoch != _epoch) return;
    _epoch = null;
    await _methods.invokeMethod<void>('deactivate');
    if (!_events.hasListener) {
      await _stopping;
      await _events.close();
    }
  }
}

/// 支持 PulseAudio 或 PipeWire 的 PulseAudio 兼容服务；不隐式回退 ALSA。
typedef DesktopAudioProcessLauncher = Future<Process> Function(List<String> arguments);

class LinuxAudioSession implements AudioSessionPort {
  LinuxAudioSession({DesktopAudioProcessLauncher? launch}) : _launch = launch ?? _launchPactl;
  final DesktopAudioProcessLauncher _launch;
  static Future<Process> _launchPactl(List<String> arguments) =>
      Process.start('pactl', arguments, environment: {'LC_ALL': 'C'});
  late final _events = StreamController<AudioSessionUpdate>.broadcast(
    sync: true,
    onListen: () {
      _stopped = false;
      unawaited(_ensureSubscription());
    },
    onCancel: () {
      _stopping = _stop();
      _stopping!.ignore();
    },
  );
  Future<void>? _starting;
  Future<void>? _stopping;
  Process? _subscription;
  final Set<Process> _commands = {};
  final List<StreamSubscription<dynamic>> _listeners = [];
  bool _stopped = false;
  bool _dirty = false;
  Future<void>? _refreshing;
  LinuxAudioSnapshot? _snapshot;
  int _serial = 0;
  int? _epoch;
  int _revision = 0;
  AudioSessionEvent? _pendingPolicy;

  void _emit(AudioSessionEvent event) {
    final epoch = _epoch;
    if (epoch == null) {
      // 停止期间仍监视输出变化；下一次快照保留原有明确恢复要求。
      if (event == AudioSessionEvent.noisy || event == AudioSessionEvent.permanentLoss) _pendingPolicy = event;
      return;
    }
    _events.add(
      AudioSessionEdge(epoch: epoch, revision: ++_revision, event: event, cause: AudioInterruptionCause.mute),
    );
  }

  @override
  Stream<AudioSessionUpdate> get events => _events.stream;

  Future<void> _ensureSubscription() {
    final pending = _starting;
    if (pending != null) return pending;
    if (_subscription != null) return Future.value();
    late final Future<void> started;
    started = _start().whenComplete(() {
      if (identical(_starting, started)) _starting = null;
    });
    _starting = started;
    started.ignore();
    return started;
  }

  Future<void> _start() async {
    try {
      final previous = _listeners.toList();
      _listeners.clear();
      for (final listener in previous) {
        await listener.cancel();
      }
      final process = await _launch(['subscribe']);
      _subscription = process;
      if (_stopped) {
        process.kill();
        return;
      }
      _listeners.add(
        process.stdout
            .transform(utf8.decoder)
            .transform(const LineSplitter())
            .listen(
              (line) {
                if (line.contains('sink') || line.contains('server')) {
                  unawaited(
                    _refresh().catchError((Object _) {
                      if (!_stopped) _emit(AudioSessionEvent.permanentLoss);
                    }),
                  );
                }
              },
              onError: (Object _) {
                if (!_stopped) _emit(AudioSessionEvent.permanentLoss);
              },
            ),
      );
      _listeners.add(process.stderr.listen((_) {}));
      unawaited(
        process.exitCode.then((_) {
          if (!_stopped && identical(_subscription, process)) {
            _subscription = null;
            _emit(AudioSessionEvent.permanentLoss);
          }
        }),
      );
      await _refresh();
    } catch (_) {
      if (!_stopped) _emit(AudioSessionEvent.permanentLoss);
      throw StateError('PulseAudio event subscription unavailable');
    }
  }

  Future<String> _run(List<String> arguments) async {
    final process = await _launch(arguments);
    _commands.add(process);
    if (_stopped) process.kill();
    final output = <int>[];
    var overflow = false;
    final outputDone = Completer<void>();
    final out = process.stdout.listen(
      (chunk) {
        if (output.length + chunk.length > 256 * 1024) {
          overflow = true;
          process.kill();
        } else {
          output.addAll(chunk);
        }
      },
      onDone: outputDone.complete,
      onError: outputDone.completeError,
    );
    final err = process.stderr.listen((_) {});
    try {
      final code = await process.exitCode;
      await outputDone.future;
      if (code != 0 || overflow || _stopped) throw StateError('PulseAudio query failed');
      return utf8.decode(output);
    } finally {
      await out.cancel();
      await err.cancel();
      _commands.remove(process);
    }
  }

  Future<void> _refresh() {
    _dirty = true;
    return _refreshing ??= () async {
      try {
        while (_dirty && !_stopped) {
          _dirty = false;
          final name = (await _run(['get-default-sink'])).trim();
          final next = LinuxAudioSnapshot.parse(name, await _run(['--format=json', 'list', 'sinks']));
          for (final event in linuxAudioChanges(_snapshot, next)) {
            if (!_stopped) _emit(event);
          }
          _snapshot = next;
        }
      } finally {
        _refreshing = null;
      }
    }();
  }

  @override
  Future<void> configure() async {
    if (_stopped) throw StateError('PulseAudio session retired');
    await _ensureSubscription();
    if (_subscription == null || _stopped) throw StateError('PulseAudio events are not attached');
    await _refresh();
  }

  @override
  Future<AudioSessionSnapshot> activate() async {
    final epoch = ++_serial;
    // 查询期间仍让旧世代接收边沿，新世代仅由完整快照建立。
    if (!_stopped && _events.hasListener) {
      await _ensureSubscription();
      await _refresh();
    }
    _epoch = epoch;
    _revision = 0;
    final policy = _pendingPolicy;
    _pendingPolicy = null;
    return AudioSessionSnapshot(
      event: policy,
      epoch: epoch,
      granted: !_stopped && _events.hasListener && _snapshot?.available == true,
      causes: {if (_snapshot?.muted == true) AudioInterruptionCause.mute},
    );
  }

  @override
  Future<void> deactivate({int? epoch}) async {
    if (epoch != null && epoch != _epoch) return;
    _epoch = null;
    if (!_events.hasListener) await _stopping;
  }

  Future<void> _stop() async {
    _stopped = true;
    _dirty = false;
    final process = _subscription;
    _subscription = null;
    process?.kill();
    for (final command in _commands.toList()) {
      command.kill();
    }
    for (final listener in _listeners) {
      await listener.cancel();
    }
    _listeners.clear();
    await process?.exitCode;
    try {
      await _starting;
      await _refreshing;
    } catch (_) {
      // 退役只负责排空。
    }
    _snapshot = null;
  }
}

class LinuxAudioSnapshot {
  const LinuxAudioSnapshot(this.route, this.available, this.muted);
  final String route;
  final bool available;
  final bool muted;
  factory LinuxAudioSnapshot.parse(String name, String json) {
    final sinks = jsonDecode(json);
    if (sinks is! List) throw const FormatException('Invalid PulseAudio snapshot');
    final sink = sinks.whereType<Map<String, dynamic>>().where((s) => s['name'] == name).firstOrNull;
    if (sink == null) return LinuxAudioSnapshot(name, false, false);
    final port = sink['active_port'];
    final ports = sink['ports'];
    final active = ports is List
        ? ports.whereType<Map<String, dynamic>>().where((p) => p['name'] == port).firstOrNull
        : null;
    return LinuxAudioSnapshot(
      '$name/$port',
      active?['availability'] != 'not available' && active?['availability'] != 'no',
      sink['mute'] == true,
    );
  }
}

List<AudioSessionEvent> linuxAudioChanges(LinuxAudioSnapshot? before, LinuxAudioSnapshot after) => [
  if (!after.available || (before != null && before.route != after.route)) AudioSessionEvent.noisy,
  if (after.muted && before?.muted != true) AudioSessionEvent.interruptionBegan,
  if (!after.muted && before?.muted == true) AudioSessionEvent.interruptionEnded,
];
