// 仅镜像服务端白名单，不包含原始异常、栈、设备标识或正文。
import '../../core/json.dart';

class DiagnosticReport {
  const DiagnosticReport({
    required this.reportId,
    required this.privacyRevision,
    required this.capturedAtMs,
    required this.purposeVersion,
    required this.build,
    required this.platform,
    required this.category,
    required this.code,
    this.frames = const [],
  });
  final String reportId, purposeVersion, build, platform, category, code;
  final int privacyRevision, capturedAtMs;
  final List<String> frames;
  factory DiagnosticReport.fromJson(JsonMap j) => DiagnosticReport(
    reportId: j.reqString('report_id'),
    privacyRevision: j['privacy_revision'] as int,
    capturedAtMs: j['captured_at_ms'] as int,
    purposeVersion: j.reqString('purpose_version'),
    build: j.reqString('build'),
    platform: j.reqString('platform'),
    category: j.reqString('category'),
    code: j.reqString('code'),
    frames: (j['frames'] as List).cast<String>(),
  );
  JsonMap toJson() => {
    'report_id': reportId,
    'privacy_revision': privacyRevision,
    'captured_at_ms': capturedAtMs,
    'purpose_version': purposeVersion,
    'build': build,
    'platform': platform,
    'category': category,
    'code': code,
    'frames': frames,
  };
}

class DiagnosticReceipt {
  const DiagnosticReceipt({required this.reportId, required this.duplicate});
  final String reportId;
  final bool duplicate;
  factory DiagnosticReceipt.fromJson(JsonMap j) =>
      DiagnosticReceipt(reportId: j.reqString('report_id'), duplicate: j['duplicate'] as bool);
  JsonMap toJson() => {'report_id': reportId, 'duplicate': duplicate};
}
