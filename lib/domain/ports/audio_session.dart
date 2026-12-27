/// 应用级音频会话状态；不依赖平台插件。
library;

enum AudioSessionEvent { interruptionBegan, interruptionEnded, unknownEnd, permanentLoss, noisy }

enum AudioInterruptionCause { focus, mute, duck, unconfirmedDuck }

sealed class AudioSessionUpdate {
  const AudioSessionUpdate({required this.epoch, required this.revision});
  final int epoch;
  final int revision;
}

/// 每次激活或原生重新注册都发布完整状态，跨注册的通信原因必须标为未确认。
final class AudioSessionSnapshot extends AudioSessionUpdate {
  AudioSessionSnapshot({
    required super.epoch,
    super.revision = 0,
    required this.granted,
    Set<AudioInterruptionCause> causes = const {},
    this.event,
  }) : causes = Set.unmodifiable(causes);
  final bool granted;
  final Set<AudioInterruptionCause> causes;
  final AudioSessionEvent? event;
}

/// 边沿只属于已经由快照建立的同一世代。
final class AudioSessionEdge extends AudioSessionUpdate {
  const AudioSessionEdge({
    required super.epoch,
    required super.revision,
    required this.event,
    this.cause = AudioInterruptionCause.focus,
  });
  final AudioSessionEvent event;
  final AudioInterruptionCause cause;
}

abstract interface class AudioSessionPort {
  Stream<AudioSessionUpdate> get events;
  Future<void> configure();
  Future<AudioSessionSnapshot> activate();

  /// 传入 [epoch] 时只释放那一次激活；之后已有新的激活则不做任何事。
  Future<void> deactivate({int? epoch});
}

/// 无原生音频的平台与测试默认实现。
class SilentAudioSession implements AudioSessionPort {
  int _epoch = 0;
  @override
  Stream<AudioSessionUpdate> get events => const Stream.empty();
  @override
  Future<void> configure() async {}
  @override
  Future<AudioSessionSnapshot> activate() async => AudioSessionSnapshot(epoch: ++_epoch, granted: true);
  @override
  Future<void> deactivate({int? epoch}) async {}
}
