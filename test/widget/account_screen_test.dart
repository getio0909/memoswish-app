import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/engine/auth/account_actions.dart';
import 'package:memoswish/presentation/account/account_screen.dart';
import 'package:memoswish/presentation/account/backup_screen.dart';
import 'package:memoswish/presentation/connect/connect_controller.dart';
import 'package:memoswish/presentation/connect/connect_screen.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/l10n/localization.dart';
import 'package:memoswish/presentation/providers.dart';

import '../engine/account_actions_test.dart' show FakeAccount, FakeExport;
import '../engine/account_lifecycle_test.dart' show FakeLifecycleAccount;
import '../engine/social_login_test.dart' show TestBrowser;
import '../support/fakes.dart';
import '../support/session_fakes.dart';

final testZh = lookupAppLocalizations(const Locale('zh'));
final testEn = lookupAppLocalizations(const Locale('en'));

void main() {
  Future<ProviderContainer> setup(
    WidgetTester tester, {
    required Widget screen,
    FakeAccount? repo,
    bool supported = true,
    String locale = 'zh',
    bool lifecycle = false,
  }) async {
    final session = Session(
      mode: ConnectionMode.selfHosted,
      baseUrl: 'https://learn.example',
      serverInfo: ServerInfo.fromJson({
        ...loadFixture('server-info-oidc.json'),
        'opaque_sessions': false,
        'protocol_version': lifecycle ? '2.10.0' : '2.5.0',
        if (lifecycle) 'mode': 'multi_tenant',
        if (lifecycle) 'features': ['study-progress-v1'],
      }),
      accessToken: 'app-jwt',
      user: AuthResponse.fromJson(loadFixture('auth-response.json')).user,
    );
    final browser = TestBrowser()..supported = supported;
    final store = MemorySessionStore(session: screen is AccountScreen ? session : null);
    final account = repo ?? FakeAccount();
    final container = ProviderContainer(
      overrides: [
        sessionStoreProvider.overrideWithValue(store),
        authBrowserProvider.overrideWithValue(browser),
        authRepositoryProvider.overrideWithValue(FakeAuthRepository(info: session.serverInfo)),
        accountRepositoryProvider.overrideWithValue(account),
        accountActionsProvider.overrideWithValue(
          AccountActions(
            repository: account,
            supportsLifecycle: lifecycle,
            clearLocal: () async {
              await store.clearSession();
            },
            destination: FakeExport(),
          ),
        ),
        assetCacheDirectoryProvider.overrideWithValue(Directory.systemTemp),
      ],
    );
    addTearDown(container.dispose);
    await container.read(settingsProvider.notifier).setLocale(locale);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          locale: resolveAppLocale(locale),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: screen,
        ),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  testWidgets('login shows only advertised provider buttons next to password login', (tester) async {
    final container = await setup(tester, screen: const ConnectScreen(), locale: 'en');
    await container.read(connectControllerProvider.notifier).probe('https://learn.example');
    await tester.pumpAndSettle();
    final providers = container.read(connectControllerProvider).pendingInfo!.oidcProviders;
    for (final provider in providers) {
      expect(find.byKey(ValueKey('provider-${provider.id}')), findsOneWidget);
      expect(find.text(testEn.providerLogin(provider.name)), findsOneWidget);
    }
    expect(find.byKey(const ValueKey('provider-unconfigured')), findsNothing);
    expect(find.byKey(const ValueKey('email-field')), findsOneWidget);
    expect(find.byKey(const ValueKey('password-field')), findsOneWidget);
  });
  testWidgets('desktop never exposes social browser buttons', (tester) async {
    final container = await setup(tester, screen: const ConnectScreen(), supported: false);
    await container.read(connectControllerProvider.notifier).probe('https://learn.example');
    await tester.pumpAndSettle();
    for (final provider in container.read(connectControllerProvider).pendingInfo!.oidcProviders) {
      expect(find.byKey(ValueKey('provider-${provider.id}')), findsNothing);
    }
  });
  testWidgets('account lists linked identities and configured linking buttons', (tester) async {
    await setup(tester, screen: const AccountScreen());
    expect(find.byKey(const ValueKey('identity-google-person')), findsOneWidget);
    expect(find.text(testZh.unlinkAction), findsOneWidget);
    expect(find.text(testZh.recentAuth), findsOneWidget);
    expect(find.byKey(const ValueKey('export-account')), findsOneWidget);
  });
  testWidgets('erasure requires explicit confirmation and cancellation sends no request', (tester) async {
    final repo = FakeAccount();
    await setup(tester, screen: const AccountScreen(), repo: repo);
    await tester.ensureVisible(find.byKey(const ValueKey('erase-account')));
    await tester.tap(find.byKey(const ValueKey('erase-account')));
    await tester.pumpAndSettle();
    expect(find.text(testZh.eraseWarning), findsOneWidget);
    expect(repo.deletions, 0);
    await tester.tap(find.byKey(const ValueKey('erase-cancel')));
    await tester.pumpAndSettle();
    expect(repo.deletions, 0);
    expect(find.byType(AlertDialog), findsNothing);
  });
  for (final status in [202, 204]) {
    testWidgets('confirmed erasure renders correct $status notice', (tester) async {
      final repo = FakeAccount()..status = status;
      await setup(tester, screen: const AccountScreen(), repo: repo, locale: 'en');
      await tester.ensureVisible(find.byKey(const ValueKey('erase-account')));
      await tester.tap(find.byKey(const ValueKey('erase-account')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('erase-confirm')));
      await tester.pumpAndSettle();
      expect(repo.deletions, 1);
      expect(find.text(status == 202 ? testEn.erasePending : testEn.eraseDone), findsOneWidget);
    });
  }
  testWidgets('a person’s only workspace cannot be deleted by mistake', (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final leave = find.byKey(const ValueKey('leave-workspace'));
    final delete = find.byKey(const ValueKey('delete-workspace'));
    await _openAccount(tester, role: 'owner', workspaces: 1);
    expect(leave, findsNothing);
    expect(delete, findsNothing);
    expect(find.byKey(const ValueKey('choose-workspace')), findsNothing);
    expect(find.byKey(const ValueKey('close-account')), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await _openAccount(tester, role: 'owner', workspaces: 2);
    expect(leave, findsOneWidget);
    expect(delete, findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await _openAccount(tester, role: 'member', workspaces: 1);
    expect(leave, findsOneWidget);
    expect(delete, findsNothing);
  });
  testWidgets('the owner of a workspace other people use is shown how to delete the account', (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await _openAccount(tester, role: 'owner', workspaces: 1, account: _SharedAccount());
    expect(find.byKey(const ValueKey('delete-workspace')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('close-account')));
    final confirm = find.byKey(const ValueKey('lifecycle-confirm'));
    await settleUntil(tester, () => confirm.evaluate().isNotEmpty);
    await tester.tap(confirm);
    final message = find.text(testZh.closeSharedError);
    await settleUntil(tester, () => message.evaluate().isNotEmpty);
    expect(message, findsOneWidget);
    expect(find.byKey(const ValueKey('delete-workspace')), findsOneWidget);
  });
  testWidgets('the account page can be retried when only the workspace list failed to load', (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final network = SessionNetwork()..membershipsError = const NetworkException('Connection closed');
    await _openAccount(tester, role: 'member', workspaces: 1, network: network);
    final leave = find.byKey(const ValueKey('leave-workspace'));
    final retry = find.text(testZh.retry);
    await settleUntil(tester, () => retry.evaluate().isNotEmpty);
    expect(leave, findsNothing);
    network.membershipsError = null;
    await tester.tap(retry);
    await settleUntil(tester, () => leave.evaluate().isNotEmpty);
    expect(retry, findsNothing);
  });
  testWidgets('deleting the account says what is lost and offers a backup first', (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = FakeLifecycleAccount();
    await setup(tester, screen: const AccountScreen(), repo: repo, lifecycle: true);
    await tester.tap(find.byKey(const ValueKey('close-account')));
    await tester.pumpAndSettle();
    expect(find.textContaining(testZh.closeAccountWarning), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('confirm-instead')));
    await tester.pumpAndSettle();
    expect(find.byType(BackupScreen), findsOneWidget);
    expect(repo.commands, isEmpty);
  });
  for (final (own, shared) in [(1, 0), (0, 1), (1, 1), (2, 0), (2, 1)]) {
    testWidgets('deleting the account with $own own and $shared shared workspaces says what a backup covers', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await setup(tester, screen: const AccountScreen(), repo: _ManyWorkspaces(own, shared), lifecycle: true);
      await tester.tap(find.byKey(const ValueKey('close-account')));
      await tester.pumpAndSettle();
      expect(find.textContaining(testZh.closeAccountWarning), findsOneWidget);
      expect(find.textContaining(testZh.closeAccountEach), own + shared > 1 ? findsOneWidget : findsNothing);
      expect(find.textContaining(testZh.closeAccountWorkspaces(2)), own > 1 ? findsOneWidget : findsNothing);
    });
  }
  testWidgets('modern account screen confirms a named workspace and never uses legacy erase', (tester) async {
    final repo = FakeLifecycleAccount();
    await setup(tester, screen: const AccountScreen(), repo: repo, lifecycle: true);
    expect(find.byKey(const ValueKey('erase-account')), findsNothing);
    expect(find.byKey(const ValueKey('close-account')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('delete-workspace')));
    await tester.tap(find.byKey(const ValueKey('delete-workspace')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('lifecycle-confirm')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('lifecycle-confirm')));
    await tester.pumpAndSettle();
    expect(repo.commands.single, isA<WorkspaceConfirmation>());
    expect(
      (repo.commands.single as WorkspaceConfirmation).confirmedTenantId,
      AuthResponse.fromJson(loadFixture('auth-response.json')).user.tenantId,
    );
    expect(repo.deletions, 0);
  });
}

/// 工作区里还有别人时，服务器拒绝唯一的所有者删除账号。
class _ManyWorkspaces extends FakeLifecycleAccount {
  _ManyWorkspaces(this.own, this.shared);
  final int own, shared;

  @override
  Future<PersonalAccountExport> exportPersonal() async {
    final json = loadFixture('personal-account-export.json');
    final workspace = (json['workspaces']! as List).first as Map<String, Object?>;
    return PersonalAccountExport.fromJson({
      ...json,
      'workspaces': [
        for (var i = 0; i < own + shared; i++) {...workspace, 'tenant_id': 'workspace-$i', 'exclusive': i < own},
      ],
    });
  }
}

class _SharedAccount extends FakeLifecycleAccount {
  @override
  Future<PersonalAccountExport> exportPersonal() async {
    final json = loadFixture('personal-account-export.json');
    return PersonalAccountExport.fromJson({
      ...json,
      'workspaces': [
        for (final workspace in json['workspaces']! as List) {...workspace as Map<String, Object?>, 'exclusive': false},
      ],
    });
  }

  @override
  Future<int> closeAccount(CloseAccountRequest request) async =>
      throw const ApiException(statusCode: 409, code: 'conflict', message: 'sole owner of shared workspace');
}

// 服务端会话的工作区数量决定能否离开或删除当前工作区。
Future<void> _openAccount(
  WidgetTester tester, {
  required String role,
  required int workspaces,
  FakeLifecycleAccount? account,
  SessionNetwork? network,
}) async {
  final clock = FakeClock();
  final repository = account ?? FakeLifecycleAccount();
  final base = opaque(clock, workspace: true);
  final selected = credential('workspace-a', tenant: 'one');
  final session = base.withCredentials(
    workspace: SessionCredential.issue(
      SessionResponse(
        accessToken: selected.accessToken,
        refreshToken: selected.refreshToken,
        tokenType: selected.tokenType,
        expiresIn: selected.expiresIn,
        sessionId: selected.sessionId,
        account: selected.account,
        workspace: UserProfile(userId: 'a', tenantId: 'one', displayName: 'a', role: role),
      ),
      clock.nowUtc(),
    ),
  );
  final server = (network ?? SessionNetwork())
    ..members = [
      for (var i = 0; i < workspaces; i++) MembershipSummary(tenantId: i == 0 ? 'one' : 't$i', name: 'W$i', role: role),
    ];
  final container = ProviderContainer(
    overrides: [
      sessionStoreProvider.overrideWithValue(MemorySessionStore(session: session)),
      clockProvider.overrideWithValue(clock),
      accountActionsProvider.overrideWithValue(
        AccountActions(
          repository: repository,
          supportsLifecycle: true,
          clearLocal: () async {},
          destination: FakeExport(),
        ),
      ),
      accountRepositoryProvider.overrideWithValue(repository),
      assetCacheDirectoryProvider.overrideWithValue(Directory.systemTemp),
      apiFactoryProvider.overrideWithValue(
        (url, {accessToken, mode = ConnectionMode.selfHosted}) =>
            SessionApi(server, baseUrl: url, accessToken: accessToken, mode: mode),
      ),
    ],
  );
  addTearDown(container.dispose);
  await tester.runAsync(container.read(sessionProvider.notifier).restore);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: AccountScreen()),
    ),
  );
  await settleUntil(tester, () => false);
}

class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({required this.info});
  final ServerInfo info;
  @override
  Future<ServerInfo> fetchServerInfo(String baseUrl) async => info;
  @override
  Future<AuthResponse> login(String baseUrl, LoginRequest request) async =>
      AuthResponse.fromJson(loadFixture('auth-response.json'));
  @override
  Future<AuthResponse> register(String baseUrl, RegisterRequest request) async =>
      AuthResponse.fromJson(loadFixture('auth-response.json'));
  @override
  Future<AuthResponse> refreshToken() async => AuthResponse.fromJson(loadFixture('auth-response.json'));
  @override
  Future<UserProfile> me() async => AuthResponse.fromJson(loadFixture('auth-response.json')).user;
}
