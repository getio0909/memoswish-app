import '../entities/server.dart';

/// 系统认证会话；桌面端不提供嵌入式浏览器回退。
abstract interface class AuthBrowser {
  bool get supported;
  Future<Uri> authenticate(Uri launch, String scheme);
}

/// 一次性 handoff 的随机材料。
class LoginSecrets {
  const LoginSecrets(this.state, this.verifier, this.challenge);
  final String state;
  final String verifier;
  final String challenge;
}

abstract interface class LoginSecretSource {
  LoginSecrets create();
}

/// 每次操作固定服务器和原 App JWT，防止切服或刷新后改变关联主体。
abstract interface class OidcGateway {
  String get baseUrl;
  Future<OidcStartResponse> start(String provider, OidcStartRequest request, {required bool link});
  Future<AuthResponse> complete(String provider, OidcCompleteRequest request);
}

/// 新服务端登录与关联 ACK 各自保持原协议形状。
abstract interface class OpaqueOidcGateway implements OidcGateway {
  Future<SessionResponse> completeSession(String provider, OidcCompleteRequest request);
  Future<void> completeLink(String provider, OidcCompleteRequest request);
}
