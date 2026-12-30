import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../domain/ports/voice_recorder.dart';

/// 由 Android 端录音和回放。
class AndroidVoiceRecorder implements VoiceRecorder {
  const AndroidVoiceRecorder();

  static const _channel = MethodChannel('com.memoswish.app/voice');
  static const _levels = EventChannel('com.memoswish.app/voice-level');

  @override
  bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  Stream<double> get levels => _levels.receiveBroadcastStream().map((level) => (level as num).toDouble());

  @override
  Future<Uint8List?> record() async {
    try {
      return await _channel.invokeMethod<Uint8List>('record', const {'maxMs': 12000, 'quietMs': 900, 'waitMs': 5000});
    } on PlatformException catch (error) {
      throw VoiceException(switch (error.code) {
        'denied' => VoiceFailure.denied,
        'blocked' => VoiceFailure.blocked,
        _ => VoiceFailure.unavailable,
      });
    } on MissingPluginException {
      throw const VoiceException(VoiceFailure.unavailable);
    }
  }

  @override
  Future<void> finish() => _tell('finish');

  @override
  Future<void> cancel() => _tell('cancel');

  @override
  Future<void> play(Uint8List recording) => _tell('play', recording);

  @override
  Future<void> stopPlaying() => _tell('stopPlaying');

  @override
  Future<void> openSettings() => _tell('settings');

  static Future<void> _tell(String method, [Object? arguments]) async {
    try {
      await _channel.invokeMethod<void>(method, arguments);
    } on PlatformException {
      // 放不出声音或打不开设置时没有更多可做的。
    } on MissingPluginException {
      // 桌面端没有这一侧。
    }
  }
}
