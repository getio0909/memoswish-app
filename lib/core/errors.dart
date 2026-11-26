/// 统一异常体系。
///
/// 约定：异常消息一律使用英文，便于日志检索；面向用户的中文文案在
/// `core/strings.dart` 中根据异常类型映射。
library;

/// 所有 Memoswish 客户端异常的基类。
sealed class MemoswishException implements Exception {
  /// 构造异常。
  const MemoswishException(this.message);

  /// 英文错误描述。
  final String message;

  @override
  String toString() => '$runtimeType: $message';
}

/// 协议解析失败（服务端返回的数据不符合契约）。
final class ProtocolException extends MemoswishException {
  /// 构造协议异常。
  const ProtocolException(super.message);
}

/// 网络层失败（连接超时、DNS、断网等，未拿到 HTTP 响应）。
final class NetworkException extends MemoswishException {
  /// 构造网络异常。
  const NetworkException(super.message);
}

/// 服务端返回非 2xx，并带有标准 `ApiError` 载荷。
final class ApiException extends MemoswishException {
  /// 构造 API 异常。
  const ApiException({required this.statusCode, required this.code, required String message}) : super(message);

  /// HTTP 状态码。
  final int statusCode;

  /// 协议错误码，例如 `unauthorized`、`quota_exceeded`。
  final String code;

  /// 是否为认证失效（需要重新登录）。
  bool get isUnauthorized => statusCode == 401 || code == 'unauthorized';

  /// 是否为配额耗尽或触发 429 限流。
  bool get isQuotaExceeded => statusCode == 429 || code == 'quota_exceeded';

  /// 是否可以稍后重试（限流或服务端内部错误）。
  bool get isRetryable => statusCode == 429 || statusCode >= 500;

  @override
  String toString() => 'ApiException($statusCode, $code): $message';
}

/// 服务端协议主版本与客户端不兼容。
final class IncompatibleServerException extends MemoswishException {
  /// 构造版本不兼容异常。
  const IncompatibleServerException(super.message);
}

/// 取消、证书或未知请求错误，不允许以快照替代。
final class RequestException extends MemoswishException {
  const RequestException(super.message);
}

/// 旧凭据、未决旋转或无法恢复的会话需要重新交互登录。
final class ReauthenticationException extends MemoswishException {
  const ReauthenticationException(super.message);
}

/// 本机已退出，但服务端撤销尚未得到成功确认。
final class SessionRevocationException extends MemoswishException {
  const SessionRevocationException(super.message);
}

/// 安全存储写入或清除失败时不安装会话，并保留可见故障。
final class SessionStorageException extends MemoswishException {
  const SessionStorageException(super.message);
}

/// 兼容截止后，旧服务端须升级才能继续认证。
final class LegacyServerException extends MemoswishException {
  const LegacyServerException(super.message);
}

/// 远程明文请求在发送凭据前被拒绝。
final class CredentialTransportException extends MemoswishException {
  const CredentialTransportException() : super('Remote servers require HTTPS for credentials');
}
