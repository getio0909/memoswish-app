/// 静默模拟播放器：不出声，但按 `durationHint` 推进播放位置并触发完成事件。
///
/// 用途：
/// - just_audio 不支持的平台（Linux / Windows 桌面）上，仍能看到卡拉 OK 字幕推进与循环；
/// - 端到端演示与开发调试。
library;

import 'dart:async';

import '../../core/clock.dart';
import '../../domain/ports/audio_track_player.dart';

/// 静默模拟播放器。
class SilentAudioTrackPlayer implements AudioTrackPlayer {
  /// 构造；[tick] 为位置刷新周期。
  SilentAudioTrackPlayer({
    required Clock clock,
    required Scheduler scheduler,
    this.tick = const Duration(milliseconds: 33),
  }) : _clock = clock,
       _scheduler = scheduler;

  /// 位置刷新周期。
  final Duration tick;

  final Clock _clock;
  final Scheduler _scheduler;
  final StreamController<Duration> _position = StreamController<Duration>.broadcast();
  final StreamController<void> _completion = StreamController<void>.broadcast();
  Duration? _duration;
  Duration _offset = Duration.zero;
  int? _playStartMs;
  bool _loop = false;
  Cancelable? _ticker;
  double _volume = 1.0;

  /// 当前音量（仅记录，便于调试）。
  double get volume => _volume;

  @override
  Future<Duration?> load(AudioSourceSpec source) async {
    await stop();
    _duration = source.durationHint;
    return _duration;
  }

  @override
  Future<void> play() async {
    if (_playStartMs != null) {
      return;
    }
    _playStartMs = _clock.monotonicMs();
    _ticker = _scheduler.periodic(tick, _onTick);
  }

  @override
  Future<void> pause() async {
    _offset = position;
    _playStartMs = null;
    _ticker?.cancel();
    _ticker = null;
  }

  @override
  Future<void> stop() async {
    await pause();
    _offset = Duration.zero;
  }

  @override
  Future<void> seek(Duration position) async {
    _offset = position;
    if (_playStartMs != null) {
      _playStartMs = _clock.monotonicMs();
    }
    _emit(position);
  }

  @override
  Future<void> setVolume(double volume) async => _volume = volume;

  @override
  Future<void> setLoop(bool loop) async => _loop = loop;

  @override
  Duration get position {
    final start = _playStartMs;
    if (start == null) {
      return _offset;
    }
    return _offset + Duration(milliseconds: _clock.monotonicMs() - start);
  }

  @override
  bool get isPlaying => _playStartMs != null;

  @override
  Stream<Duration> get positionStream => _position.stream;

  @override
  Stream<void> get completionStream => _completion.stream;

  void _onTick() {
    final d = _duration;
    var p = position;
    if (d != null && d > Duration.zero && p >= d) {
      if (_loop) {
        _offset = Duration(microseconds: p.inMicroseconds % d.inMicroseconds);
        _playStartMs = _clock.monotonicMs();
        p = _offset;
      } else {
        _offset = d;
        _playStartMs = null;
        _ticker?.cancel();
        _ticker = null;
        _emit(d);
        if (!_completion.isClosed) {
          _completion.add(null);
        }
        return;
      }
    }
    _emit(p);
  }

  void _emit(Duration p) {
    if (!_position.isClosed) {
      _position.add(p);
    }
  }

  @override
  Future<void> dispose() async {
    _ticker?.cancel();
    await _position.close();
    await _completion.close();
  }
}
