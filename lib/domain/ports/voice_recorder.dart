import 'dart:typed_data';

enum VoiceFailure {
  /// 这次没有允许使用麦克风，还可以再问。
  denied,

  /// 系统不再询问，只能去设置里打开。
  blocked,

  /// 麦克风打不开，或者被别的应用占用。
  unavailable,
}

class VoiceException implements Exception {
  const VoiceException(this.failure);
  final VoiceFailure failure;
}

/// 录一小段话。声音是 16 kHz 单声道 16 位 PCM，只在内存里。
abstract interface class VoiceRecorder {
  bool get supported;

  /// 录音时的音量 0~1。
  Stream<double> get levels;

  /// 说完安静下来就自己停；中途取消返回 null，录不了时抛出 [VoiceException]。
  Future<Uint8List?> record();

  /// 说完了，不等安静。
  Future<void> finish();
  Future<void> cancel();

  /// 放给学习者自己听，放完才返回。
  Future<void> play(Uint8List recording);
  Future<void> stopPlaying();
  Future<void> openSettings();
}
