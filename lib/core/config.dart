/// 全局配置常量与编译期环境变量。
///
/// 可通过 `--dart-define` 覆盖：
/// - `MEMOSWISH_SERVER_URL`：自托管模式默认服务器地址。
/// - `MEMOSWISH_CLOUD_URL`：官方云端 SaaS 地址（v0.1 尚未上线，默认为空）。
library;

import 'logging.dart';

/// 应用级配置。
abstract final class AppConfig {
  /// 在凭据恢复和网络访问前拒绝旧编译参数，包含空值与新旧共存。
  static void validateEnvironment() {
    const legacy = <String, String>{
      if (bool.hasEnvironment('LEARNTOK_SERVER_URL')) 'LEARNTOK_SERVER_URL': 'MEMOSWISH_SERVER_URL',
      if (bool.hasEnvironment('LEARNTOK_CLOUD_URL')) 'LEARNTOK_CLOUD_URL': 'MEMOSWISH_CLOUD_URL',
      if (bool.hasEnvironment('LEARNTOK_LEGACY_VERIFY_UNTIL'))
        'LEARNTOK_LEGACY_VERIFY_UNTIL': 'MEMOSWISH_LEGACY_VERIFY_UNTIL',
      if (bool.hasEnvironment('LEARNTOK_HISTORY_ITEMS')) 'LEARNTOK_HISTORY_ITEMS': 'MEMOSWISH_HISTORY_ITEMS',
      if (bool.hasEnvironment('LEARNTOK_EDITION')) 'LEARNTOK_EDITION': 'MEMOSWISH_EDITION',
    };
    if (legacy.isNotEmpty) {
      final entry = legacy.entries.first;
      final message = 'Legacy compile-time define ${entry.key} is unsupported. Use ${entry.value}.';
      const Logger('startup').error(message);
      throw StateError(message);
    }
  }

  /// 客户端支持的协议主版本。
  static const int supportedProtocolMajor = 2;

  /// S22 验收后由部署统一写入固定截止；0 表示尚未启用兼容截止。
  static const int legacyVerifyUntil = int.fromEnvironment('MEMOSWISH_LEGACY_VERIFY_UNTIL');

  /// 服务端默认端口（`memoswishd`）。
  static const int defaultServerPort = 8787;

  /// 桌面 / iOS 模拟器默认开发地址。
  static const String defaultDevServerUrl = 'http://127.0.0.1:$defaultServerPort';

  /// Android 模拟器访问宿主机的默认地址。
  static const String androidEmulatorServerUrl = 'http://10.0.2.2:$defaultServerPort';

  /// 编译期注入的自托管服务器地址（release 为空时须手动输入）。
  static const String serverUrlOverride = String.fromEnvironment('MEMOSWISH_SERVER_URL');

  /// 社区构建的公共服务器地址；源码构建默认为空。
  static const String defaultServerUrl = String.fromEnvironment('MEMOSWISH_DEFAULT_SERVER_URL');

  /// 编译期注入的官方云端地址（为空表示云端模式不可用）。
  static const String cloudUrl = String.fromEnvironment('MEMOSWISH_CLOUD_URL');

  /// 单页拉取卡片数（服务端上限 50）。
  static const int feedPageLimit = 10;

  /// 信息流保留上限；至少容纳两页，避免预取窗口阻塞续页。
  static const int retainedFeedItems = int.fromEnvironment('MEMOSWISH_HISTORY_ITEMS', defaultValue: 64);

  /// 预加载窗口默认值（服务端 manifest 未下发时使用）。
  static const int defaultWindowBefore = 3;

  /// 预加载窗口默认值（向后）。
  static const int defaultWindowAfter = 5;

  /// 埋点批量上报：满 N 条立即上报。
  static const int feedbackBatchSize = 20;

  /// 埋点批量上报：定时上报间隔。
  static const Duration feedbackFlushInterval = Duration(seconds: 10);

  /// 单次请求最多携带的埋点条数（服务端上限 200）。
  static const int feedbackMaxPerRequest = 200;

  /// 埋点失败重试的最小退避时间。
  static const Duration feedbackRetryBase = Duration(seconds: 1);

  /// 埋点失败重试的最大退避时间。
  static const Duration feedbackRetryMax = Duration(minutes: 5);

  /// TTS 自动循环的间隔（两次朗读之间的停顿）。
  static const Duration ttsLoopGap = Duration(milliseconds: 1500);

  /// BGM 主题切换的交叉淡入淡出时长。
  static const Duration bgmCrossfade = Duration(milliseconds: 600);

  /// 预取未命中最多等待时间，超时后播放器仍须等待校验文件。
  static const Duration prefetchMissTimeout = Duration(seconds: 3);

  /// 混音器音量刷新周期（约 60fps）。
  static const Duration mixerTick = Duration(milliseconds: 16);

  /// HTTP 连接超时。
  static const Duration httpConnectTimeout = Duration(seconds: 8);

  /// HTTP 接收超时。
  static const Duration httpReceiveTimeout = Duration(seconds: 30);
}
