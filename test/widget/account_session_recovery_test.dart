import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/data/storage/secure_session_store.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/presentation/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../engine/account_actions_test.dart' show FakeExport;
import '../engine/account_lifecycle_test.dart' show FakeLifecycleAccount;
import '../support/fakes.dart';
import '../support/provider_lifecycle.dart';
import '../support/session_fakes.dart';
import 'session_failure_matrix_test.dart' show MatrixApi, MatrixWorld, Outcome;
import 'session_transition_test.dart' show Transition, TransitionBarrier;

class FailingCleanupVault implements CredentialVault {
  String? value;
  int failures = 0;
  bool failDelete = false;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> delete() async {
    if (failDelete) throw StateError('Vault deletion unavailable');
    value = null;
  }

  @override
  Future<void> write(String value) async {
    if (failures > 0) {
      failures--;
      throw StateError('Vault unavailable');
    }
    this.value = value;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final status in [202, 204]) {
    test('confirmed close keeps server status when final journal removal fails status=$status', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final directory = await Directory.systemTemp.createTemp('ltk-close-journal-');
      addTearDown(() => directory.delete(recursive: true));
      final clock = FakeClock();
      final initial = opaque(clock, workspace: true);
      final vault = FailingCleanupVault();
      final store = SecureSessionStore(prefs, vault);
      await store.initialize();
      await store.saveSession(initial);
      final repository = FakeLifecycleAccount()..status = status;
      final container = ProviderContainer(
        overrides: [
          clockProvider.overrideWithValue(clock),
          sharedPreferencesProvider.overrideWithValue(prefs),
          sessionStoreProvider.overrideWithValue(store),
          accountRepositoryProvider.overrideWithValue(repository),
          accountExportDestinationProvider.overrideWithValue(FakeExport()),
          assetCacheDirectoryProvider.overrideWithValue(directory),
        ],
      );
      Future<void>? disposal;
      Future<void> dispose() => disposal ??= disposeSessionContainer(container);
      addTearDown(dispose);
      final actions = container.read(accountActionsProvider);
      vault.failDelete = true;
      final result = await actions.closeAccount(
        const CloseAccountRequest(confirmedUserId: 'a', confirmedExclusiveWorkspaces: []),
      );
      expect(result.status, status);
      expect(result.localCleanupFailed, true);
      expect(repository.commands, hasLength(1));
      expect(container.read(sessionProvider), isNull);
      expect(container.read(sessionProvider.notifier).pendingRevocations, isEmpty);
      expect(store.loadSession(), isNull);
      await dispose();
      final restarted = SecureSessionStore(prefs, vault);
      await restarted.initialize();
      expect(restarted.loadSession(), isNull);
      expect(restarted.loadPendingRevocations(), hasLength(1));
    });
  }
  for (final deleting in [false, true]) {
    for (final persistent in [false, true]) {
      test(
        'workspace cleanup journal failure survives secure restart delete=$deleting persistent=$persistent',
        () async {
          SharedPreferences.setMockInitialValues({});
          final prefs = await SharedPreferences.getInstance();
          final directory = await Directory.systemTemp.createTemp('ltk-cleanup-recovery-');
          addTearDown(() => directory.delete(recursive: true));
          final clock = FakeClock();
          final initial = opaque(clock, workspace: true);
          final vault = FailingCleanupVault();
          final store = SecureSessionStore(prefs, vault);
          await store.initialize();
          await store.saveSession(initial);
          final world = MatrixWorld(Transition.connect, Outcome.success, TransitionBarrier());
          final container = ProviderContainer(
            overrides: [
              clockProvider.overrideWithValue(clock),
              sharedPreferencesProvider.overrideWithValue(prefs),
              sessionStoreProvider.overrideWithValue(store),
              accountRepositoryProvider.overrideWithValue(FakeLifecycleAccount()),
              accountExportDestinationProvider.overrideWithValue(FakeExport()),
              assetCacheDirectoryProvider.overrideWithValue(directory),
              apiFactoryProvider.overrideWithValue(
                (baseUrl, {accessToken, mode = ConnectionMode.selfHosted}) =>
                    MatrixApi(world, baseUrl: baseUrl, accessToken: accessToken, mode: mode),
              ),
            ],
          );
          Future<void>? disposal;
          Future<void> dispose() => disposal ??= disposeSessionContainer(container);
          addTearDown(dispose);
          final actions = container.read(accountActionsProvider);
          vault.failures = persistent ? 2 : 1;
          const confirmation = WorkspaceConfirmation(confirmedTenantId: 'one');
          final result = await (deleting ? actions.deleteWorkspace(confirmation) : actions.leave(confirmation));
          expect(result.status, 204);
          expect(result.localCleanupFailed, true);
          expect(container.read(sessionProvider), isNull);
          expect(container.read(sessionProvider.notifier).pendingRevocations, hasLength(1));
          expect(world.validAccess(initial.accountCredentials!.response.accessToken), true);
          if (!persistent) world.assertOwnership(container, {'family-a'});
          await dispose();
          final restarted = SecureSessionStore(prefs, vault);
          await restarted.initialize();
          final owned = [
            if (restarted.loadSession() != null) restarted.loadSession()!,
            ...restarted.loadPendingRevocations(),
          ];
          expect(owned, hasLength(1));
          expect(owned.single.accountCredentials!.toJson(), initial.accountCredentials!.toJson());
          expect(restarted.loadSession(), persistent ? isNotNull : isNull);
          expect(restarted.loadPendingRevocations(), persistent ? isEmpty : hasLength(1));
        },
      );
    }
  }
}
