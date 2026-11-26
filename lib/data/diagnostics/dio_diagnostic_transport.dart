import 'dart:convert';

import 'package:dio/dio.dart';

import '../../core/errors.dart';
import '../../domain/diagnostics/diagnostic_report.dart';
import '../../domain/diagnostics/diagnostic_transport.dart';
import '../api/memoswish_api.dart';

class DioDiagnosticTransport implements DiagnosticTransport {
  DioDiagnosticTransport(this.api);
  final MemoswishApi api;
  final Set<CancelToken> _inFlight = {};
  bool _cancelled = false;
  @override
  Future<void> send(DiagnosticReport report) async {
    if (_cancelled) throw const RequestException('Diagnostic scope retired');
    if (utf8.encode(jsonEncode(report.toJson())).length > 16 * 1024) {
      throw StateError('Diagnostic report exceeds limit');
    }
    final cancel = CancelToken();
    _inFlight.add(cancel);
    try {
      await api.sendDiagnostic(report, cancel);
    } finally {
      // 每次请求独占令牌，完成清理不会阻止当前作用域的下一份报告。
      cancel.cancel('Diagnostic request completed');
      _inFlight.remove(cancel);
    }
  }

  @override
  void cancel() {
    _cancelled = true;
    for (final cancel in _inFlight) {
      cancel.cancel('Diagnostic scope retired');
    }
  }
}
