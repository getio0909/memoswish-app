// 隐私线模型只保存服务器证据，未知响应值原样保留，不能转换为授权。
import '../../core/json.dart';

class PrivacyPolicy {
  const PrivacyPolicy({
    this.hosted = false,
    this.noticeVersion = '',
    this.termsVersion = '',
    this.privacyUrl = '',
    this.termsUrl = '',
    this.allowedRegions = const [],
    this.purposeVersions = const {},
  });
  final bool hosted;
  final String noticeVersion, termsVersion, privacyUrl, termsUrl;
  final List<String> allowedRegions;
  final Map<String, String> purposeVersions;
  factory PrivacyPolicy.fromJson(JsonMap json) => PrivacyPolicy(
    hosted: json['hosted'] as bool? ?? false,
    noticeVersion: json['notice_version'] as String? ?? '',
    termsVersion: json['terms_version'] as String? ?? '',
    privacyUrl: json['privacy_url'] as String? ?? '',
    termsUrl: json['terms_url'] as String? ?? '',
    allowedRegions: (json['allowed_regions'] as List? ?? []).cast<String>(),
    purposeVersions: Map<String, String>.from(json['purpose_versions'] as Map? ?? {}),
  );
  JsonMap toJson() => {
    'hosted': hosted,
    'notice_version': noticeVersion,
    'terms_version': termsVersion,
    'privacy_url': privacyUrl,
    'terms_url': termsUrl,
    'allowed_regions': allowedRegions,
    'purpose_versions': purposeVersions,
  };
}

class PrivacyRecord {
  const PrivacyRecord({
    required this.kind,
    required this.version,
    required this.decision,
    required this.value,
    required this.recordedAt,
    required this.evidence,
  });
  final String kind, version, value, evidence;
  final bool decision;
  final int recordedAt;
  factory PrivacyRecord.fromJson(JsonMap json) => PrivacyRecord(
    kind: json.reqString('kind'),
    version: json.reqString('version'),
    decision: json['decision'] as bool,
    value: json.reqString('value'),
    recordedAt: json['recorded_at'] as int,
    evidence: json.reqString('evidence'),
  );
  JsonMap toJson() => {
    'kind': kind,
    'version': version,
    'decision': decision,
    'value': value,
    'recorded_at': recordedAt,
    'evidence': evidence,
  };
}

class PrivacyState {
  const PrivacyState({this.revision = 0, this.accountRecords = const [], this.purposeRecords = const []});
  final int revision;
  final List<PrivacyRecord> accountRecords, purposeRecords;
  factory PrivacyState.fromJson(JsonMap json) => PrivacyState(
    revision: json['revision'] as int? ?? 0,
    accountRecords: (json['account_records'] as List? ?? []).map((v) => PrivacyRecord.fromJson(asJsonMap(v))).toList(),
    purposeRecords: (json['purpose_records'] as List? ?? []).map((v) => PrivacyRecord.fromJson(asJsonMap(v))).toList(),
  );
  JsonMap toJson() => {
    'revision': revision,
    'account_records': accountRecords.map((v) => v.toJson()).toList(),
    'purpose_records': purposeRecords.map((v) => v.toJson()).toList(),
  };
}

class PrivacyUpdate {
  const PrivacyUpdate({
    required this.expectedRevision,
    required this.kind,
    required this.version,
    required this.decision,
    this.value = '',
  });
  final int expectedRevision;
  final String kind, version, value;
  final bool decision;
  factory PrivacyUpdate.fromJson(JsonMap json) => PrivacyUpdate(
    expectedRevision: json['expected_revision'] as int,
    kind: json.reqString('kind'),
    version: json.reqString('version'),
    decision: json['decision'] as bool,
    value: json['value'] as String? ?? '',
  );
  JsonMap toJson() => {
    'expected_revision': expectedRevision,
    'kind': kind,
    'version': version,
    'decision': decision,
    'value': value,
  };
}
