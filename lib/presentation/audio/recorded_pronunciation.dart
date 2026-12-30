import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/domain.dart';
import '../../domain/ports/audio_session.dart';
import '../providers.dart';

final recordedPronunciationProvider = Provider<RecordedPronunciation>((ref) {
  final playback = RecordedPronunciation(ref.watch(audioBackendFactoryProvider), ref.watch(audioSessionProvider));
  ref.onDispose(() => unawaited(playback.stop()));
  return playback;
});

final class RecordedPronunciation {
  RecordedPronunciation(this._playerFactory, this._session);

  static const _speech = MethodChannel('com.memoswish.app/community-speech');
  static const _accessibility = EventChannel('com.memoswish.app/pronunciation-accessibility');

  final AudioPlayerFactory _playerFactory;
  final AudioSessionPort _session;
  Completer<void>? _cancelled;
  Future<void> _idle = Future.value();

  Future<void> stop() {
    final cancelled = _cancelled;
    if (cancelled != null && !cancelled.isCompleted) cancelled.complete();
    return _idle;
  }

  Future<void> play(
    AssetRef asset,
    AssetRepository assets,
    Completer<void> cancelled, {
    required bool managedFocus,
    required bool automatic,
    double pace = 1,
  }) {
    final previous = stop();
    _cancelled = cancelled;
    final playback = previous.then((_) => _play(asset, assets, cancelled, managedFocus, automatic, pace));
    _idle = playback.then<void>((_) {}, onError: (Object _, StackTrace _) {}).whenComplete(() {
      if (identical(_cancelled, cancelled)) _cancelled = null;
    });
    return playback;
  }

  Future<void> _play(
    AssetRef asset,
    AssetRepository assets,
    Completer<void> cancelled,
    bool managedFocus,
    bool automatic,
    double pace,
  ) async {
    if (cancelled.isCompleted) return;
    void cancel() {
      if (!cancelled.isCompleted) cancelled.complete();
    }

    StreamSubscription<Object?>? accessibility;
    StreamSubscription<AudioSessionUpdate>? focus;
    StreamSubscription<void>? completion;
    StreamSubscription<Object>? errors;
    AudioTrackPlayer? player;
    var ownsFocus = false;
    int? epoch;
    try {
      if (automatic && defaultTargetPlatform == TargetPlatform.android) {
        accessibility = _accessibility.receiveBroadcastStream().listen((enabled) {
          if (enabled == true) cancel();
        }, onError: (Object _) {});
        try {
          if (await _speech.invokeMethod<bool>('touchExploration') == true) cancel();
        } on MissingPluginException {
          // 旧桥暂用 Flutter 的触摸探索状态。
        }
      }

      if (cancelled.isCompleted) return;
      final path =
          assets.cachedPath(asset.sha256) ??
          await Future.any<String?>([assets.fetch(asset), cancelled.future.then((_) => null)]);
      if (path == null || cancelled.isCompleted) return;

      if (!managedFocus) {
        await _session.configure();
        if (cancelled.isCompleted) return;
        ownsFocus = true;
        final activation = await _session.activate();
        epoch = activation.epoch;
        if (!activation.granted || activation.causes.isNotEmpty) return;
      }
      focus = _session.events.where((update) => epoch == null || update.epoch == epoch).listen((update) {
        switch (update) {
          case AudioSessionSnapshot(granted: false):
          case AudioSessionSnapshot(causes: final causes) when causes.isNotEmpty:
            cancel();
          case AudioSessionSnapshot(:final event) when event != null && event != AudioSessionEvent.interruptionEnded:
          case AudioSessionEdge(:final event) when event != AudioSessionEvent.interruptionEnded:
            cancel();
          default:
            break;
        }
      }, onError: (Object _) => cancel());
      if (cancelled.isCompleted) return;

      player = _playerFactory('pronunciation');
      final finished = Completer<void>();
      completion = player.completionStream.listen((_) {
        if (!finished.isCompleted) finished.complete();
      });
      final backend = player;
      if (backend is AudioErrorSource) {
        errors = (backend as AudioErrorSource).errors.listen((error) {
          if (!finished.isCompleted) finished.completeError(error);
        });
      }
      final done = Future.any<void>([finished.future, cancelled.future]);
      // 在加载时也监听异步播放器错误，并立即应对路由和无障碍撤销。
      await Future.any<void>([
        done,
        () async {
          await backend.load(AudioSourceSpec(uri: Uri.file(path), localPath: path, assetDigest: asset.sha256));
          if (pace != 1 && !cancelled.isCompleted && backend is AudioRateControl) {
            await (backend as AudioRateControl).setRate(pace);
          }
          if (!cancelled.isCompleted) await backend.play();
          await done;
        }(),
      ]);
    } finally {
      try {
        await player?.dispose();
      } finally {
        await Future.wait([
          if (accessibility != null) accessibility.cancel(),
          if (focus != null) focus.cancel(),
          if (completion != null) completion.cancel(),
          if (errors != null) errors.cancel(),
          // 此时学习页可能已为下一张卡重新取得焦点，只归还自己的那一次。
          if (ownsFocus) _session.deactivate(epoch: epoch),
        ]);
      }
    }
  }
}
