import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/domain/domain.dart';

import 'fakes.dart';

SessionResponse credential(String label, {String account = 'a', String? tenant}) => SessionResponse(
  accessToken: 'access-$label',
  refreshToken: 'refresh-$label',
  tokenType: 'Bearer',
  expiresIn: 60,
  sessionId: 'family-$account',
  account: AccountProfile(userId: account, email: '$account@example.invalid', displayName: account),
  workspace: tenant == null
      ? null
      : UserProfile(userId: account, tenantId: tenant, displayName: account, role: 'member'),
);
Session opaque(FakeClock clock, {String account = 'a', bool workspace = false, bool expired = false}) {
  final now = clock.nowUtc().subtract(Duration(seconds: expired ? 120 : 0));
  return Session(
    mode: ConnectionMode.selfHosted,
    baseUrl: 'https://learn.example',
    serverInfo: ServerInfo.fromJson({...loadFixture('server-info.json'), 'mode': 'multi_tenant'}),
    accountCredentials: SessionCredential.issue(credential('root-$account', account: account), now),
    workspaceCredentials: workspace
        ? SessionCredential.issue(credential('workspace-$account', account: account, tenant: 'one'), now)
        : null,
  );
}

/// 会话命令跨真实异步区执行，交替推进界面和任务，直到 [done]。
Future<void> settleUntil(WidgetTester tester, bool Function() done) async {
  for (var i = 0; i < 60 && !done(); i++) {
    await tester.pump(const Duration(milliseconds: 20));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
  }
  await tester.pump(const Duration(milliseconds: 400));
}

class SessionNetwork {
  final rotations = <String>[];
  final revocations = <(String?, bool)>[];
  Future<SessionResponse> Function(String)? rotate;
  Future<SessionResponse> Function(String)? select;
  Object? revocationError;
  Object? membershipsError;
  List<MembershipSummary> members = const [];
  int emptyAccountsClosed = 0;
  int logins = 0;
  int registrations = 0;
}

class SessionApi extends MemoswishApi {
  SessionApi(this.network, {required super.baseUrl, super.accessToken, super.mode});
  final SessionNetwork network;
  @override
  Future<PrivacyPolicy> privacyPolicy() async => const PrivacyPolicy();

  @override
  Future<SessionResponse> rotateSession(String refreshToken) async {
    network.rotations.add(refreshToken);
    return network.rotate!(refreshToken);
  }

  @override
  Future<SessionResponse> selectWorkspace(String tenantId) => network.select!(tenantId);
  @override
  Future<void> revokeSession({bool everywhere = false}) async {
    network.revocations.add((authHeaders['Authorization'], everywhere));
    if (network.revocationError != null) throw network.revocationError!;
  }

  @override
  Future<List<MembershipSummary>> memberships() async {
    if (network.membershipsError != null) throw network.membershipsError!;
    return network.members;
  }

  @override
  Future<int> closeEmptyAccount() async {
    network.emptyAccountsClosed++;
    return 204;
  }

  @override
  Future<ServerInfo> serverInfo() async =>
      ServerInfo.fromJson({...opaque(FakeClock()).serverInfo.toJson(), 'registration_open': true});
  @override
  Future<SessionResponse> loginSession(LoginRequest request) async {
    network.logins++;
    return credential('login');
  }

  @override
  Future<SessionResponse> registerSession(RegisterRequest request) async {
    network.registrations++;
    return credential('register');
  }
}
