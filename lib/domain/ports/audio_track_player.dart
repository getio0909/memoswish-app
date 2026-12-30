/// 音频播放端口（Port）。
///
/// 引擎层的 [DualTrackMixer] 只依赖这个接口；
/// 数据层提供 just_audio 与桌面 SoLoud 实现，测试中使用可手动驱动的假实现。
library;

/// 音频来源：生产适配器只接受仓储校验后的本地文件。
class AudioSourceSpec {
  /// 构造音频来源。
  const AudioSourceSpec({
    required this.uri,
    this.localPath,
    this.headers = const {},
    this.durationHint,
    this.debugLabel,
    this.preparationKey,
    this.assetDigest,
    this.pcmBudgetBytes,
  });

  /// 在线地址（绝对 URL）。
  final Uri uri;

  /// 已校验的本地缓存路径；文件就绪不代表已解码或实际发声。
  final String? localPath;

  /// 保留测试来源兼容；生产资产播放不使用网络请求头。
  final Map<String, String> headers;

  /// 已知时长（来自协议 `duration_ms`），静默播放器据此模拟进度。
  final Duration? durationHint;

  /// 调试标签（日志用）。
  final String? debugLabel;

  /// 完整会话内卡片、投递、角色、摘要与播放参数身份。
  final String? preparationKey;

  /// 仅供本范围内失效通知关联，不单独授予播放权。
  final String? assetDigest;

  /// 分配前预留的 PCM 上界，适配器须在解码前再次核对。
  final int? pcmBudgetBytes;

  AudioSourceSpec withPcmBudget(int bytes) => AudioSourceSpec(
    uri: uri,
    localPath: localPath,
    headers: headers,
    durationHint: durationHint,
    debugLabel: debugLabel,
    preparationKey: preparationKey,
    assetDigest: assetDigest,
    pcmBudgetBytes: bytes,
  );

  AudioSourceSpec forPreparation(String key) => AudioSourceSpec(
    uri: uri,
    localPath: localPath,
    headers: headers,
    durationHint: durationHint,
    debugLabel: debugLabel,
    preparationKey: key,
    assetDigest: assetDigest,
    pcmBudgetBytes: pcmBudgetBytes,
  );

  /// 是否来自本地缓存。
  bool get isLocal => localPath != null;
}

/// 单条音轨播放器抽象。
abstract interface class AudioTrackPlayer {
  /// 加载音频来源（会停止当前播放），返回实际时长（未知时为 null）。
  Future<Duration?> load(AudioSourceSpec source);

  /// 开始 / 继续播放。
  Future<void> play();

  /// 暂停。
  Future<void> pause();

  /// 停止并回到起点。
  Future<void> stop();

  /// 跳转。
  Future<void> seek(Duration position);

  /// 设置音量 0~1。
  Future<void> setVolume(double volume);

  /// 设置是否单曲循环。
  Future<void> setLoop(bool loop);

  /// 当前播放位置。
  Duration get position;

  /// 是否正在播放。
  bool get isPlaying;

  /// 播放位置流（高频，用于卡拉 OK 字幕同步）。
  Stream<Duration> get positionStream;

  /// 播放完成事件流（非循环模式下每次播完触发一次）。
  Stream<void> get completionStream;

  /// 释放资源。
  Future<void> dispose();
}

/// 播放器工厂（按平台选择实现）。
typedef AudioPlayerFactory = AudioTrackPlayer Function(String debugName);

/// 能变速不变调的播放器的可选端口。
abstract interface class AudioRateControl {
  Future<void> setRate(double rate);
}

/// 原生异步播放错误的可选事件端口。
abstract interface class AudioErrorSource {
  Stream<Object> get errors;
}

/// 后端确认可播放；文件存在或加载 Future 完成不构成此证据。
abstract interface class AudioBackendReadiness {
  bool get backendReady;
  int? get decodedBytes;
}

/// 音频就绪阶段；下载阶段仍在仓储隔离区，不能交给播放器。
enum AudioReadiness { downloaded, verified, preparing, prepared, playing, failed, retired }

/// 会话内准备资源的有界观测值，原生额外开销另行测量。
class AudioPreparationStats {
  const AudioPreparationStats({
    required this.resources,
    required this.preparedPlayers,
    required this.decodedBytes,
    required this.preparers,
    required this.retiring,
  });
  final int resources;
  final int preparedPlayers;
  final int decodedBytes;
  final int preparers;
  final int retiring;
}

/// 同一会话的预备与播放共享资源所有者。
abstract interface class AudioPreparationPort {
  AudioPreparationStats get stats;
  AudioReadiness? readiness(String key);
  void retain(Set<String> identities);
  Future<void> prepare(AudioSourceSpec source);
  Future<void> clear();
  void invalidateAsset(String digest);
}

/// 逻辑音轨保持事件流稳定，内部可原子接管预备资源。
abstract interface class AudioPreparationParticipant {
  AudioPreparationPort get preparation;
}

/// 同步撤销在途播放准入；异步 pause/stop 仍按原有顺序排空。
abstract interface class AudioPlaybackRevocation {
  void revokePlayback();
}
