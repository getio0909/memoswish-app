/// 按运行平台选择音频播放器实现。
library;

import 'package:flutter/foundation.dart';

import '../../core/clock.dart';
import '../../domain/ports/audio_track_player.dart';
import 'just_audio_player.dart';
import 'soloud_player.dart';

/// 当前平台是否有 just_audio 官方实现。
bool get justAudioSupported {
  if (kIsWeb) {
    return true;
  }
  return switch (defaultTargetPlatform) {
    TargetPlatform.android || TargetPlatform.iOS || TargetPlatform.macOS => true,
    _ => false,
  };
}

/// 创建平台播放器工厂：移动端与既有平台用 just_audio，Linux/Windows 用 SoLoud。
AudioPlayerFactory platformAudioPlayerFactory({required Clock clock, required Scheduler scheduler}) {
  if (justAudioSupported) {
    return (name) => JustAudioTrackPlayer();
  }
  return (name) => SoLoudTrackPlayer(scheduler: scheduler);
}
