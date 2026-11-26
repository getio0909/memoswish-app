import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';

import '../../domain/ports/social_login.dart';

class SystemAuthBrowser implements AuthBrowser {
  @override
  bool get supported => Platform.isAndroid || Platform.isIOS;
  @override
  Future<Uri> authenticate(Uri launch, String scheme) async =>
      Uri.parse(await FlutterWebAuth2.authenticate(url: launch.toString(), callbackUrlScheme: scheme));
}

class SecureLoginSecrets implements LoginSecretSource {
  final Random _random = Random.secure();
  String _secret() => base64UrlEncode(List<int>.generate(32, (_) => _random.nextInt(256))).replaceAll('=', '');
  @override
  LoginSecrets create() {
    final verifier = _secret();
    final challenge = base64UrlEncode(sha256.convert(ascii.encode(verifier)).bytes).replaceAll('=', '');
    return LoginSecrets(_secret(), verifier, challenge);
  }
}
