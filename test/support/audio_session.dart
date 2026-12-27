import 'dart:async';

import 'package:memoswish/domain/ports/audio_session.dart';

// 模拟持续监听的系统状态；每次激活仍以新世代完整快照接管。
class TestAudioSession extends SilentAudioSession {
  TestAudioSession() {
    source.stream.listen((event) {
      if (event == AudioSessionEvent.interruptionBegan) causes.add(AudioInterruptionCause.focus);
      if (event == AudioSessionEvent.interruptionEnded ||
          event == AudioSessionEvent.permanentLoss ||
          event == AudioSessionEvent.unknownEnd) {
        causes.clear();
      }
      updates.add(AudioSessionEdge(epoch: epoch, revision: ++revision, event: event));
    });
  }
  final source = StreamController<AudioSessionEvent>.broadcast(sync: true);
  final updates = StreamController<AudioSessionUpdate>.broadcast(sync: true);
  final causes = <AudioInterruptionCause>{};
  int epoch = 0;
  int revision = 0;
  bool granted = true;
  Completer<bool>? activation;
  int configurations = 0;
  int deactivations = 0;
  int activations = 0;
  @override
  Stream<AudioSessionUpdate> get events => updates.stream;
  @override
  Future<void> configure() async => configurations++;
  @override
  Future<AudioSessionSnapshot> activate() async {
    activations++;
    epoch++;
    revision = 0;
    final allowed = activation == null ? granted : await activation!.future;
    return AudioSessionSnapshot(epoch: epoch, revision: ++revision, granted: allowed, causes: causes);
  }

  @override
  Future<void> deactivate({int? epoch}) async => deactivations++;
  Future<void> close() async {
    await source.close();
    await updates.close();
  }
}
