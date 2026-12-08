/// 双轨实时混音器（Dual-Track Mixer & Ducking）。
///
/// - BGM 音轨：跨卡片连续播放；按 [BgmPolicy] 决定保持 / 交叉淡入淡出切换 / 静音；
/// - TTS 音轨：每次切卡立即重新开始，播完后按间隔自动循环（循环次数即埋点 `loop_count`）；
/// - 闪避：TTS 发声时通过 [DuckingController] 平滑压低 BGM，结束后平滑恢复。
///
/// 纯 Dart：播放器、时钟、调度器全部注入，测试中用假实现手动推进时间。
library;

import 'dart:async';

import '../../core/clock.dart';
import '../../core/config.dart';
import '../../core/logging.dart';
import '../../domain/entities/card.dart';
import '../../domain/ports/audio_track_player.dart';
import 'ducking_envelope.dart';

/// BGM 切换决策。
sealed class BgmDecision {
  const BgmDecision();
}

/// 保持当前 BGM 不变。
final class BgmKeep extends BgmDecision {
  /// 构造保持决策。
  const BgmKeep();
}

/// 当前无 BGM，直接开始播放。
final class BgmStart extends BgmDecision {
  /// 构造开始决策。
  const BgmStart(this.binding);

  /// 目标 BGM。
  final BgmBinding binding;
}

/// 交叉淡入淡出切换到新曲目。
final class BgmCrossfade extends BgmDecision {
  /// 构造切换决策。
  const BgmCrossfade(this.binding);

  /// 目标 BGM。
  final BgmBinding binding;
}

/// 淡出并静音 BGM。
final class BgmSilence extends BgmDecision {
  /// 构造静音决策。
  const BgmSilence();
}

/// 纯函数：根据当前 BGM 状态与下一张卡的挂载决定如何切换。
///
/// 规则：
/// - 下一张卡无 BGM 挂载 → 保持（音乐不因单卡缺省而中断）；
/// - `silence` → 淡出静音；
/// - 当前没有 BGM 在播 → 开始播放；
/// - `continue` → 保持当前曲目（不重新开始）；
/// - `switch_on_theme` → `theme_key` 变化时交叉淡入淡出，否则保持。
BgmDecision decideBgm({required bool bgmActive, required String? currentThemeKey, required BgmBinding? next}) {
  if (next == null) {
    return const BgmKeep();
  }
  if (next.policy == BgmPolicy.silence) {
    return bgmActive ? const BgmSilence() : const BgmKeep();
  }
  if (!bgmActive) {
    return BgmStart(next);
  }
  switch (next.policy) {
    case BgmPolicy.continue_:
      return const BgmKeep();
    case BgmPolicy.switchOnTheme:
      return next.themeKey == currentThemeKey ? const BgmKeep() : BgmCrossfade(next);
    case BgmPolicy.silence:
      return const BgmSilence();
  }
}

/// 混音器事件。
sealed class MixerEvent {
  const MixerEvent(this.cardToken);

  /// 事件所属的卡片令牌（每次 [DualTrackMixer.enterCard] 递增），用于丢弃过期事件。
  final int cardToken;
}

/// TTS 开始发声。
final class TtsSpeechStarted extends MixerEvent {
  /// 构造事件。
  const TtsSpeechStarted(super.cardToken);
}

/// 旁白暂时停止发声，只更新发声状态，不累加完整循环。
final class TtsSpeechEnded extends MixerEvent {
  const TtsSpeechEnded(super.cardToken);
}

/// TTS 播完一遍。
final class TtsLoopCompleted extends MixerEvent {
  /// 构造事件。
  const TtsLoopCompleted(super.cardToken, this.loopCount);

  /// 当前卡已完成的循环次数。
  final int loopCount;
}

/// BGM 曲目变化。
final class BgmChanged extends MixerEvent {
  /// 构造事件。
  const BgmChanged(super.cardToken, this.trackId);

  /// 新曲目 ID（null 表示静音）。
  final String? trackId;
}

/// 播放失败由生命周期协调器转为显式恢复状态。
final class PlaybackFailed extends MixerEvent {
  const PlaybackFailed(super.cardToken, this.error);
  final Object error;
}

/// 观测应用时间线，调用方流式消费，不在混音器中保存历史。
typedef AudioTimingObserver = void Function(int token, String stage, int monotonicMs);

/// 将资产解析为可播放来源的回调（命中预加载时返回本地文件）。
typedef AudioSourceResolver = FutureOr<AudioSourceSpec> Function(AssetRef asset, {Duration? durationHint});

// 加载不参与淡出完成判定；只有已加载槽位能进入播放或淡出。
enum _BgmState { empty, loading, active, fading }

// 只有当前卡片世代完成加载和播放器配置后才允许播放。
enum _TtsState { empty, loading, ready, failed }

class _BgmSlot {
  _BgmSlot(this.player);

  final AudioTrackPlayer player;
  String? trackId;
  String? themeKey;
  double baseVolume = 0;
  _BgmState state = _BgmState.empty;
  int generation = 0;
  double fadeFrom = 0;
  double fadeTo = 0;
  int fadeStartMs = 0;
  int fadeDurationMs = 0;
  double lastAppliedVolume = -1;

  void clear() {
    generation++;
    state = _BgmState.empty;
    trackId = null;
    themeKey = null;
  }

  double fadeGain(int nowMs) => DuckingEnvelope.interpolate(
    from: fadeFrom,
    to: fadeTo,
    elapsedMs: nowMs - fadeStartMs,
    durationMs: fadeDurationMs,
    curve: DuckCurve.linear,
  );

  bool fadeDone(int nowMs) => nowMs - fadeStartMs >= fadeDurationMs;

  void startFade(double from, double to, int nowMs, int durationMs) {
    fadeFrom = from;
    fadeTo = to;
    fadeStartMs = nowMs;
    fadeDurationMs = durationMs;
  }
}

/// 双轨混音器。
class DualTrackMixer {
  /// 构造混音器。
  factory DualTrackMixer({
    required AudioPlayerFactory playerFactory,
    required AudioSourceResolver resolveSource,
    required Clock clock,
    required Scheduler scheduler,
    bool autoLoop = true,
    Duration loopGap = AppConfig.ttsLoopGap,
    Duration crossfade = AppConfig.bgmCrossfade,
    Duration tickPeriod = AppConfig.mixerTick,
    void Function(int, String, int)? observe,
  }) {
    final tracks = <AudioTrackPlayer>[];
    try {
      for (final name in ['tts', 'bgm-a', 'bgm-b']) {
        tracks.add(playerFactory(name));
      }
      return DualTrackMixer._(
        tracks: tracks,
        resolveSource: resolveSource,
        clock: clock,
        scheduler: scheduler,
        autoLoop: autoLoop,
        loopGap: loopGap,
        crossfade: crossfade,
        tickPeriod: tickPeriod,
        observe: observe,
      );
    } catch (_) {
      // 构造中途失败仍由已建立的音轨负责排空原生资源。
      for (final track in tracks) {
        unawaited(
          track.dispose().catchError((Object error, StackTrace stack) {
            _log.warning('Failed to dispose partially constructed mixer', error, stack);
          }),
        );
      }
      rethrow;
    }
  }

  DualTrackMixer._({
    required List<AudioTrackPlayer> tracks,
    required AudioSourceResolver resolveSource,
    required Clock clock,
    required Scheduler scheduler,
    required this.autoLoop,
    required this.loopGap,
    required this.crossfade,
    required this.tickPeriod,
    required this.observe,
  }) : _resolve = resolveSource,
       _clock = clock,
       _scheduler = scheduler,
       _tts = _SerialTrackPlayer(tracks[0]),
       _bgmA = _BgmSlot(_SerialTrackPlayer(tracks[1])),
       _bgmB = _BgmSlot(_SerialTrackPlayer(tracks[2])) {
    _primary = _bgmA;
    _completionSub = _tts.completionStream.listen((_) => _onTtsCompleted());
    for (final player in [_tts, _bgmA.player, _bgmB.player]) {
      _errorSubs.add(
        (player as _SerialTrackPlayer).errors.listen((error) {
          _observe('failed');
          _emit(PlaybackFailed(_cardToken, error));
        }),
      );
    }
    _positionSub = _tts.positionStream.listen((position) {
      if (_speaking && position > Duration.zero && !_positionObserved) {
        _positionObserved = true;
        _observe('position_observed');
      }
    });
  }

  static const _log = Logger('mixer');

  /// 是否自动循环朗读。
  final bool autoLoop;

  /// 两次朗读之间的间隔。
  final Duration loopGap;

  /// BGM 交叉淡入淡出时长。
  final Duration crossfade;

  /// 音量刷新周期。
  final Duration tickPeriod;
  final AudioTimingObserver? observe;

  final AudioSourceResolver _resolve;
  final Clock _clock;
  final Scheduler _scheduler;
  final AudioTrackPlayer _tts;
  final _BgmSlot _bgmA;
  final _BgmSlot _bgmB;
  late _BgmSlot _primary;
  final DuckingController _ducking = DuckingController();
  final StreamController<MixerEvent> _events = StreamController<MixerEvent>.broadcast();
  StreamSubscription<void>? _completionSub;
  StreamSubscription<Duration>? _positionSub;
  final List<StreamSubscription<Object>> _errorSubs = [];
  final Set<Future<void>> _pendingPlayerOperations = {};
  int get pendingPlayerOperations => _pendingPlayerOperations.length;
  bool _positionObserved = false;
  bool _loopInterrupted = false;
  Object? _pronunciation;
  bool _resumeNarration = false;
  Cancelable? _ticker;
  Cancelable? _loopTimer;

  int _cardToken = 0;
  int? _sampleId;
  String _preparationIdentity = '';
  int _loopCount = 0;
  bool _speaking = false;
  _TtsState _ttsState = _TtsState.empty;
  int? _ttsGeneration;
  bool _paused = false;
  bool _ttsWasPlayingBeforePause = false;
  bool _muted = false;
  double _userBgmVolume = 1.0;
  bool _disposed = false;

  AudioPreparationPort? get preparation => (_tts as _SerialTrackPlayer).preparation;

  String _ttsKey(LearnCard card, String identity) =>
      '$identity/${card.cacheKey}/tts/${card.tts!.audio.sha256}/${card.tts!.durationMs}';
  String _bgmKey(BgmBinding binding, String identity) =>
      '$identity/bgm/${binding.track.id}@${binding.track.revision}/${binding.track.asset.sha256}/${binding.themeKey}/${binding.baseVolume}';

  /// 吸附时先收窄候选；当前预备资源可被接管，其他卡的迟到加载只能释放。
  void retainPreparation(LearnCard card, String identity) {
    preparation?.retain({
      if (card.tts != null) _ttsKey(card, identity),
      if (card.bgm != null) _bgmKey(card.bgm!, identity),
    });
  }

  /// 仅一个后继卡，人声和确需切换的 BGM 最多两个静默准备资源。
  Future<void> prepareNext(LearnCard card, String identity) async {
    final owner = preparation;
    if (owner == null || _disposed) return;
    final decision = decideBgm(
      bgmActive: _primary.state == _BgmState.active,
      currentThemeKey: _primary.themeKey,
      next: card.bgm,
    );
    final bgm = decision is BgmStart || decision is BgmCrossfade ? card.bgm : null;
    final keys = {if (card.tts != null) _ttsKey(card, identity), if (bgm != null) _bgmKey(bgm, identity)};
    owner.retain(keys);
    final token = _cardToken;
    try {
      if (card.tts != null) {
        final tts = card.tts!;
        final source = await _resolve(tts.audio, durationHint: Duration(milliseconds: tts.durationMs));
        if (_disposed || token != _cardToken) return;
        await owner.prepare(source.forPreparation(_ttsKey(card, identity)));
      }
      if (bgm != null) {
        final source = await _resolve(bgm.track.asset, durationHint: Duration(milliseconds: bgm.track.durationMs));
        if (_disposed || token != _cardToken) return;
        await owner.prepare(source.forPreparation(_bgmKey(bgm, identity)));
      }
    } catch (error, stack) {
      // 预备失败不改变当前卡准入；实际进入时仍经过同一路径并显示错误。
      _log.warning('Upcoming audio preparation failed', error, stack);
    }
  }

  /// 混音器事件流。
  Stream<MixerEvent> get events => _events.stream;

  /// TTS 播放位置流（驱动卡拉 OK 字幕）。
  Stream<Duration> get ttsPositionStream => _tts.positionStream;

  /// TTS 当前位置。
  Duration get ttsPosition => _tts.position;

  /// 当前卡片令牌。
  int get cardToken => _cardToken;

  /// TTS 是否正在发声。
  bool get isSpeaking => _speaking;

  /// 当前卡已完成的循环次数。
  int get loopCount => _loopCount;

  /// 是否静音。
  bool get muted => _muted;

  /// 当前 BGM 曲目 ID（无则为 null）。
  String? get currentBgmTrackId => _primary.state == _BgmState.active ? _primary.trackId : null;

  /// 闪避控制器（只读用途：调试面板 / 测试）。
  DuckingController get ducking => _ducking;

  /// 计算当前 BGM 主轨目标音量（测试与调试用）。
  double currentBgmVolume() => _slotVolume(_primary, _clock.monotonicMs());

  /// 进入新卡片：重启 TTS、按策略处理 BGM、更新闪避参数。返回本次卡片令牌。
  Future<int> enterCard(LearnCard card, {int? sampleId, String? preparationIdentity}) async {
    _ensureNotDisposed();
    _clearPronunciation();
    final token = ++_cardToken;
    _sampleId = sampleId ?? token;
    _preparationIdentity = preparationIdentity ?? '$token/${card.cacheKey}';
    _positionObserved = false;
    _loopInterrupted = false;
    _observe('enter');
    _ttsGeneration = token;
    _ttsState = card.tts == null ? _TtsState.empty : _TtsState.loading;
    _ttsWasPlayingBeforePause = false;
    // 切卡同步撤销未完成的槽位所有权，迟到解析不得重新激活。
    final cancelledSlots = <_BgmSlot>[];
    for (final slot in [_bgmA, _bgmB]) {
      if (slot.state == _BgmState.loading) {
        slot.clear();
        cancelledSlots.add(slot);
      }
    }
    final now = _clock.monotonicMs();
    _loopTimer?.cancel();
    _loopTimer = null;
    _loopCount = 0;
    if (_speaking) {
      _speaking = false;
      _ducking.speechEnded(now);
    }
    _ducking.updateParams(card.ducking, now);
    _ensureTicker();

    // 先停掉上一张卡的人声，保证切卡瞬间不会串音
    await _tts.stop();
    for (final slot in cancelledSlots) {
      if (token != _cardToken || _disposed) return token;
      await slot.player.stop();
    }
    if (token != _cardToken || _disposed) return token;
    await _applyBgm(
      decideBgm(bgmActive: _primary.state == _BgmState.active, currentThemeKey: _primary.themeKey, next: card.bgm),
      token,
    );

    if (token != _cardToken || _disposed) return token;
    final tts = card.tts;
    if (tts == null || token != _cardToken) {
      return token;
    }
    try {
      final source = (await _resolve(
        tts.audio,
        durationHint: Duration(milliseconds: tts.durationMs),
      )).forPreparation(_ttsKey(card, _preparationIdentity));
      if (token != _cardToken || _disposed) return token;
      _observe('verified_file');
      await _tts.load(source);
      if (token != _cardToken || _disposed) {
        return token;
      }
      _observe('load_completed');
      await _tts.setLoop(false);
      if (token != _cardToken || _disposed) return token;
      await _tts.setVolume(_muted ? 0 : 1);
      if (token != _cardToken || _disposed) return token;
      _ttsState = _TtsState.ready;
      if (!_paused) {
        await _startSpeech(token);
      }
    } catch (e, st) {
      if (token == _cardToken && !_disposed) {
        _ttsState = _TtsState.failed;
        _observe('failed');
        _emit(PlaybackFailed(token, e));
        await _tts.stop();
      }
      _log.warning('Failed to load TTS for card ${card.id} ', e, st);
    }
    return token;
  }

  /// 新曝光在缓冲前同步撤销旧人声及迟到加载，保留已播放的跨卡 BGM。
  Future<void> leaveCard() async {
    _clearPronunciation();
    _cardToken++;
    _sampleId = null;
    _ttsGeneration = null;
    _ttsState = _TtsState.empty;
    _ttsWasPlayingBeforePause = false;
    _loopTimer?.cancel();
    _loopTimer = null;
    _loopCount = 0;
    if (_speaking) {
      _speaking = false;
      _ducking.speechEnded(_clock.monotonicMs());
    }
    final stops = <Future<void>>[_tts.stop()];
    for (final slot in [_bgmA, _bgmB]) {
      if (slot.state == _BgmState.loading) {
        slot.clear();
        stops.add(slot.player.stop());
      }
    }
    await Future.wait(stops);
  }

  /// 本机发音与录制旁白共用闪避。只有录制旁白的完成事件计入反馈。
  Future<void> withPronunciation(Future<void> Function() speak) async {
    if (_disposed || _paused || _muted) return;
    final request = Object();
    final token = _cardToken;
    _pronunciation = request;
    _resumeNarration = _resumeNarration || _speaking;
    final wasSpeaking = _speaking;
    _speaking = false;
    _ducking.speechStarted(_clock.monotonicMs());
    _ensureTicker();
    _tick(force: true);
    try {
      if (wasSpeaking) {
        _emit(TtsSpeechEnded(token));
      }
      if (_ttsReady(token) && _resumeNarration) await _tts.pause();
      if (identical(_pronunciation, request) && !_paused && !_muted) await speak();
    } finally {
      if (identical(_pronunciation, request)) {
        final resumeNarration = _resumeNarration;
        _clearPronunciation();
        if (_paused) {
          _ttsWasPlayingBeforePause = _ttsWasPlayingBeforePause || resumeNarration;
        } else if (resumeNarration) {
          await _startSpeech(token);
        }
      }
    }
  }

  void _clearPronunciation() {
    if (_pronunciation == null) return;
    _pronunciation = null;
    _resumeNarration = false;
    _ducking.speechEnded(_clock.monotonicMs());
  }

  /// 重新朗读当前卡（例如用户点击“重播”）。
  Future<void> replay() async {
    final token = _cardToken;
    if (!_ttsReady(token) || _paused) {
      return;
    }
    _loopTimer?.cancel();
    await _tts.seek(Duration.zero);
    if (!_ttsReady(token) || _paused) return;
    _loopInterrupted = false;
    await _startSpeech(token);
  }

  /// App 进入后台：暂停全部音轨并停止刷新。
  Future<void> pause() async {
    if (_paused) {
      return;
    }
    _paused = true;
    _ttsWasPlayingBeforePause = _ttsReady(_cardToken) && (_tts.isPlaying || _resumeNarration);
    if (_speaking || _resumeNarration) _loopInterrupted = true;
    _clearPronunciation();
    _observe('paused');
    _loopTimer?.cancel();
    _loopTimer = null;
    final now = _clock.monotonicMs();
    if (_speaking) {
      _speaking = false;
      _ducking.speechEnded(now);
    }
    _ticker?.cancel();
    _ticker = null;
    await Future.wait([_tts.pause(), _bgmA.player.pause(), _bgmB.player.pause()]);
  }

  /// App 回到前台：恢复 BGM 与被打断的朗读。
  Future<void> resume() async {
    if (!_paused) {
      return;
    }
    _paused = false;
    final token = _cardToken;
    if (_loopInterrupted) _observe('resume_requested');
    _ensureTicker();
    if (_primary.state == _BgmState.active) {
      await _primary.player.play();
    }
    if (_paused || token != _cardToken || _disposed) return;
    if (_ttsReady(token) && _ttsWasPlayingBeforePause) {
      await _startSpeech(token);
    } else if (_ttsReady(token) && autoLoop) {
      _scheduleLoop(token);
    }
  }

  /// 设置静音（同时作用于 BGM 与 TTS）。
  Future<void> setMuted(bool muted) async {
    _muted = muted;
    await _tts.setVolume(muted ? 0 : 1);
    _tick(force: true);
  }

  /// 设置用户 BGM 音量系数 0~1。
  void setUserBgmVolume(double volume) {
    _userBgmVolume = volume.clamp(0.0, 1.0);
    _tick(force: true);
  }

  /// 停止全部播放（登出 / 离开信息流）。
  Future<void> stopAll() async {
    _clearPronunciation();
    _cardToken++;
    _sampleId = null;
    _ttsGeneration = null;
    _ttsState = _TtsState.empty;
    _ttsWasPlayingBeforePause = false;
    _loopTimer?.cancel();
    _loopTimer = null;
    _ticker?.cancel();
    _ticker = null;
    _speaking = false;
    _ducking.reset();
    for (final slot in [_bgmA, _bgmB]) {
      slot.clear();
    }
    final clearing = preparation?.clear();
    await Future.wait([_tts.stop(), _bgmA.player.stop(), _bgmB.player.stop(), ?clearing]);
  }

  /// 释放资源。
  Future<void> dispose() async {
    if (_disposed) {
      return;
    }
    _disposed = true;
    _loopTimer?.cancel();
    _ticker?.cancel();
    await _completionSub?.cancel();
    await _positionSub?.cancel();
    for (final sub in _errorSubs) {
      await sub.cancel();
    }
    await stopAll();
    await _events.close();
    await _tts.dispose();
    await _bgmA.player.dispose();
    await _bgmB.player.dispose();
  }

  /// 音量刷新（由调度器周期调用；测试中可直接调用）。
  void tick() => _tick();

  bool _ttsReady(int token) =>
      !_disposed && token == _cardToken && _ttsGeneration == token && _ttsState == _TtsState.ready;

  Future<void> _startSpeech(int token) async {
    if (!_ttsReady(token) || _paused) {
      return;
    }
    if (_pronunciation != null) {
      _resumeNarration = true;
      return;
    }
    _speaking = true;
    _ducking.speechStarted(_clock.monotonicMs());
    _emit(TtsSpeechStarted(token));
    _tick(force: true);
    _observe('play_requested');
    await _tts.play();
    if (_paused || !_ttsReady(token)) return;
    _observe('play_returned');
  }

  void _onTtsCompleted() {
    if (!_ttsReady(_cardToken) || !_speaking || _paused) {
      return;
    }
    final token = _cardToken;
    _speaking = false;
    _ducking.speechEnded(_clock.monotonicMs());
    if (_loopInterrupted) {
      _emit(TtsSpeechEnded(token));
    } else {
      _loopCount++;
      _emit(TtsLoopCompleted(token, _loopCount));
    }
    if (autoLoop && !_paused) {
      _scheduleLoop(token);
    }
  }

  void _scheduleLoop(int token) {
    _loopTimer?.cancel();
    if (!_ttsReady(token) || _paused) return;
    _loopTimer = _scheduler.schedule(loopGap, () {
      _loopTimer = null;
      if (!_ttsReady(token) || _paused) {
        return;
      }
      unawaited(() async {
        await _tts.seek(Duration.zero);
        if (!_ttsReady(token) || _paused) return;
        _loopInterrupted = false;
        await _startSpeech(token);
      }());
    });
  }

  Future<void> _applyBgm(BgmDecision decision, int token) async {
    final now = _clock.monotonicMs();
    switch (decision) {
      case BgmKeep():
        return;
      case BgmSilence():
        _primary.startFade(_primary.fadeGain(now), 0, now, crossfade.inMilliseconds);
        _primary.state = _BgmState.fading;
        _emit(BgmChanged(token, null));
      case BgmStart(:final binding):
        await _loadInto(_primary, binding, token);
      case BgmCrossfade(:final binding):
        final outgoing = _primary;
        final incoming = identical(_primary, _bgmA) ? _bgmB : _bgmA;
        outgoing.startFade(outgoing.fadeGain(now), 0, now, crossfade.inMilliseconds);
        outgoing.state = _BgmState.fading;
        _primary = incoming;
        await _loadInto(incoming, binding, token);
    }
  }

  Future<void> _loadInto(_BgmSlot slot, BgmBinding binding, int token) async {
    final track = binding.track;
    final generation = ++slot.generation;
    bool ownsSlot() =>
        !_disposed && token == _cardToken && slot.generation == generation && slot.state == _BgmState.loading;
    slot
      ..trackId = track.id
      ..themeKey = binding.themeKey
      ..baseVolume = binding.baseVolume.clamp(0.0, 1.0)
      ..state = _BgmState.loading
      ..lastAppliedVolume = -1;
    try {
      await slot.player.stop();
      if (!ownsSlot()) return;
      final source = (await _resolve(
        track.asset,
        durationHint: Duration(milliseconds: track.durationMs),
      )).forPreparation(_bgmKey(binding, _preparationIdentity));
      if (!ownsSlot()) return;
      await slot.player.load(source);
      if (!ownsSlot()) return;
      await slot.player.setLoop(true);
      if (!ownsSlot()) return;
      await slot.player.setVolume(0);
      if (!ownsSlot()) return;
      // 验证和加载完成才开始淡入，等待耗时不改变槽位身份或淡入进度。
      slot.startFade(0, 1, _clock.monotonicMs(), crossfade.inMilliseconds);
      slot.state = _BgmState.active;
      if (!_paused) {
        await slot.player.play();
      }
      _emit(BgmChanged(token, binding.track.id));
    } catch (e, st) {
      _log.warning('Failed to load BGM ${track.id}', e, st);
      if (slot.generation == generation && token == _cardToken && !_disposed) {
        _observe('failed');
        _emit(PlaybackFailed(token, e));
        slot.clear();
        await slot.player.stop();
      }
    }
  }

  double _slotVolume(_BgmSlot slot, int now) {
    if (_muted || slot.state == _BgmState.empty || slot.state == _BgmState.loading) {
      return 0;
    }
    final v = slot.baseVolume * _userBgmVolume * _ducking.gainAt(now) * slot.fadeGain(now);
    return v.clamp(0.0, 1.0);
  }

  void _tick({bool force = false}) {
    if (_disposed) {
      return;
    }
    final now = _clock.monotonicMs();
    for (final slot in [_bgmA, _bgmB]) {
      if (slot.state == _BgmState.empty || slot.state == _BgmState.loading) {
        continue;
      }
      final v = _slotVolume(slot, now);
      // 变化很小时跳过以减少平台调用；但包络稳定时必须精确落到目标值
      final settled = _ducking.isSettled(now) && slot.fadeDone(now);
      if (force || (v - slot.lastAppliedVolume).abs() > 0.001 || (settled && v != slot.lastAppliedVolume)) {
        slot.lastAppliedVolume = v;
        _runPlayerOperation(slot.player.setVolume(v));
      }
      // 淡出完成的旧曲目彻底停止，释放解码资源
      if (slot.state == _BgmState.fading && slot.fadeDone(now)) {
        slot.clear();
        _runPlayerOperation(slot.player.stop());
      }
    }
  }

  void _ensureTicker() {
    if (_ticker != null || _paused || _disposed) {
      return;
    }
    _ticker = _scheduler.periodic(tickPeriod, _tick);
  }

  void _runPlayerOperation(Future<void> operation) {
    if (!_pendingPlayerOperations.add(operation)) return;
    final token = _cardToken;
    unawaited(
      operation.whenComplete(() => _pendingPlayerOperations.remove(operation)).catchError((Object error) {
        if (_disposed || token != _cardToken) return;
        _observe('failed');
        _emit(PlaybackFailed(token, error));
      }),
    );
  }

  void _emit(MixerEvent e) {
    if (!_events.isClosed && e.cardToken == _cardToken && !_disposed) {
      _events.add(e);
    }
  }

  void _ensureNotDisposed() {
    if (_disposed) {
      throw StateError('DualTrackMixer used after dispose');
    }
  }

  void _observe(String stage) {
    final sampleId = _sampleId;
    if (sampleId != null) observe?.call(sampleId, stage, _clock.monotonicMs());
  }
}

// 原生操作顺序与调用顺序一致，暂停或停止同步撤销排队中的播放请求。
class _SerialTrackPlayer implements AudioTrackPlayer, AudioErrorSource {
  _SerialTrackPlayer(this._player);
  final AudioTrackPlayer _player;
  AudioPreparationPort? get preparation =>
      _player is AudioPreparationParticipant ? (_player as AudioPreparationParticipant).preparation : null;
  double? _desiredVolume;
  Future<void>? _volumeDrain;
  Future<void> _tail = Future.value();
  int _revision = 0;
  int _sourceRevision = 0;
  int _queued = 0;
  void _revokePlayback() {
    if (_player is AudioPlaybackRevocation) (_player as AudioPlaybackRevocation).revokePlayback();
  }

  Future<T> _queue<T>(Future<T> Function() operation) {
    _queued++;
    final task = _queued == 1 ? Future<T>.sync(operation) : _tail.then((_) => operation());
    _tail = task.then<void>((_) {}, onError: (Object _) {}).whenComplete(() => _queued--);
    return task;
  }

  @override
  Future<Duration?> load(AudioSourceSpec source) {
    _revision++;
    final revision = ++_sourceRevision;
    return _queue(() async => revision == _sourceRevision ? _player.load(source) : null);
  }

  @override
  Future<void> play() {
    final revision = _revision;
    return _queue(() async {
      if (revision == _revision) await _player.play();
    });
  }

  @override
  Future<void> pause() {
    _revokePlayback();
    _revision++;
    return _queue(_player.pause);
  }

  @override
  Future<void> stop() {
    _revokePlayback();
    _revision++;
    _sourceRevision++;
    return _queue(_player.stop);
  }

  @override
  Future<void> seek(Duration position) => _queue(() => _player.seek(position));
  @override
  Future<void> setVolume(double volume) {
    _desiredVolume = volume;
    final existing = _volumeDrain;
    if (existing != null) return existing;
    final completion = Completer<void>();
    _volumeDrain = completion.future;
    unawaited(() async {
      try {
        while (_desiredVolume != null) {
          final value = _desiredVolume!;
          _desiredVolume = null;
          await _player.setVolume(value);
        }
        _volumeDrain = null;
        completion.complete();
      } catch (error, stack) {
        _volumeDrain = null;
        completion.completeError(error, stack);
      }
    }());
    return completion.future;
  }

  @override
  Future<void> setLoop(bool loop) => _queue(() => _player.setLoop(loop));
  @override
  Duration get position => _player.position;
  @override
  bool get isPlaying => _player.isPlaying;
  @override
  Stream<Duration> get positionStream => _player.positionStream;
  @override
  Stream<void> get completionStream => _player.completionStream;
  @override
  Stream<Object> get errors =>
      _player is AudioErrorSource ? (_player as AudioErrorSource).errors : const Stream.empty();
  @override
  Future<void> dispose() {
    _revokePlayback();
    _revision++;
    _sourceRevision++;
    return _queue(_player.dispose);
  }
}
