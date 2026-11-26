import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/domain/ports/social_login.dart';
import 'package:memoswish/engine/auth/social_login.dart';

import '../support/fakes.dart';
import '../support/session_fakes.dart';
import 'social_login_test.dart' show TestBrowser, TestGateway, TestSecrets;

class OpaqueGateway extends TestGateway implements OpaqueOidcGateway {
  int acknowledgements = 0;
  Completer<void>? ack;
  @override
  Future<SessionResponse> completeSession(String provider, OidcCompleteRequest request) async => credential('oidc');
  @override
  Future<void> completeLink(String provider, OidcCompleteRequest request) async {
    acknowledgements++;
    if (ack != null) await ack!.future;
  }
}

void main() {
  test('OIDC opaque login yields account root, link ACK never creates replacement credentials', () async {
    final gateway = OpaqueGateway();
    final flow = SocialLogin(browser: TestBrowser(), secrets: TestSecrets(), clock: FakeClock());
    final root = await flow.runSession(gateway, 'google');
    expect(root.workspace, isNull);
    expect(root.refreshToken, 'refresh-oidc');
    await flow.linkSession(gateway, 'google');
    expect(gateway.acknowledgements, 1);
    expect(gateway.linking, true);
  });
  test('cancellation while awaiting ACK preserves original-session completion fence', () async {
    final gateway = OpaqueGateway()..ack = Completer<void>();
    final flow = SocialLogin(browser: TestBrowser(), secrets: TestSecrets(), clock: FakeClock());
    final linking = flow.linkSession(gateway, 'google');
    final error = expectLater(linking, throwsA(isA<SocialLoginException>()));
    while (gateway.acknowledgements == 0) {
      await Future<void>.value();
    }
    flow.cancel();
    gateway.ack!.complete();
    await error;
  });
}
