/// 桌面 SoLoud 适配器；只加载已校验、本次几何检查通过的整数 PCM。
library;

import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter_soloud/flutter_soloud.dart';

import '../../core/clock.dart';
import '../../core/config.dart';
import '../../domain/ports/audio_track_player.dart';
import 'pcm_geometry.dart';

/// 所有账号共享引擎设备，资源与音轨仍由各自准备池独占。
class SoLoudRuntime {
  static Future<void>? _initializing;
  static int _owners = 0;
  static int _sourceId = 0;
  static Future<void> acquire() async {
    _owners++;
    try {
      await (_initializing ??= SoLoud.instance.init(
        linuxAudioBackend: Platform.isLinux ? LinuxAudioBackend.pulseAudio : LinuxAudioBackend.auto,
      ));
    } catch (_) {
      _owners--;
      if (_owners == 0) _initializing = null;
      rethrow;
    }
  }

  static void release() {
    if (--_owners == 0) {
      SoLoud.instance.deinit();
      _initializing = null;
    }
  }
}

class SoLoudTrackPlayer implements AudioTrackPlayer, AudioErrorSource, AudioBackendReadiness, AudioPlaybackRevocation {
  SoLoudTrackPlayer({required Scheduler scheduler}) : _scheduler = scheduler;
  final Scheduler _scheduler;
  final _positions = StreamController<Duration>.broadcast();
  final _completions = StreamController<void>.broadcast();
  final _errors = StreamController<Object>.broadcast();
  AudioSource? _source;
  SoundHandle? _handle;
  StreamSubscription<StreamSoundEvent>? _events;
  Cancelable? _ticker;
  Duration _position = Duration.zero;
  bool _playingIntent = false;
  bool _acquired = false;
  bool _disposed = false;
  bool _loop = false;
  double _volume = 1;
  int _revision = 0;
  int? _bytes;

  @override
  bool get backendReady => _source != null && !_disposed;
  @override
  int? get decodedBytes => _bytes;

  @override
  Future<Duration?> load(AudioSourceSpec source) async {
    if (_disposed || _source != null) throw StateError('Audio resource cannot be reloaded');
    final path = source.localPath;
    if (path == null) throw StateError('Audio requires a verified local asset');
    final file = await File(path).open();
    try {
      if (await file.length() > maxPcmFileBytes) throw const FormatException('PCM file budget exceeded');
      final bytes = await file.read(maxPcmFileBytes + 1);
      if (source.assetDigest != null && crypto.sha256.convert(bytes).toString() != source.assetDigest) {
        throw const FormatException('Audio asset changed after integrity verification');
      }
      final geometry = await inspectPcmBytes(bytes);
      if (source.pcmBudgetBytes != null && geometry.decodedBytes > source.pcmBudgetBytes!) {
        throw StateError('Audio PCM geometry exceeds the reserved payload budget');
      }
      await SoLoudRuntime.acquire();
      _acquired = true;
      // 独立名字避免同摘要或跨账号的原生资源被隐式共用。
      _source = await SoLoud.instance.loadMem('memoswish-${++SoLoudRuntime._sourceId}', bytes, mode: LoadMode.memory);
      _bytes = geometry.decodedBytes;
      if ((SoLoud.instance.getLength(_source!) - geometry.duration).inMicroseconds.abs() >
          1000000 ~/ geometry.sampleRate) {
        throw StateError('SoLoud decoded PCM geometry mismatch');
      }
      _events = _source!.soundEvents.listen((event) {
        if (event.event != SoundEventType.handleIsNoMoreValid ||
            event.handle != _handle ||
            _handle == null ||
            _disposed) {
          return;
        }
        // 显式 stop/dispose 先撤销句柄，pause 先撤销意图；受保护的当前 WAV 不会被抢占。
        final natural = _playingIntent && !_loop;
        _handle = null;
        _ticker?.cancel();
        _ticker = null;
        _playingIntent = false;
        if (natural) {
          _position = geometry.duration;
          _positions.add(_position);
          _completions.add(null);
        } else if (_loop) {
          _errors.add(StateError('SoLoud looping voice invalidated'));
        }
      });
      return geometry.duration;
    } finally {
      await file.close();
    }
  }

  @override
  Future<void> play() async {
    final source = _source;
    if (_disposed || source == null) throw StateError('Audio backend is not prepared');
    final revision = _revision;
    // 原生 play 不传播设备启动失败，显式等待设备后才允许发声。
    await SoLoud.instance.startAudioDevice();
    if (_disposed || revision != _revision) return;
    final handle = _handle;
    if (handle != null && SoLoud.instance.getIsValidVoiceHandle(handle)) {
      SoLoud.instance.setPause(handle, false);
    } else {
      final next = SoLoud.instance.play(source, volume: _volume, looping: _loop, paused: true);
      if (!SoLoud.instance.getIsValidVoiceHandle(next)) throw StateError('SoLoud did not create a voice');
      _handle = next;
      SoLoud.instance.setProtectVoice(next, true);
      if (_position > Duration.zero) SoLoud.instance.seek(next, _position);
      SoLoud.instance.setPause(next, false);
    }
    _playingIntent = true;
    _ticker ??= _scheduler.periodic(AppConfig.mixerTick, () {
      try {
        if (isPlaying) {
          _position = SoLoud.instance.getPosition(_handle!);
          _positions.add(_position);
        }
      } catch (error) {
        _errors.add(error);
      }
    });
  }

  @override
  void revokePlayback() {
    _revision++;
    _playingIntent = false;
  }

  @override
  Future<void> pause() async {
    _revision++;
    _playingIntent = false;
    final h = _handle;
    if (h != null && SoLoud.instance.getIsValidVoiceHandle(h)) {
      _position = SoLoud.instance.getPosition(h);
      SoLoud.instance.setPause(h, true);
    }
    _ticker?.cancel();
    _ticker = null;
  }

  @override
  Future<void> stop() async {
    _revision++;
    _playingIntent = false;
    final h = _handle;
    _handle = null;
    _ticker?.cancel();
    _ticker = null;
    _position = Duration.zero;
    if (h != null) await SoLoud.instance.stop(h);
  }

  @override
  Future<void> seek(Duration position) async {
    _position = position;
    final h = _handle;
    if (h != null && SoLoud.instance.getIsValidVoiceHandle(h)) SoLoud.instance.seek(h, position);
  }

  @override
  Future<void> setVolume(double volume) async {
    _volume = volume.clamp(0.0, 1.0);
    final h = _handle;
    if (h != null && SoLoud.instance.getIsValidVoiceHandle(h)) SoLoud.instance.setVolume(h, _volume);
  }

  @override
  Future<void> setLoop(bool loop) async {
    _loop = loop;
    final h = _handle;
    if (h != null && SoLoud.instance.getIsValidVoiceHandle(h)) SoLoud.instance.setLooping(h, loop);
  }

  @override
  Duration get position => _position;
  @override
  bool get isPlaying =>
      !_disposed &&
      _handle != null &&
      SoLoud.instance.getIsValidVoiceHandle(_handle!) &&
      !SoLoud.instance.getPause(_handle!);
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
    await stop();
    await _events?.cancel();
    if (_source != null) {
      await SoLoud.instance.disposeSource(_source!);
      _source = null;
      _bytes = null;
    }
    if (_acquired) {
      SoLoudRuntime.release();
      _acquired = false;
    }
    await Future.wait([_positions.close(), _completions.close(), _errors.close()]);
  }
}
