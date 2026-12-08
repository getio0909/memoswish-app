/// 本机私有数据的不可变归属；认证令牌及会话世代不参与身份。
library;

import 'dart:convert';

import 'server.dart';
import 'session.dart';

class AccountScope {
  AccountScope({required String server, required String tenantId, required String userId})
    : this._(canonicalServer(server), 'account', _identity(tenantId), _identity(userId));

  const AccountScope._(this.server, this.kind, this.tenantId, this.userId);

  factory AccountScope.fromSession(Session session) {
    if (session.mode == ConnectionMode.demo) {
      return const AccountScope.demo();
    }
    final server = canonicalServer(session.baseUrl);
    if (session.serverInfo.mode == DeploymentMode.singleUser) {
      return AccountScope._(server, 'single-user', '', '');
    }
    final user = session.user;
    if (user == null || session.accessToken == null || session.accessToken!.trim().isEmpty) {
      throw const FormatException('Authenticated account identity required');
    }
    return AccountScope(server: server, tenantId: user.tenantId, userId: user.userId);
  }

  const AccountScope.demo() : this._('', 'demo', '', '');

  factory AccountScope.fromEncoding(String encoding) {
    final parts = jsonDecode(encoding);
    if (parts is! List || parts.length != 5 || parts[0] != 2 || parts.skip(1).any((v) => v is! String)) {
      throw const FormatException('Invalid scope ownership');
    }
    final AccountScope scope;
    if (parts[1] == 'account') {
      scope = AccountScope(server: parts[2] as String, tenantId: parts[3] as String, userId: parts[4] as String);
    } else if (parts[1] == 'single-user' && parts[3] == '' && parts[4] == '') {
      scope = AccountScope._(canonicalServer(parts[2] as String), 'single-user', '', '');
    } else {
      throw const FormatException('Unknown private scope');
    }
    if (scope.encoding != encoding) throw const FormatException('Noncanonical scope ownership');
    return scope;
  }
  bool sameAccount(AccountScope other) =>
      kind != 'demo' && kind == other.kind && server == other.server && userId == other.userId;

  final String server;
  final String kind;
  final String tenantId;
  final String userId;

  /// 版本化结构编码避免分隔符与路径注入歧义。
  String get encoding => jsonEncode([2, kind, server, tenantId, userId]);

  /// 账户级政策与工作区无关，仍按服务端隔离。
  String get accountEncoding => jsonEncode([1, kind, server, userId]);

  static String _identity(String value) {
    if (value.trim().isEmpty) throw const FormatException('Nonempty account identity required');
    return value;
  }

  static String canonicalServer(String input) {
    var value = input.trim();
    if (!value.contains('://')) {
      final authority = value.split(RegExp(r'[/#?]')).first;
      // 裸 IPv6 的所有段均属于地址，指定端口时必须用方括号。
      if (!authority.startsWith('[') && !authority.contains('@') && ':'.allMatches(authority).length >= 2) {
        Uri.parseIPv6Address(authority.split('%').first);
        value = '[$authority]${value.substring(authority.length)}';
      }
      final host = Uri.parse('//$value').host;
      value = '${_isLocalHost(host) ? 'http' : 'https'}://$value';
    }
    if (RegExp(r'/(?:\.|%2e){1,2}(?:/|$)', caseSensitive: false).hasMatch(value)) {
      throw const FormatException('Ambiguous API base path');
    }
    final uri = Uri.parse(value);
    if (!['http', 'https'].contains(uri.scheme) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        value.contains(String.fromCharCode(92)) ||
        uri.pathSegments.any((s) => s == '.' || s == '..' || s.contains('/'))) {
      throw const FormatException('Invalid API base URL');
    }
    final path = uri.path.replaceFirst(RegExp(r'/+$'), '');
    return uri.replace(host: uri.host.toLowerCase(), path: path).toString();
  }

  static bool allowsCredentialTransport(Uri uri) =>
      uri.scheme == 'https' || (uri.scheme == 'http' && _isLocalHost(uri.host));

  static bool _isLocalHost(String host) {
    if (host.contains(':')) {
      final bytes = Uri.parseIPv6Address(host.split('%').first);
      final loopback = bytes.last == 1 && bytes.take(15).every((byte) => byte == 0);
      return loopback || (bytes[0] & 0xfe) == 0xfc || (bytes[0] == 0xfe && (bytes[1] & 0xc0) == 0x80);
    }
    final name = host.toLowerCase().replaceFirst(RegExp(r'\.$'), '');
    if (name == 'localhost' || (name.length > 6 && name.endsWith('.local'))) return true;
    try {
      final ip = Uri.parseIPv4Address(host);
      return ip[0] == 127 ||
          ip[0] == 10 ||
          (ip[0] == 172 && ip[1] >= 16 && ip[1] <= 31) ||
          (ip[0] == 192 && ip[1] == 168) ||
          (ip[0] == 169 && ip[1] == 254) ||
          (ip[0] == 100 && ip[1] >= 64 && ip[1] <= 127);
    } on FormatException {
      return false;
    }
  }

  @override
  bool operator ==(Object other) => other is AccountScope && encoding == other.encoding;

  @override
  int get hashCode => encoding.hashCode;
}
