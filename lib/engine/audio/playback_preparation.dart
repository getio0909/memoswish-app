/// 单所有者管理准备、接管和释放；已退休但尚未释放的资源仍占预算。
library;

import 'dart:async';

import '../../domain/ports/audio_track_player.dart';

typedef AudioPayloadInspector = Future<int> Function(AudioSourceSpec source);

/// 跨 feed 世代串行移交原生预算，失败排空继续阻止后继准入。
class PlaybackPreparationGenerations {
  BoundedPlaybackPreparation? _current;
  Future<void> _drain = Future.value();

  BoundedPlaybackPreparation open({required AudioPlayerFactory playerFactory, required AudioPayloadInspector inspect}) {
    final previous = _current;
    _drain = Future.wait<void>([_drain, if (previous != null) previous.dispose()]);
    _drain.ignore();
    return _current = BoundedPlaybackPreparation(playerFactory: playerFactory, inspect: inspect, predecessor: _drain);
  }

  Future<void> dispose() => Future.wait<void>([_drain, if (_current != null) _current!.dispose()]);
}

class _Resource {
  _Resource(this.source);
  final AudioSourceSpec source;
  final ready = Completer<_Resource>();
  AudioTrackPlayer? player;
  Duration? duration;
  int bytes = 0;
  bool retired = false;
  bool claimed = false;
  _PreparedTrack? owner;
  bool releaseFailed = false;
  AudioReadiness state = AudioReadiness.verified;
}

/// 一个池只属于一个 feed/账户世代，摘要本身不能授予接管权。
class BoundedPlaybackPreparation implements AudioPreparationPort {
  BoundedPlaybackPreparation({
    required AudioPlayerFactory playerFactory,
    required AudioPayloadInspector inspect,
    Future<void>? predecessor,
  }) : _factory = playerFactory,
       _inspect = inspect,
       _predecessor = predecessor ?? Future.value();

  static const maxResources = 5;
  static const maxBytes = 64 * 1024 * 1024;
  static const maxResourceBytes = 32 * 1024 * 1024;
  final AudioPlayerFactory _factory;
  final AudioPayloadInspector _inspect;
  final Future<void> _predecessor;
  final Map<String, _Resource> _resources = {};
  final List<_Resource> _queue = [];
  final Set<_PreparedTrack> _tracks = {};
  Set<String> _retained = {};
  bool _running = false;
  bool _closed = false;
  int _bytes = 0;
  int _retiring = 0;
  Future<void> _drain = Future.value();
  Future<void>? _closing;

  AudioTrackPlayer createPlayer(String name) {
    if (_closed || _tracks.length >= 3) throw StateError('Audio track capacity exceeded');
    final track = _PreparedTrack(this);
    _tracks.add(track);
    return track;
  }

  @override
  AudioPreparationStats get stats => AudioPreparationStats(
    resources: _resources.length,
    preparedPlayers: _resources.values
        .where((r) => r.state == AudioReadiness.prepared || r.state == AudioReadiness.playing)
        .length,
    decodedBytes: _bytes,
    preparers: _running ? 1 : 0,
    retiring: _retiring,
  );

  @override
  AudioReadiness? readiness(String key) => _resources[key]?.state;

  @override
  void retain(Set<String> identities) {
    _retained = Set.of(identities);
    for (final r in _resources.values) {
      if (!r.claimed && !_retained.contains(r.source.preparationKey)) r.retired = true;
    }
    _pump();
  }

  _Resource _request(AudioSourceSpec source, {required bool demand}) {
    final key = source.preparationKey;
    if (_closed || key == null || source.localPath == null) {
      throw StateError('Audio preparation requires owned verified source');
    }
    var r = _resources[key];
    if (r != null && !r.retired) {
      if (demand) {
        r.claimed = true;
        if (_queue.remove(r)) _queue.insert(0, r);
      }
      return r;
    }
    if (r != null) throw StateError('Audio resource is still retiring');
    if (_resources.length >= maxResources) throw StateError('Audio resource capacity exceeded');
    if (!demand && (_resources.values.where((r) => !r.claimed && !r.retired).length >= 2 || !_retained.contains(key))) {
      throw StateError('Audio lookahead capacity exceeded');
    }
    r = _Resource(source)..claimed = demand;
    // 即使调用者退役，准备者也拥有错误与释放责任。
    r.ready.future.ignore();
    _resources[key] = r;
    if (demand) {
      _queue.insert(0, r);
    } else {
      _queue.add(r);
    }
    _pump();
    return r;
  }

  @override
  Future<void> prepare(AudioSourceSpec source) async {
    await _predecessor;
    await _request(source, demand: false).ready.future;
  }

  Future<_Resource> _claim(AudioSourceSpec source, _PreparedTrack owner) async {
    await _predecessor;
    for (final r in _resources.values.toList()) {
      if (!r.claimed && r.source.preparationKey != source.preparationKey && r.retired) await _retireResource(r);
    }
    if (_resources.length >= maxResources && !_resources.containsKey(source.preparationKey)) {
      final victim = _resources.values.where((r) => !r.claimed).firstOrNull;
      if (victim != null) await _retireResource(victim);
    }
    final r = _request(source, demand: true);
    if (r.owner != null && !identical(r.owner, owner)) throw StateError('Audio resource already has a playback owner');
    r.owner = owner;
    await r.ready.future;
    if (r.retired || _closed) throw StateError('Audio preparation retired');
    return r;
  }

  void _pump() {
    if (_running) return;
    _running = true;
    _drain = _work().whenComplete(() {
      _running = false;
      if (_queue.isNotEmpty || _resources.values.any((r) => r.retired && !r.releaseFailed)) _pump();
    });
    _drain.ignore();
  }

  Future<void> _work() async {
    while (true) {
      final retired = _resources.values.where((r) => r.retired && !r.releaseFailed).firstOrNull;
      if (retired != null) {
        await _release(retired);
        continue;
      }
      if (_queue.isEmpty) return;
      final r = _queue.removeAt(0);
      try {
        final bytes = await _inspect(r.source);
        if (r.retired || _closed) {
          r.retired = true;
          continue;
        }
        while (r.claimed && _bytes + bytes > maxBytes) {
          final victim = _resources.values.where((v) => !v.claimed && !identical(v, r) && !v.releaseFailed).firstOrNull;
          if (victim == null) break;
          victim.retired = true;
          await _release(victim);
        }
        if (bytes <= 0 || bytes > maxResourceBytes || _bytes + bytes > maxBytes) {
          throw StateError('Audio PCM payload budget exceeded');
        }
        r.bytes = bytes;
        _bytes += bytes;
        r.state = AudioReadiness.preparing;
        final player = r.player = _factory('prepared');
        r.duration = await player.load(r.source.withPcmBudget(bytes));
        if (r.retired || _closed) {
          r.retired = true;
          continue;
        }
        if (player is! AudioBackendReadiness || !(player as AudioBackendReadiness).backendReady) {
          throw StateError('Audio backend readiness was not established');
        }
        final actual = (player as AudioBackendReadiness).decodedBytes;
        if (actual != null && actual > r.bytes) throw StateError('Audio backend PCM accounting mismatch');
        await player.setLoop(false);
        await player.setVolume(0);
        if (r.retired || _closed) {
          r.retired = true;
          continue;
        }
        r.state = AudioReadiness.prepared;
        r.ready.complete(r);
      } catch (error, stack) {
        r.state = AudioReadiness.failed;
        if (!r.ready.isCompleted) r.ready.completeError(error, stack);
        r.retired = true;
      }
    }
  }

  Future<void> _release(_Resource r) async {
    _queue.remove(r);
    _retiring++;
    r.state = AudioReadiness.retired;
    try {
      await r.player?.dispose();
      _bytes -= r.bytes;
      _resources.remove(r.source.preparationKey);
      if (!r.ready.isCompleted) r.ready.completeError(StateError('Audio preparation retired'));
    } catch (error, stack) {
      r.releaseFailed = true;
      if (!r.ready.isCompleted) r.ready.completeError(error, stack);
      rethrow;
    } finally {
      _retiring--;
    }
  }

  Future<void> _retireResource(_Resource r) async {
    r.retired = true;
    _pump();
    // 完成信号来自实际资源释放，不用计时窗口推断回收。
    while (_resources.containsValue(r)) {
      if (r.releaseFailed) throw StateError('Audio resource disposal failed; budget remains reserved');
      await _drain;
    }
  }

  @override
  void invalidateAsset(String digest) {
    for (final r in _resources.values) {
      if (r.source.assetDigest == digest) {
        r.retired = true;
        for (final track in _tracks) {
          if (identical(track._resource, r)) track._errors.add(StateError('Prepared audio asset invalidated'));
        }
        final player = r.player;
        if (player != null) unawaited(player.pause().catchError((Object _) {}));
      }
    }
    _pump();
  }

  @override
  Future<void> clear() async {
    _retained = {};
    final retiring = _resources.values.toSet();
    for (final r in retiring) {
      r.retired = true;
      final player = r.player;
      if (player != null) unawaited(player.pause().catchError((Object _) {}));
    }
    _pump();
    while (retiring.any(_resources.containsValue)) {
      if (retiring.any((r) => r.releaseFailed)) throw StateError('Audio disposal failed; budget remains reserved');
      await _drain;
    }
  }

  Future<void> dispose() {
    _closed = true;
    return _closing ??= clear();
  }
}

class _PreparedTrack
    implements AudioTrackPlayer, AudioErrorSource, AudioPreparationParticipant, AudioPlaybackRevocation {
  _PreparedTrack(this.preparation);
  @override
  final BoundedPlaybackPreparation preparation;
  _Resource? _resource;
  final _positions = StreamController<Duration>.broadcast();
  final _completions = StreamController<void>.broadcast();
  final _errors = StreamController<Object>.broadcast();
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  int _revision = 0;
  int _playRevision = 0;
  bool _disposed = false;

  Future<void> _detach() async {
    final r = _resource;
    _resource = null;
    // 停声不排在另一个资源的预备加载后；字节额度仍等实际 dispose 完成。
    final stopping = r?.player?.stop();
    for (final sub in _subscriptions) {
      await sub.cancel();
    }
    _subscriptions.clear();
    if (r != null) {
      try {
        await stopping;
      } finally {
        await preparation._retireResource(r);
      }
    }
  }

  @override
  Future<Duration?> load(AudioSourceSpec source) async {
    final revision = ++_revision;
    await _detach();
    if (_disposed || revision != _revision) return null;
    final r = await preparation._claim(source, this);
    if (_disposed || revision != _revision) {
      await preparation._retireResource(r);
      return null;
    }
    _resource = r;
    final player = r.player!;
    bool owns() => !_disposed && identical(_resource, r) && !r.retired;
    _subscriptions.add(
      player.positionStream.listen((p) {
        if (owns()) _positions.add(p);
      }),
    );
    _subscriptions.add(
      player.completionStream.listen((_) {
        if (owns()) {
          r.state = AudioReadiness.prepared;
          _completions.add(null);
        }
      }),
    );
    if (player is AudioErrorSource) {
      _subscriptions.add(
        (player as AudioErrorSource).errors.listen((error) {
          if (owns()) _errors.add(error);
        }),
      );
    }
    return r.duration;
  }

  @override
  Future<void> play() async {
    final r = _resource;
    final revision = _playRevision;
    if (r == null || r.retired || _disposed) return;
    await r.player!.play();
    if (revision != _playRevision || r.retired || _disposed) {
      await r.player!.pause();
      return;
    }
    if (r.player!.isPlaying) r.state = AudioReadiness.playing;
  }

  @override
  void revokePlayback() {
    _playRevision++;
    final player = _resource?.player;
    if (player is AudioPlaybackRevocation) (player as AudioPlaybackRevocation).revokePlayback();
  }

  @override
  Future<void> pause() async {
    _revision++;
    revokePlayback();
    final r = _resource;
    await r?.player?.pause();
    if (r != null && !r.retired) r.state = AudioReadiness.prepared;
  }

  @override
  Future<void> stop() async {
    _revision++;
    revokePlayback();
    await _detach();
  }

  @override
  Future<void> seek(Duration position) async => _resource?.player?.seek(position);
  @override
  Future<void> setVolume(double volume) async => _resource?.player?.setVolume(volume);
  @override
  Future<void> setLoop(bool loop) async => _resource?.player?.setLoop(loop);
  @override
  Duration get position => _resource?.player?.position ?? Duration.zero;
  @override
  bool get isPlaying => _resource?.player?.isPlaying ?? false;
  @override
  Stream<Duration> get positionStream => _positions.stream;
  @override
  Stream<void> get completionStream => _completions.stream;
  @override
  Stream<Object> get errors => _errors.stream;
  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _revision++;
    revokePlayback();
    await _detach();
    preparation._tracks.remove(this);
    if (preparation._tracks.isEmpty) await preparation.dispose();
    await Future.wait([_positions.close(), _completions.close(), _errors.close()]);
  }
}
