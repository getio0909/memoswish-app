/// 前后台、系统中断与用户恢复共同决定播放准入。
library;

import 'dart:async';

import '../../domain/ports/audio_session.dart';

enum PlaybackBlocker { background, focus, reader, explicitResume, retired }

/// 卡片意图、焦点获取与中断恢复的显式准入状态。
enum AudioAdmissionState { idle, activating, active, interrupted, blocked, retiring, retired }

class AudioCoordinator {
  AudioCoordinator({required AudioSessionPort session, required this.onBlocked, required this.onFailure})
    : _session = session {
    _subscription = session.events.listen(_onUpdate, onError: fail);
  }
  final AudioSessionPort _session;
  final void Function(bool blocked) onBlocked;
  final void Function(Object error) onFailure;
  final Set<PlaybackBlocker> _blockers = {};
  late final StreamSubscription<AudioSessionUpdate> _subscription;
  Future<void> _pending = Future.value();
  bool _configured = false;
  bool _intent = false;
  bool _needed = true;
  int? _cardGeneration;
  int? _playbackGeneration;
  bool _granted = false;
  int? _epoch;
  int _endedEpoch = 0;
  int _sessionRevision = -1;
  bool _acceptUpdates = false;
  final Set<AudioInterruptionCause> _causes = {};
  bool _unconfirmedDuckOverridden = false;
  bool _releaseRequired = false;
  AudioAdmissionState _state = AudioAdmissionState.idle;
  // null 表示尚未激活，避免把首次加载等待误当成系统中断。
  bool? _blocked;
  bool _running = false;
  bool _dirty = false;
  int _revision = 0;

  bool get blocked => _blocked ?? true;
  Set<PlaybackBlocker> get blockers => Set.unmodifiable(_blockers);

  /// 是否有原因不能播放；没有声音要播放时，等待用户恢复声音不妨碍学习。
  bool get obstructed =>
      _needed ? _blockers.isNotEmpty : _blockers.any((blocker) => blocker != PlaybackBlocker.explicitResume);
  AudioAdmissionState get state => _state;

  /// 吸附立即撤销上一张卡的播放所有权，已持有的焦点可供当前卡复用。
  void beginCard(int generation) {
    if (_state == AudioAdmissionState.retired) return;
    _cardGeneration = generation;
    _playbackGeneration = null;
    _intent = true;
    _reconcile();
  }

  /// 当前卡没有声音或已静音时不占用系统音频，学习者正在听的音乐不受影响。
  void setNeeded(bool needed) {
    if (_state == AudioAdmissionState.retired || needed == _needed) return;
    _needed = needed;
    if (!needed) {
      _releaseRequired = _releaseRequired || _acceptUpdates;
      _endEpoch();
    }
    _reconcile();
  }

  bool canResume(int generation) =>
      _state == AudioAdmissionState.active && _cardGeneration == generation && _playbackGeneration == generation;

  void setIntent(bool active, {int? generation}) {
    if (_state == AudioAdmissionState.retired) return;
    if (active) {
      if (generation != null && generation != _cardGeneration) return;
      _cardGeneration ??= 0;
      _playbackGeneration = _cardGeneration;
      if (_intent) return;
    } else {
      if (!_intent) return;
      _cardGeneration = null;
      _playbackGeneration = null;
      // 原生请求被放弃后，不再等待该请求的恢复回调。
      _endEpoch();
      _releaseRequired = true;
    }
    _intent = active;
    _reconcile();
  }

  void setBackground(bool background) {
    if (background) {
      _blockers.add(PlaybackBlocker.background);
    } else {
      _blockers.remove(PlaybackBlocker.background);
    }
    _reconcile();
  }

  void setReader(bool open) {
    if (_state == AudioAdmissionState.retired) return;
    if (open) {
      _blockers.add(PlaybackBlocker.reader);
    } else {
      _blockers.remove(PlaybackBlocker.reader);
    }
    _reconcile();
  }

  void resumeExplicitly() {
    _blockers.remove(PlaybackBlocker.explicitResume);
    if (_causes.contains(AudioInterruptionCause.unconfirmedDuck)) _unconfirmedDuckOverridden = true;
    _syncFocusBlocker();
    _reconcile();
  }

  void fail(Object error) {
    if (_blockers.contains(PlaybackBlocker.retired)) return;
    _blockers.add(PlaybackBlocker.explicitResume);
    onFailure(error);
    _reconcile();
  }

  void _endEpoch() {
    if (_epoch != null) _endedEpoch = _epoch!;
    _epoch = null;
    _sessionRevision = -1;
    _acceptUpdates = false;
    _causes.clear();
    _unconfirmedDuckOverridden = false;
    _blockers.remove(PlaybackBlocker.focus);
    _granted = false;
  }

  void _onUpdate(AudioSessionUpdate update) {
    if (_state == AudioAdmissionState.retired || !_acceptUpdates || update.epoch <= _endedEpoch) return;
    AudioSessionEvent? event;
    switch (update) {
      case AudioSessionSnapshot():
        if (_epoch != null &&
            (update.epoch < _epoch! || (update.epoch == _epoch && update.revision <= _sessionRevision))) {
          return;
        }
        _epoch = update.epoch;
        _sessionRevision = update.revision;
        _granted = update.granted;
        _causes
          ..clear()
          ..addAll(update.causes);
        event = update.event;
      case AudioSessionEdge():
        if (update.epoch != _epoch || update.revision <= _sessionRevision) return;
        _sessionRevision = update.revision;
        event = update.event;
        if (event == AudioSessionEvent.interruptionBegan) _causes.add(update.cause);
        if (event == AudioSessionEvent.interruptionEnded) _causes.remove(update.cause);
    }
    // 同一未确认原因的后续完整快照不能撤销用户选择；新注册或重新确认则重新阻塞。
    if (!_causes.contains(AudioInterruptionCause.unconfirmedDuck) ||
        _causes.contains(AudioInterruptionCause.duck) ||
        event == AudioSessionEvent.noisy ||
        event == AudioSessionEvent.permanentLoss) {
      _unconfirmedDuckOverridden = false;
    }
    switch (event) {
      case AudioSessionEvent.unknownEnd:
      case AudioSessionEvent.permanentLoss:
        _granted = false;
        _causes.removeWhere((cause) => cause != AudioInterruptionCause.unconfirmedDuck);
        _blockers.add(PlaybackBlocker.explicitResume);
      case AudioSessionEvent.noisy:
        _blockers.add(PlaybackBlocker.explicitResume);
      default:
        break;
    }
    _syncFocusBlocker();
    _reconcile();
  }

  void _syncFocusBlocker() {
    if (_causes.every((cause) => cause == AudioInterruptionCause.unconfirmedDuck && _unconfirmedDuckOverridden)) {
      _blockers.remove(PlaybackBlocker.focus);
    } else {
      _blockers.add(PlaybackBlocker.focus);
    }
  }

  void _notify(bool value) {
    if (_blocked == value) return;
    _blocked = value;
    onBlocked(value);
  }

  void _reconcile() {
    if (_blockers.contains(PlaybackBlocker.retired)) return;
    _revision++;
    if (!_intent || obstructed) {
      _state = !_intent
          ? AudioAdmissionState.idle
          : _blockers.contains(PlaybackBlocker.focus)
          ? AudioAdmissionState.interrupted
          : AudioAdmissionState.blocked;
      _notify(true);
    } else if (_needed && !_granted) {
      // 正在等焦点：不沿用之前的放行或阻塞，得到结果后再通知。
      _blocked = null;
    }
    _dirty = true;
    if (_running) return;
    _running = true;
    // 只保留一个运行者和最新状态，焦点请求迟迟不返回时也不积累事件 Future。
    _pending = _drain().whenComplete(() {
      _running = false;
      if (_dirty) _reconcile();
    });
  }

  Future<void> _drain() async {
    while (_dirty && !_blockers.contains(PlaybackBlocker.retired)) {
      _dirty = false;
      final revision = _revision;
      try {
        if (_releaseRequired) {
          _state = AudioAdmissionState.retiring;
          _releaseRequired = false;
          await _session.deactivate();
          _granted = false;
          // 释放期间的新意图由下一轮处理，旧完成不能直接授予播放权。
          _dirty = true;
          continue;
        }
        if (!_intent) {
          _state = AudioAdmissionState.idle;
          continue;
        }
        // 瞬时中断保留焦点请求，提前 abandon 会丢失 Android 的 gain 回调。
        if (obstructed) {
          _state = _blockers.contains(PlaybackBlocker.focus)
              ? AudioAdmissionState.interrupted
              : AudioAdmissionState.blocked;
          continue;
        }
        if (_granted || !_needed) {
          _state = AudioAdmissionState.active;
          _notify(false);
          continue;
        }
        _state = AudioAdmissionState.activating;
        if (!_configured) {
          await _session.configure();
          _configured = true;
        }
        if (revision != _revision) continue;
        _acceptUpdates = true;
        final snapshot = await _session.activate();
        _onUpdate(snapshot);
        if (_state == AudioAdmissionState.retired || _releaseRequired || !_intent || !_needed) continue;
        if (!snapshot.granted && !_granted) {
          fail(StateError('Audio focus denied'));
          continue;
        }
        // 快照及在途的新事件已经统一进入状态机，由下一轮检查全部所有者。
        _dirty = true;
      } catch (error) {
        // 释放失败保持阻塞，避免失败递归重试。
        if (_blockers.isEmpty) {
          fail(error);
        } else {
          onFailure(error);
        }
      }
    }
  }

  Future<void> dispose() async {
    _endEpoch();
    _blockers.add(PlaybackBlocker.retired);
    _intent = false;
    _cardGeneration = null;
    _playbackGeneration = null;
    _state = AudioAdmissionState.retired;
    _revision++;
    _dirty = false;
    _notify(true);
    await _subscription.cancel();
    await _pending;
    await _session.deactivate();
  }
}
