/// 全局配置常量与编译期环境变量。
library;

import 'logging.dart';

/// 应用级配置。
abstract final class AppConfig {
  /// 在凭据恢复和网络访问前拒绝旧编译参数，包含空值与新旧共存。
  static void validateEnvironment() {
    const legacy = <String, String?>{
      if (bool.hasEnvironment('LEARNTOK_SERVER_URL')) 'LEARNTOK_SERVER_URL': 'MEMOSWISH_DEFAULT_SERVER_URL',
      if (bool.hasEnvironment('LEARNTOK_CLOUD_URL')) 'LEARNTOK_CLOUD_URL': null,
      if (bool.hasEnvironment('LEARNTOK_EDITION')) 'LEARNTOK_EDITION': null,
      if (bool.hasEnvironment('LEARNTOK_LEGACY_VERIFY_UNTIL'))
        'LEARNTOK_LEGACY_VERIFY_UNTIL': 'MEMOSWISH_LEGACY_VERIFY_UNTIL',
      if (bool.hasEnvironment('LEARNTOK_HISTORY_ITEMS')) 'LEARNTOK_HISTORY_ITEMS': 'MEMOSWISH_HISTORY_ITEMS',
    };
    if (legacy.isNotEmpty) {
      final entry = legacy.entries.first;
      final replacement = entry.value;
      final guidance = replacement == null ? 'This setting has been removed.' : 'Use $replacement.';
      final message = 'Legacy compile-time define ${entry.key} is unsupported. $guidance';
      const Logger('startup').error(message);
      throw StateError(message);
    }
  }

  /// 客户端支持的协议主版本。
  static const int supportedProtocolMajor = 2;

  /// 网站上的 App 下载页。
  static const String downloadPage = 'https://getio0909.github.io/memoswish-website/download/';

  /// S22 验收后由部署统一写入固定截止；0 表示尚未启用兼容截止。
  static const int legacyVerifyUntil = int.fromEnvironment('MEMOSWISH_LEGACY_VERIFY_UNTIL');

  /// 构建时指定的公共服务器地址，未指定时由用户手填。
  static const String defaultServerUrl = String.fromEnvironment('MEMOSWISH_DEFAULT_SERVER_URL');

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
