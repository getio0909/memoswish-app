// 钩子只新增尽力采集，原处理器及 root-isolate 的 handled 返回值保持不变。
import 'dart:ui';

import 'package:flutter/foundation.dart';

typedef DiagnosticCapture = void Function(String category, Object error, StackTrace? stack);

class DiagnosticHooks {
  DiagnosticHooks(this.capture);
  final DiagnosticCapture capture;
  FlutterExceptionHandler? _previousFlutter;
  ErrorCallback? _previousRoot;
  late final FlutterExceptionHandler _flutter;
  late final ErrorCallback _root;
  bool _active = false, _handling = false;
  void install() {
    if (_active) return;
    _active = true;
    _previousFlutter = FlutterError.onError;
    _previousRoot = PlatformDispatcher.instance.onError;
    _flutter = (details) {
      _record('flutter', details.exception, details.stack);
      _previousFlutter?.call(details);
    };
    _root = (error, stack) {
      _record('dart', error, stack);
      return _previousRoot?.call(error, stack) ?? false;
    };
    FlutterError.onError = _flutter;
    PlatformDispatcher.instance.onError = _root;
  }

  void _record(String category, Object error, StackTrace? stack) {
    if (!_active || _handling) return;
    _handling = true;
    try {
      capture(category, error, stack);
    } catch (_) {
      // 报告失败不得递归报告或吞掉应用原错误。
    } finally {
      _handling = false;
    }
  }

  void dispose() {
    if (!_active) return;
    _active = false;
    if (identical(FlutterError.onError, _flutter)) FlutterError.onError = _previousFlutter;
    if (identical(PlatformDispatcher.instance.onError, _root)) PlatformDispatcher.instance.onError = _previousRoot;
  }
}
