import '../../core/json.dart';

/// 访问类别只用于固定端点，未知服务端类型仍保留原始字段。
enum AccessKind {
  sessions('sessions'),
  apiTokens('api-tokens'),
  grants('grants');

  const AccessKind(this.wire);
  final String wire;
}

class AccessSummary {
  const AccessSummary({
    required this.id,
    required this.kind,
    required this.status,
    this.tenantId,
    this.label,
    this.scopes,
    this.scopesLimited,
    this.expiresAt,
    this.authTime,
    this.current,
  });
  factory AccessSummary.fromJson(JsonMap json) => AccessSummary(
    id: json.reqString('id'),
    kind: json.reqString('kind'),
    status: json.reqString('status'),
    tenantId: json.optString('tenant_id'),
    label: json.optString('label'),
    scopes: json['scopes'] == null ? null : json.stringList('scopes'),
    scopesLimited: json['scopes_limited'] as bool?,
    expiresAt: json['expires_at'] as int?,
    authTime: json['auth_time'] as int?,
    current: json['current'] as bool?,
  );
  final String id;
  final String kind;
  final String status;
  final String? tenantId;
  final String? label;
  final List<String>? scopes;
  final bool? scopesLimited;
  final int? expiresAt;
  final int? authTime;
  final bool? current;
  JsonMap toJson() => {
    'id': id,
    'kind': kind,
    'status': status,
    if (tenantId != null) 'tenant_id': tenantId,
    if (label != null) 'label': label,
    if (scopes != null) 'scopes': scopes,
    if (scopesLimited != null) 'scopes_limited': scopesLimited,
    if (expiresAt != null) 'expires_at': expiresAt,
    if (authTime != null) 'auth_time': authTime,
    if (current != null) 'current': current,
  };
}

class AccessPage {
  const AccessPage({required this.items, this.nextCursor});
  factory AccessPage.fromJson(JsonMap json) => AccessPage(
    items: asJsonList(json['items']).map((v) => AccessSummary.fromJson(asJsonMap(v))).toList(),
    nextCursor: json.optString('next_cursor'),
  );
  final List<AccessSummary> items;
  final String? nextCursor;
  JsonMap toJson() => {
    'items': items.map((v) => v.toJson()).toList(),
    if (nextCursor != null) 'next_cursor': nextCursor,
  };
}
