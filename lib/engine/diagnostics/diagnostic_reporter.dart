// 报告仅驻留内存；退役同步关闭准入，迟到完成不能重开队列。
import 'dart:async';

import '../../core/clock.dart';
import '../../domain/diagnostics/diagnostic_report.dart';
import '../../domain/diagnostics/diagnostic_transport.dart';
import '../../domain/entities/privacy.dart';

bool diagnosticCollectionAllowed(PrivacyPolicy p, PrivacyState s) {
  bool accepted(String kind, String version) =>
      version.isNotEmpty && s.accountRecords.any((r) => r.kind == kind && r.version == version && r.decision);
  return accepted('notice', p.noticeVersion) &&
      accepted('terms', p.termsVersion) &&
      s.accountRecords.any(
        (r) => r.kind == 'age' && r.version == p.noticeVersion && r.decision && p.allowedRegions.contains(r.value),
      );
}

bool diagnosticGranted(PrivacyPolicy p, PrivacyState s) =>
    diagnosticCollectionAllowed(p, s) &&
    (p.purposeVersions['diagnostics']?.isNotEmpty ?? false) &&
    s.purposeRecords.any((r) => r.kind == 'diagnostics' && r.version == p.purposeVersions['diagnostics'] && r.decision);

class DiagnosticReporter {
  DiagnosticReporter({
    required this.transport,
    required this.clock,
    required this.newId,
    required this.platform,
    // Flutter 从 pubspec 或 --build-name 注入；缺失时用数字 0 表示未知，兼容服务端白名单。
    this.build = const String.fromEnvironment('FLUTTER_BUILD_NAME', defaultValue: '0'),
  });
  final DiagnosticTransport transport;
  final Clock clock;
  final String Function() newId;
  final String platform, build;
  final List<DiagnosticReport> _pending = [];
  PrivacyPolicy? _policy;
  PrivacyState? _authority;
  bool _retired = false, _sending = false, _capturing = false;
  int _generation = 0;
  bool get enabled => !_retired && _authority != null;
  int get pendingCount => _pending.length;
  void authorize(PrivacyPolicy policy, PrivacyState authority) {
    if (_retired) return;
    _generation++;
    _pending.clear();
    _policy = policy;
    _authority = diagnosticGranted(policy, authority) ? authority : null;
    if (_authority == null) transport.cancel();
  }

  // 不调用 error/stack 的 toString，不让恶意格式化或秘密进入任何报告 sink。
  void capture(String category, Object error, StackTrace? stack) {
    if (!enabled || _capturing || _pending.length >= 10 || !['flutter', 'dart', 'operation'].contains(category)) return;
    _capturing = true;
    try {
      final report = DiagnosticReport(
        reportId: newId().replaceAll('-', ''),
        privacyRevision: _authority!.revision,
        capturedAtMs: (clock.nowUtc().millisecondsSinceEpoch ~/ 1000) * 1000,
        purposeVersion: _policy!.purposeVersions['diagnostics']!,
        build: build,
        platform: platform,
        category: category,
        code: switch (category) {
          'flutter' => 'framework_error',
          'dart' => 'unhandled_error',
          _ => 'operation_failed',
        },
      );
      _pending.add(report);
      unawaited(_drain());
    } catch (_) {
      // 报告器错误不进入错误钩子，也不改变原应用错误行为。
    } finally {
      _capturing = false;
    }
  }

  Future<void> _drain() async {
    if (_sending || !enabled) return;
    _sending = true;
    try {
      while (enabled && _pending.isNotEmpty) {
        final report = _pending.first;
        final generation = _generation;
        try {
          await transport.send(report);
        } catch (_) {
          // 最佳努力发送，不建立重试时钟；失败关闭本代采集，防止错误风暴。
          if (generation == _generation) {
            _authority = null;
            _pending.clear();
            transport.cancel();
          }
          break;
        }
        if (generation != _generation || !enabled) break;
        _pending.removeAt(0);
      }
    } finally {
      _sending = false;
      if (enabled && _pending.isNotEmpty) unawaited(_drain());
    }
  }

  Future<void> retire() async {
    _retired = true;
    _generation++;
    _authority = null;
    _pending.clear();
    transport.cancel();
  }
}
