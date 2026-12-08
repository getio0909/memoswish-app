import 'dart:convert';
import 'dart:developer';
import 'dart:io';
import 'dart:isolate';

import 'package:memoswish/data/ai/byo_ai_client.dart';

Future<void> main() async {
  const key = 'byo-profile-key-sentinel';
  const prompt = 'byo-profile-prompt-sentinel';
  const controlBody = 'profile-control-body';
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final origin = Uri(scheme: 'http', host: 'localhost', port: server.port);
  final received = <String, (String?, String)>{};
  server.listen((request) async {
    received[request.uri.path] = (
      request.headers.value(HttpHeaders.authorizationHeader),
      await utf8.decoder.bind(request).join(),
    );
    request.response.write('{}');
    await request.response.close();
  });
  final client = HttpClient()..findProxy = (_) => 'DIRECT';
  final wasEnabled = HttpClient.enableTimelineLogging;
  try {
    HttpClient.enableTimelineLogging = true;
    final models = sendByoAiRequest(origin.resolve('/models'), key, null);
    final completion = sendByoAiRequest(origin.resolve('/chat/completions'), key, {'prompt': prompt});
    if (!HttpClient.enableTimelineLogging) {
      throw StateError('BYO requests changed profiling for unrelated traffic');
    }

    // 对照请求与 BYO 请求同时进行，验证采集仍开启并确实包含请求正文。
    final control = await client.postUrl(origin.replace(host: server.address.address, path: '/control'));
    control.write(controlBody);
    await (await control.close()).drain<void>();
    await Future.wait([models, completion]);
    if (received['/models'] != ('Bearer $key', '') ||
        received['/chat/completions'] != ('Bearer $key', jsonEncode({'prompt': prompt}))) {
      throw StateError('The provider fixture did not receive both BYO requests');
    }

    HttpClient.enableTimelineLogging = false;
    final service = (await Service.getInfo()).serverUri!;
    final isolateId = Service.getIsolateId(Isolate.current)!;
    Future<Map<String, dynamic>> rpc(String method, [Map<String, String> params = const {}]) async {
      final uri = service.resolve('ext.dart.io.$method').replace(queryParameters: {'isolateId': isolateId, ...params});
      final response = await (await client.getUrl(uri)).close();
      final envelope = jsonDecode(await utf8.decoder.bind(response).join()) as Map<String, dynamic>;
      return envelope['result'] as Map<String, dynamic>;
    }

    final profile = await rpc('getHttpProfile');
    final requests = (profile['requests'] as List).cast<Map<String, dynamic>>();
    for (final request in requests) {
      final detail = await rpc('getHttpProfileRequest', {'id': request['id'] as String});
      final body = utf8.decode((detail['requestBody'] as List).cast<int>());
      if (jsonEncode(detail).contains(key) || body.contains(prompt)) {
        throw StateError('BYO request data appeared in the HTTP profiler');
      }
      if (Uri.parse(request['uri'] as String).path != '/control' || body != controlBody) {
        throw StateError('Unexpected request in the HTTP profiler');
      }
    }
    if (requests.length != 1) {
      throw StateError('The HTTP profiler did not capture the control request');
    }
  } finally {
    HttpClient.enableTimelineLogging = wasEnabled;
    client.close(force: true);
    await server.close(force: true);
  }
}
