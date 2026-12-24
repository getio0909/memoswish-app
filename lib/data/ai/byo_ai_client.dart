import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

enum ByoAiFailure implements Exception {
  invalidSettings,
  consentRequired,
  dailyLimit,
  unavailable,
  invalidResponse,
  storage,
  retired,
}

/// 仅接受显式配置的 HTTP 本地地址。域名不会通过 DNS 获得明文例外。
final class ByoAiEndpoint {
  const ByoAiEndpoint._(this.base);
  final Uri base;

  String get origin => base.origin;
  bool get cleartext => base.scheme == 'http';

  static ByoAiEndpoint parse(String input) {
    final uri = Uri.tryParse(input);
    if (input.length > 2048 ||
        input.contains(RegExp(r'[\x00-\x20\x7f\\]')) ||
        uri == null ||
        !uri.hasAuthority ||
        uri.authority.contains('@') ||
        uri.host.isEmpty ||
        uri.host.contains('%') ||
        uri.port < 1 ||
        uri.port > 65535 ||
        uri.hasQuery ||
        uri.hasFragment ||
        (uri.scheme != 'https' && (uri.scheme != 'http' || !_localHost(uri.host)))) {
      throw ByoAiFailure.invalidSettings;
    }
    // 根地址和带前缀的兼容端点使用同样的拼接规则。
    final prefix = uri.pathSegments.toList();
    while (prefix.lastOrNull == '') {
      prefix.removeLast();
    }
    return ByoAiEndpoint._(uri.replace(pathSegments: prefix));
  }

  Uri route(List<String> segments) => base.replace(pathSegments: [...base.pathSegments, ...segments]);

  static bool _localHost(String host) {
    if (host == 'localhost') return true;
    final address = InternetAddress.tryParse(host);
    if (address == null) return false;
    final bytes = address.rawAddress;
    if (address.type == InternetAddressType.IPv6) {
      // IPv6 回环和链路本地；不接受 IPv4 映射地址。
      return address.isLoopback || (bytes[0] == 0xfe && (bytes[1] & 0xc0) == 0x80);
    }
    if (address.address != host) return false;
    return address.isLoopback ||
        bytes[0] == 10 ||
        (bytes[0] == 172 && bytes[1] >= 16 && bytes[1] <= 31) ||
        (bytes[0] == 192 && bytes[1] == 168) ||
        (bytes[0] == 169 && bytes[1] == 254);
  }
}

typedef ByoAiTransport = Future<Object?> Function(Uri uri, String key, Map<String, Object?>? payload);

Future<HttpClientRequest> _openWithoutProfiling(HttpClient client, String method, Uri uri) {
  // Dart 在 openUrl 的同步阶段决定是否采集此请求。先恢复开关再等待连接。
  final wasEnabled = HttpClient.enableTimelineLogging;
  HttpClient.enableTimelineLogging = false;
  try {
    return client.openUrl(method, uri);
  } finally {
    HttpClient.enableTimelineLogging = wasEnabled;
  }
}

/// 独立的一次性连接。请求与响应不经过 Memoswish API、日志拦截器、代理或重试器。
Future<Object?> sendByoAiRequest(Uri uri, String key, Map<String, Object?>? payload) async {
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 8)
    ..findProxy = (_) => 'DIRECT';
  if (uri.scheme == 'http' && uri.host == 'localhost') {
    // 不读取 DNS 或 hosts 对 localhost 的重映射。
    client.connectionFactory = (url, _, _) => Socket.startConnect(InternetAddress.loopbackIPv4, url.port);
  }
  Future<Object?> exchange() async {
    final request = await _openWithoutProfiling(client, payload == null ? 'GET' : 'POST', uri);
    request
      ..followRedirects = false
      ..persistentConnection = false;
    request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $key');
    request.headers.set(HttpHeaders.acceptHeader, 'application/json');
    if (payload != null) {
      request.headers.contentType = ContentType.json;
      final body = utf8.encode(jsonEncode(payload));
      request.contentLength = body.length;
      request.add(body);
    }
    final response = await request.close();
    if (response.statusCode < 200 || response.statusCode >= 300) throw ByoAiFailure.unavailable;
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response) {
      if (bytes.length + chunk.length > 256 * 1024) throw ByoAiFailure.invalidResponse;
      bytes.add(chunk);
    }
    return jsonDecode(utf8.decode(bytes.takeBytes()));
  }

  try {
    return await exchange().timeout(const Duration(seconds: 25));
  } finally {
    client.close(force: true);
  }
}

final class ByoAiClient {
  const ByoAiClient(this._transport);
  final ByoAiTransport _transport;

  Future<Object?> _request(
    ByoAiEndpoint endpoint,
    String key,
    List<String> route, [
    Map<String, Object?>? payload,
  ]) async {
    try {
      return await _transport(endpoint.route(route), key, payload);
    } on ByoAiFailure {
      rethrow;
    } on Object {
      // 不向调用方交出 URL、响应正文、凭据或底层异常链。
      throw ByoAiFailure.unavailable;
    }
  }

  Future<List<String>> models(ByoAiEndpoint endpoint, String key) async {
    final result = await _request(endpoint, key, ['models']);
    if (result is! Map || result['data'] is! List) throw ByoAiFailure.invalidResponse;
    final ids = <String>{
      for (final row in result['data'] as List)
        if (row case {'id': final String id} when validByoModel(id) && !id.contains(key)) id,
    }.toList()..sort();
    if (ids.isEmpty) throw ByoAiFailure.invalidResponse;
    return ids.take(200).toList(growable: false);
  }

  Future<String> complete(
    ByoAiEndpoint endpoint,
    String key,
    String model,
    List<Map<String, String>> messages, {
    required int maxTokens,
  }) async {
    final result = await _request(
      endpoint,
      key,
      ['chat', 'completions'],
      {'model': model, 'messages': messages, 'max_tokens': maxTokens, 'stream': false},
    );
    if (result is! Map || result['choices'] is! List) throw ByoAiFailure.invalidResponse;
    final choice = (result['choices'] as List).firstOrNull;
    final message = choice is Map ? choice['message'] : null;
    final content = message is Map ? message['content'] : null;
    if (content is! String || content.trim().isEmpty) throw ByoAiFailure.invalidResponse;
    // 提供者回显配置时，文本也不能把凭据带入复制的卡片。
    final text = content.replaceAll(key, '[redacted]').trim();
    return String.fromCharCodes(text.runes.take(4000));
  }
}

bool validByoModel(String model) =>
    model.isNotEmpty && model.length <= 256 && !model.contains(RegExp(r'[\x00-\x1f\x7f]'));
