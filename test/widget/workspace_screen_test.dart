import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/app.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/presentation/account/workspace_screen.dart';
import 'package:memoswish/presentation/connect/connect_controller.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/layout/setting_row.dart';
import 'package:memoswish/presentation/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fakes.dart';
import '../support/session_fakes.dart';

final testZh = lookupAppLocalizations(const Locale('zh'));

void main() {
  testWidgets('the only workspace opens without asking', (tester) async {
    final clock = FakeClock();
    final network = SessionNetwork()
      ..members = [const MembershipSummary(tenantId: 't0', name: 'Workspace 0', role: 'owner')]
      ..select = (tenant) async => credential('selected', tenant: tenant);
    final container = ProviderContainer(
      overrides: [
        sessionStoreProvider.overrideWithValue(MemorySessionStore(session: opaque(clock))),
        clockProvider.overrideWithValue(clock),
        apiFactoryProvider.overrideWithValue(
          (url, {accessToken, mode = ConnectionMode.selfHosted}) =>
              SessionApi(network, baseUrl: url, accessToken: accessToken, mode: mode),
        ),
      ],
    );
    addTearDown(container.dispose);
    await tester.runAsync(container.read(sessionProvider.notifier).restore);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: WorkspaceScreen()),
      ),
    );
    // 选择经过真实的验证和存储链，交替推进界面和异步任务。
    for (var i = 0; i < 50 && container.read(sessionProvider)?.workspaceCredentials == null; i++) {
      await tester.pump(const Duration(milliseconds: 20));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
    }
    expect(container.read(sessionProvider)!.workspaceCredentials?.response.workspace?.tenantId, 't0');
  });

  for (final count in [0, 3]) {
    testWidgets('$count memberships stay account-only until explicit selection', (tester) async {
      final clock = FakeClock();
      final network = SessionNetwork()
        ..members = List.generate(
          count,
          (i) => MembershipSummary(tenantId: 't$i', name: 'Workspace $i', role: 'member'),
        );
      final container = ProviderContainer(
        overrides: [
          sessionStoreProvider.overrideWithValue(MemorySessionStore(session: opaque(clock))),
          clockProvider.overrideWithValue(clock),
          apiFactoryProvider.overrideWithValue(
            (url, {accessToken, mode = ConnectionMode.selfHosted}) =>
                SessionApi(network, baseUrl: url, accessToken: accessToken, mode: mode),
          ),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: RootGate()),
        ),
      );
      await tester.pumpAndSettle();
      expect(container.read(accountScopeProvider), isNull);
      if (count == 0) {
        expect(find.text(testZh.noWorkspaces), findsOneWidget);
      }
      for (var i = 0; i < count; i++) {
        expect(find.byKey(ValueKey('workspace-t$i')), findsOneWidget);
      }
      if (count > 0) {
        network.select = (tenant) async => credential('selected', tenant: tenant);
        // 选择页的回调走完整验证和存储链；无需启动测试音频。
        final tile = tester.widget<SettingRow>(find.byKey(const ValueKey('workspace-t0')));
        final installed = Completer<void>();
        final subscription = container.listen(sessionProvider, (_, next) {
          if (next?.workspaceCredentials != null && !installed.isCompleted) installed.complete();
        });
        tile.onTap!();
        await installed.future;
        subscription.close();
        expect(container.read(sessionProvider)!.workspaceCredentials?.response.workspace?.tenantId, 't0');
      }
    });
  }
  testWidgets('an account without workspaces can be deleted so the email can register again', (tester) async {
    final clock = FakeClock();
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final network = SessionNetwork();
    final container = ProviderContainer(
      overrides: [
        sessionStoreProvider.overrideWithValue(MemorySessionStore(session: opaque(clock))),
        sharedPreferencesProvider.overrideWithValue(prefs),
        clockProvider.overrideWithValue(clock),
        apiFactoryProvider.overrideWithValue(
          (url, {accessToken, mode = ConnectionMode.selfHosted}) =>
              SessionApi(network, baseUrl: url, accessToken: accessToken, mode: mode),
        ),
      ],
    );
    addTearDown(container.dispose);
    await tester.runAsync(container.read(sessionProvider.notifier).restore);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: WorkspaceScreen()),
      ),
    );
    await settleUntil(tester, () => find.byKey(const ValueKey('close-empty-account')).evaluate().isNotEmpty);
    await tester.ensureVisible(find.byKey(const ValueKey('close-empty-account')));
    await tester.tap(find.byKey(const ValueKey('close-empty-account')));
    await tester.pump(const Duration(milliseconds: 400));
    expect(network.emptyAccountsClosed, 0, reason: 'nothing happens before the choice is confirmed');
    await tester.tap(find.byKey(const ValueKey('close-empty-confirm')));
    await settleUntil(tester, () => container.read(sessionProvider) == null);
    expect(network.emptyAccountsClosed, 1);
    expect(container.read(sessionProvider), isNull);
    expect(container.read(sessionNoticeProvider), isNull);
    // 账号已不存在，本机不再向服务器撤销它的登录。
    expect(network.revocations, isEmpty);
  });
  test('capability chooses opaque password and register flows, successful login clears busy state', () async {
    final network = SessionNetwork();
    final container = ProviderContainer(
      overrides: [
        sessionStoreProvider.overrideWithValue(MemorySessionStore()),
        clockProvider.overrideWithValue(FakeClock()),
        apiFactoryProvider.overrideWithValue(
          (url, {accessToken, mode = ConnectionMode.selfHosted}) =>
              SessionApi(network, baseUrl: url, accessToken: accessToken, mode: mode),
        ),
      ],
    );
    addTearDown(container.dispose);
    final connect = container.read(connectControllerProvider.notifier);
    await connect.probe('https://learn.example');
    await connect.login('a@example.invalid', 'synthetic-password');
    expect(network.logins, 1);
    expect(container.read(sessionProvider)!.isAccountOnly, true);
    expect(container.read(connectControllerProvider).busy, false);
    await container.read(sessionProvider.notifier).logout();
    await connect.probe('https://learn.example');
    await connect.register(email: 'b@example.invalid', password: 'synthetic-password', displayName: 'B');
    expect(network.registrations, 1);
    expect(container.read(sessionProvider)!.accessToken, 'access-register');
    expect(container.read(connectControllerProvider).busy, false);
  });
}
