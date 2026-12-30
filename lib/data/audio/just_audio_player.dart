/// 基于 just_audio 的真实播放器实现（Android / iOS / macOS / Web）。
library;

import 'dart:async';

import 'package:just_audio/just_audio.dart' as ja;

import '../../domain/ports/audio_track_player.dart';

/// just_audio 播放器适配。
class JustAudioTrackPlayer implements AudioTrackPlayer, AudioRateControl, AudioErrorSource, AudioBackendReadiness {
  /// 构造。
  JustAudioTrackPlayer() : _player = ja.AudioPlayer(handleInterruptions: false, handleAudioSessionActivation: false) {
    _errorSub = _player.errorStream.listen(_errors.add);
    // 高频位置流（16~50ms），保证卡拉 OK 字幕与人声同步
    _positionStream = _player
        .createPositionStream(minPeriod: const Duration(milliseconds: 16), maxPeriod: const Duration(milliseconds: 50))
        .asBroadcastStream();
    _completionStream = _player.processingStateStream
        .where((s) => s == ja.ProcessingState.completed)
        .map<void>((_) {})
        .asBroadcastStream();
  }

  final ja.AudioPlayer _player;
  late final Stream<Duration> _positionStream;
  late final Stream<void> _completionStream;
  final StreamController<Object> _errors = StreamController<Object>.broadcast();
  late final StreamSubscription<Object> _errorSub;

  @override
  Stream<Object> get errors => _errors.stream;

  @override
  bool get backendReady => _player.processingState == ja.ProcessingState.ready;

  @override
  int? get decodedBytes => null;

  @override
  Future<Duration?> load(AudioSourceSpec source) {
    final local = source.localPath;
    if (local != null) {
      return _player.setFilePath(local);
    }
    throw StateError('Audio requires a verified local asset');
  }

  @override
  Future<void> play() async {
    // just_audio 的 play() 要等到暂停 / 结束才返回，这里不等待
    unawaited(
      _player.play().catchError((Object error) {
        if (!_errors.isClosed) _errors.add(error);
      }),
    );
  }

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> stop() async {
    await _player.pause();
    await _player.seek(Duration.zero);
  }

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> setVolume(double volume) => _player.setVolume(volume.clamp(0.0, 1.0));

  @override
  Future<void> setRate(double rate) => _player.setSpeed(rate);

  @override
  Future<void> setLoop(bool loop) => _player.setLoopMode(loop ? ja.LoopMode.one : ja.LoopMode.off);

  @override
  Duration get position => _player.position;

  @override
  bool get isPlaying => _player.playing && _player.processingState != ja.ProcessingState.completed;

  @override
  Stream<Duration> get positionStream => _positionStream;

  @override
  Stream<void> get completionStream => _completionStream;

  @override
  Future<void> dispose() async {
    await _errorSub.cancel();
    await _player.dispose();
    await _errors.close();
  }
}
