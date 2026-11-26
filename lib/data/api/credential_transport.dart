import 'package:dio/dio.dart';

import '../../core/errors.dart';
import '../../domain/entities/account_scope.dart';

/// 两条 Dio 通道在发送前检查合并后的请求头、线协议字段和最终目标。
class CredentialTransport extends Interceptor {
  const CredentialTransport();

  static const _headers = {'authorization', 'proxy-authorization', 'cookie'};
  static const _fields = {
    'password',
    'current_password',
    'new_password',
    'token',
    'access_token',
    'refresh_token',
    'code_verifier',
    'id_token',
    'authorization_code',
  };

  // OIDC 的 code 是授权码，诊断报告中的同名字段是公开错误分类。
  static final _oidcCompletion = RegExp(r'/oidc/[^/]+/(?:link/)?complete$');

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final body = options.data;
    final carriesCredentials =
        options.headers.entries.any((entry) => entry.value != null && _headers.contains(entry.key.toLowerCase())) ||
        (body is Map &&
            (body.keys.any(_fields.contains) ||
                (body.containsKey('code') && _oidcCompletion.hasMatch(options.uri.path)))) ||
        options.uri.queryParameters.keys.any(
          (key) => _fields.contains(key) || key == 'X-Amz-Signature' || key == 'code',
        );
    if (carriesCredentials) {
      if (!AccountScope.allowsCredentialTransport(options.uri)) {
        handler.reject(DioException(requestOptions: options, error: const CredentialTransportException()));
        return;
      }
      // 自动重定向会绕过逐跳检查，资产通道自行处理下一跳。
      options.followRedirects = false;
    }
    handler.next(options);
  }
}
