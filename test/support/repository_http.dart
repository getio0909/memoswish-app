/// 通过真实 Dio 适配器控制响应、HTTP 错误与传输失败。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

class RepositoryHttp implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  int status = 200;
  final responses = <String, Object?>{};
  final statuses = <String, int>{};
  void Function(RequestOptions)? onRequest;
  Object? body;
  String? rawBody;
  DioExceptionType? failure;
  Completer<void>? barrier;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    onRequest?.call(options);
    final response = ResponseBody.fromString(
      rawBody ?? jsonEncode(responses[options.uri.path] ?? body),
      statuses[options.uri.path] ?? status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
    await barrier?.future;
    final type = failure;
    if (type != null) throw DioException(requestOptions: options, type: type);
    return response;
  }

  @override
  void close({bool force = false}) {}
}
