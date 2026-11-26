import '../../core/json.dart';

// 本地口令协议镜像；秘密字段不进入调试输出。
class PasswordVerificationRequest {
  const PasswordVerificationRequest({required this.email, required this.password});
  factory PasswordVerificationRequest.fromJson(JsonMap json) =>
      PasswordVerificationRequest(email: json.reqString('email'), password: json.reqString('password'));
  final String email;
  final String password;
  JsonMap toJson() => {'email': email, 'password': password};
  @override
  String toString() => 'PasswordVerificationRequest { [REDACTED] }';
}

class PasswordEmailRequest {
  const PasswordEmailRequest({required this.email});
  factory PasswordEmailRequest.fromJson(JsonMap json) => PasswordEmailRequest(email: json.reqString('email'));
  final String email;
  JsonMap toJson() => {'email': email};
  @override
  String toString() => 'PasswordEmailRequest { [REDACTED] }';
}

class PasswordChallengeRequest {
  const PasswordChallengeRequest({required this.email, required this.token});
  factory PasswordChallengeRequest.fromJson(JsonMap json) =>
      PasswordChallengeRequest(email: json.reqString('email'), token: json.reqString('token'));
  final String email;
  final String token;
  JsonMap toJson() => {'email': email, 'token': token};
  @override
  String toString() => 'PasswordChallengeRequest { [REDACTED] }';
}

class PasswordResetRequest {
  const PasswordResetRequest({required this.email, required this.token, required this.newPassword});
  factory PasswordResetRequest.fromJson(JsonMap json) => PasswordResetRequest(
    email: json.reqString('email'),
    token: json.reqString('token'),
    newPassword: json.reqString('new_password'),
  );
  final String email;
  final String token;
  final String newPassword;
  JsonMap toJson() => {'email': email, 'token': token, 'new_password': newPassword};
  @override
  String toString() => 'PasswordResetRequest { [REDACTED] }';
}

class PasswordChangeRequest {
  const PasswordChangeRequest({required this.currentPassword, required this.newPassword});
  factory PasswordChangeRequest.fromJson(JsonMap json) => PasswordChangeRequest(
    currentPassword: json.reqString('current_password'),
    newPassword: json.reqString('new_password'),
  );
  final String currentPassword;
  final String newPassword;
  JsonMap toJson() => {'current_password': currentPassword, 'new_password': newPassword};
  @override
  String toString() => 'PasswordChangeRequest { [REDACTED] }';
}

class PasswordRequestAccepted {
  const PasswordRequestAccepted({required this.accepted});
  factory PasswordRequestAccepted.fromJson(JsonMap json) => PasswordRequestAccepted(accepted: _bool(json, 'accepted'));
  final bool accepted;
  JsonMap toJson() => {'accepted': accepted};
  @override
  String toString() => 'PasswordRequestAccepted { [REDACTED] }';
}

class PasswordStatus {
  const PasswordStatus({required this.passwordEnabled, required this.emailVerified, required this.mailAvailable});
  factory PasswordStatus.fromJson(JsonMap json) => PasswordStatus(
    passwordEnabled: _bool(json, 'password_enabled'),
    emailVerified: _bool(json, 'email_verified'),
    mailAvailable: _bool(json, 'mail_available'),
  );
  final bool passwordEnabled;
  final bool emailVerified;
  final bool mailAvailable;
  JsonMap toJson() => {
    'password_enabled': passwordEnabled,
    'email_verified': emailVerified,
    'mail_available': mailAvailable,
  };
  @override
  String toString() => 'PasswordStatus { [REDACTED] }';
}

bool _bool(JsonMap json, String key) {
  final value = json[key];
  if (value is bool) return value;
  throw const FormatException('Expected boolean');
}
