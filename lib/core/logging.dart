/// 轻量日志工具。
///
/// 统一走 `dart:developer` 的 `log`，在 IDE / `flutter logs` 中可按
/// `memoswish.<模块>` 过滤。日志内容必须使用英文。
library;

import 'dart:developer' as developer;

/// 日志级别（数值与 `package:logging` 保持一致，便于未来迁移）。
enum LogLevel {
  /// 调试信息。
  debug(500),

  /// 常规信息。
  info(800),

  /// 警告。
  warning(900),

  /// 错误。
  error(1000);

  const LogLevel(this.value);

  /// 数值级别。
  final int value;
}

/// 按模块命名的日志器。
class Logger {
  /// 构造日志器，[name] 例如 `feed`、`audio`。
  const Logger(this.name);

  /// 模块名。
  final String name;

  /// 全局最低输出级别（测试中可调高以减少噪声）。
  static LogLevel minLevel = LogLevel.debug;

  /// 调试日志。
  void debug(String message) => _log(LogLevel.debug, message);

  /// 信息日志。
  void info(String message) => _log(LogLevel.info, message);

  /// 警告日志。
  void warning(String message, [Object? error, StackTrace? stackTrace]) =>
      _log(LogLevel.warning, message, error, stackTrace);

  /// 错误日志。
  void error(String message, [Object? error, StackTrace? stackTrace]) =>
      _log(LogLevel.error, message, error, stackTrace);

  void _log(LogLevel level, String message, [Object? error, StackTrace? stackTrace]) {
    if (level.value < minLevel.value) {
      return;
    }
    developer.log(message, name: 'memoswish.$name', level: level.value, error: error, stackTrace: stackTrace);
  }
}
