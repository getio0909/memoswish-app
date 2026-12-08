import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/engine/auth/account_actions.dart';
import 'package:memoswish/presentation/account/account_screen.dart';
import 'package:memoswish/presentation/connect/connect_controller.dart';
import 'package:memoswish/presentation/connect/connect_screen.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/l10n/localization.dart';
import 'package:memoswish/presentation/providers.dart';

import '../engine/account_actions_test.dart' show FakeAccount, FakeExport;
import '../engine/account_lifecycle_test.dart' show FakeLifecycleAccount;
import '../engine/social_login_test.dart' show TestBrowser;
import '../support/fakes.dart';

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
