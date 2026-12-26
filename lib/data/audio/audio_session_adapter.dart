/// audio_session 的窄适配器，由一个协调器负责全部音轨。
library;

import 'dart:async';
import 'dart:io';

import 'package:audio_session/audio_session.dart';

import '../../domain/ports/audio_session.dart';

/// Android 的 unknown begin 表示永久焦点丢失，Apple 用它表示普通中断开始。
AudioSessionEvent mapAudioInterruption(AudioInterruptionEvent event, {required bool isAndroid}) {
  if (event.begin) {
    return isAndroid && event.type == AudioInterruptionType.unknown
        ? AudioSessionEvent.permanentLoss
        : AudioSessionEvent.interruptionBegan;
  }
  return event.type == AudioInterruptionType.unknown
      ? AudioSessionEvent.unknownEnd
      : AudioSessionEvent.interruptionEnded;
}

/// 保留插件调用边界，测试可模拟 abandon 后不再交付 gain 的原生请求。
abstract interface class PlatformAudioSessionBackend {
  Stream<AudioInterruptionEvent> get interruptions;
  Stream<void> get noisy;
  Future<void> configure();
  Future<bool> setActive(bool active);
}

class _PluginAudioSessionBackend implements PlatformAudioSessionBackend {
  AudioSession? _session;
  @override
  Stream<AudioInterruptionEvent> get interruptions => _session!.interruptionEventStream;
  @override
  Stream<void> get noisy => _session!.becomingNoisyEventStream;
  @override
  Future<void> configure() async {
    _session = await AudioSession.instance;
    await _session!.configure(const AudioSessionConfiguration.speech());
  }

  @override
  Future<bool> setActive(bool active) async {
    final session = _session ?? await AudioSession.instance;
    return session.setActive(active);
  }
}

class PlatformAudioSession implements AudioSessionPort {
  PlatformAudioSession({PlatformAudioSessionBackend? backend, bool? isAndroid})
    : _backend = backend ?? _PluginAudioSessionBackend(),
      _isAndroid = isAndroid ?? Platform.isAndroid;
  final PlatformAudioSessionBackend _backend;
  final bool _isAndroid;
  final _events = StreamController<AudioSessionUpdate>.broadcast(sync: true);
  StreamSubscription<AudioInterruptionEvent>? _interruptions;
  StreamSubscription<void>? _noisy;
  int _serial = 0;
  int? _epoch;
  int _revision = 0;
  bool _granted = false;
  final Set<AudioInterruptionCause> _causes = {};

  @override
  Stream<AudioSessionUpdate> get events => _events.stream;
  @override
  Future<void> configure() => _backend.configure();

  AudioSessionSnapshot _snapshot(int epoch, {AudioSessionEvent? event}) =>
      AudioSessionSnapshot(epoch: epoch, revision: ++_revision, granted: _granted, causes: _causes, event: event);

  @override
  Future<AudioSessionSnapshot> activate() async {
    if (_epoch != null) {
      await deactivate();
    } else {
      await _cancelListeners();
    }
    final epoch = _epoch = ++_serial;
    var invalidated = false;
    _revision = 0;
    _granted = false;
    _causes.clear();
    _interruptions = _backend.interruptions.listen((native) {
      if (_epoch != epoch) return;
      final event = mapAudioInterruption(native, isAndroid: _isAndroid);
      if (event == AudioSessionEvent.interruptionBegan) _causes.add(AudioInterruptionCause.focus);
      if (event == AudioSessionEvent.interruptionEnded ||
          event == AudioSessionEvent.unknownEnd ||
          event == AudioSessionEvent.permanentLoss) {
        _causes.clear();
      }
      if (event == AudioSessionEvent.permanentLoss || event == AudioSessionEvent.unknownEnd) {
        _granted = false;
        invalidated = true;
      }
      _events.add(_snapshot(epoch, event: event));
    }, onError: _events.addError);
    _noisy = _backend.noisy.listen((_) {
      if (_epoch == epoch) _events.add(_snapshot(epoch, event: AudioSessionEvent.noisy));
    }, onError: _events.addError);
    // 订阅先于请求；请求期间的系统状态必须进入返回快照。
    final granted = await _backend.setActive(true);
    _granted = granted && !invalidated;
    if (!_granted) {
      // 插件可能缓存被拒绝的原生请求；先放弃，后续重试才能真正重新申请。
      await _cancelListeners();
      await _backend.setActive(false);
      _causes.clear();
    }
    return _snapshot(epoch);
  }

  Future<void> _cancelListeners() async {
    _epoch = null;
    await _interruptions?.cancel();
    await _noisy?.cancel();
    _interruptions = null;
    _noisy = null;
  }

  @override
  Future<void> deactivate({int? epoch}) async {
    if (epoch != null && epoch != _epoch) return;
    await _cancelListeners();
    _causes.clear();
    _granted = false;
    await _backend.setActive(false);
  }
}
