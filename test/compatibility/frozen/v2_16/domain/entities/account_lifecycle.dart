/// 生命周期确认和按归属分离的导出契约。
library;

import '../../core/json.dart';
import 'server.dart';

class WorkspaceConfirmation {
  const WorkspaceConfirmation({required this.confirmedTenantId});
  final String confirmedTenantId;
  factory WorkspaceConfirmation.fromJson(JsonMap json) =>
      WorkspaceConfirmation(confirmedTenantId: json.reqString('confirmed_tenant_id'));
  JsonMap toJson() => {'confirmed_tenant_id': confirmedTenantId};
}

class CloseAccountRequest {
  const CloseAccountRequest({required this.confirmedUserId, required this.confirmedExclusiveWorkspaces});
  final String confirmedUserId;
  final List<String> confirmedExclusiveWorkspaces;
  factory CloseAccountRequest.fromJson(JsonMap json) {
    // 确认集合为必填字段，缺失或 null 不能被字符串数组助手默认为空。
    asJsonList(json['confirmed_exclusive_workspaces'], 'confirmed_exclusive_workspaces');
    return CloseAccountRequest(
      confirmedUserId: json.reqString('confirmed_user_id'),
      confirmedExclusiveWorkspaces: json.stringList('confirmed_exclusive_workspaces'),
    );
  }
  JsonMap toJson() => {
    'confirmed_user_id': confirmedUserId,
    'confirmed_exclusive_workspaces': confirmedExclusiveWorkspaces,
  };
}

class TransferOwnershipRequest {
  const TransferOwnershipRequest({required this.successorUserId});
  final String successorUserId;
  factory TransferOwnershipRequest.fromJson(JsonMap json) =>
      TransferOwnershipRequest(successorUserId: json.reqString('successor_user_id'));
  JsonMap toJson() => {'successor_user_id': successorUserId};
}

typedef ExportRows = Map<String, List<Object?>>;
ExportRows _rows(Object? value) => asJsonMap(value).map((key, value) => MapEntry(key, asJsonList(value)));

class PersonalWorkspaceExport {
  const PersonalWorkspaceExport({
    required this.tenantId,
    required this.role,
    required this.exclusive,
    required this.data,
  });
  final String tenantId;
  final String role;
  final bool exclusive;
  final ExportRows data;
  factory PersonalWorkspaceExport.fromJson(JsonMap json) => PersonalWorkspaceExport(
    tenantId: json.reqString('tenant_id'),
    role: json.reqString('role'),
    exclusive: json.reqBool('exclusive'),
    data: _rows(json['data']),
  );
  JsonMap toJson() => {'tenant_id': tenantId, 'role': role, 'exclusive': exclusive, 'data': data};
}

class PersonalAccountExport {
  const PersonalAccountExport({
    required this.account,
    required this.identities,
    required this.workspaces,
    required this.sessionMetadata,
    this.privacyRecords = const [],
    required this.exportedAt,
  });
  final AccountProfile account;
  final List<LinkedIdentity> identities;
  final List<PersonalWorkspaceExport> workspaces;
  final List<Object?> sessionMetadata;
  final List<Object?> privacyRecords;
  final String exportedAt;
  factory PersonalAccountExport.fromJson(JsonMap json) => PersonalAccountExport(
    account: AccountProfile.fromJson(asJsonMap(json['account'])),
    identities: asJsonList(json['identities']).map((v) => LinkedIdentity.fromJson(asJsonMap(v))).toList(),
    workspaces: asJsonList(json['workspaces']).map((v) => PersonalWorkspaceExport.fromJson(asJsonMap(v))).toList(),
    sessionMetadata: asJsonList(json['session_metadata']),
    privacyRecords: asJsonList(json['privacy_records'] ?? const []),
    exportedAt: json.reqString('exported_at'),
  );
  JsonMap toJson() => {
    'account': account.toJson(),
    'identities': identities.map((v) => v.toJson()).toList(),
    'workspaces': workspaces.map((v) => v.toJson()).toList(),
    'session_metadata': sessionMetadata,
    if (privacyRecords.isNotEmpty) 'privacy_records': privacyRecords,
    'exported_at': exportedAt,
  };
}

class ExportAsset {
  const ExportAsset({required this.key, required this.mime, required this.encoding, required this.data});
  final String key;
  final String mime;
  final String encoding;
  final String data;
  factory ExportAsset.fromJson(JsonMap json) => ExportAsset(
    key: json.reqString('key'),
    mime: json.reqString('mime'),
    encoding: json.reqString('encoding'),
    data: json.reqString('data'),
  );
  JsonMap toJson() => {'key': key, 'mime': mime, 'encoding': encoding, 'data': data};
}

class WorkspaceExport {
  const WorkspaceExport({required this.tenantId, required this.data, required this.assets, required this.exportedAt});
  final String tenantId;
  final ExportRows data;
  final List<ExportAsset> assets;
  final String exportedAt;
  factory WorkspaceExport.fromJson(JsonMap json) => WorkspaceExport(
    tenantId: json.reqString('tenant_id'),
    data: _rows(json['data']),
    assets: asJsonList(json['assets']).map((v) => ExportAsset.fromJson(asJsonMap(v))).toList(),
    exportedAt: json.reqString('exported_at'),
  );
  JsonMap toJson() => {
    'tenant_id': tenantId,
    'data': data,
    'assets': assets.map((v) => v.toJson()).toList(),
    'exported_at': exportedAt,
  };
}
