import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/data/auth/account_export.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/engine/auth/account_actions.dart';
import 'package:memoswish/presentation/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../engine/account_lifecycle_test.dart' show FakeLifecycleAccount;
import '../support/fakes.dart';
import '../support/provider_lifecycle.dart';
import '../support/session_fakes.dart';
import 'session_failure_matrix_test.dart' show MatrixApi, MatrixWorld, Outcome, resultOf;
import 'session_transition_test.dart' show Transition, TransitionBarrier, runTransition;

class CommandAccount extends FakeLifecycleAccount {
  CommandAccount(this.world, this.barrier, this.networkFailure);
  final MatrixWorld world;
  final TransitionBarrier barrier;
  final bool networkFailure;
  @override
  Future<int> command(Object request) async {
    await barrier.pause();
    if (networkFailure) throw const NetworkException('Offline');
    if (request is CloseAccountRequest) {
      world.families.removeWhere((family) => family == 'family-a' || family == 'family-a-other');
    }
    return 204;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final command in ['leave', 'delete', 'close', 'export', 'workspaceExport']) {
    for (final accountOnly in [false, true]) {
      if (accountOnly && command != 'close') continue;
      for (final next in Transition.values) {
        for (final failure in ['none', 'network', 'cleanup']) {
          if (command.contains('Export') || command == 'export') {
            if (failure != 'none') continue;
          }
          test('account command $command/root=$accountOnly/$failure -> ${next.name} preserves ownership', () async {
            SharedPreferences.setMockInitialValues({});
            final prefs = await SharedPreferences.getInstance();
            final directory = await Directory.systemTemp.createTemp('ltk-account-session-');
            addTearDown(() => directory.delete(recursive: true));
            final clock = FakeClock();
            final initial = opaque(clock, workspace: true);
            final store = MemorySessionStore(session: initial);
            final barrier = TransitionBarrier();
            final world = MatrixWorld(Transition.connect, Outcome.success, TransitionBarrier());
            final repository = CommandAccount(world, barrier, failure == 'network');
            final container = ProviderContainer(
              overrides: [
                clockProvider.overrideWithValue(clock),
                sharedPreferencesProvider.overrideWithValue(prefs),
                sessionStoreProvider.overrideWithValue(store),
                accountRepositoryProvider.overrideWithValue(repository),
                assetCacheDirectoryProvider.overrideWithValue(directory),
                apiFactoryProvider.overrideWithValue(
                  (baseUrl, {accessToken, mode = ConnectionMode.selfHosted}) =>
                      MatrixApi(world, baseUrl: baseUrl, accessToken: accessToken, mode: mode),
                ),
                fileAccountExportProvider.overrideWith((ref) {
                  final destination = FileAccountExport(
                    documentsDirectory: () async {
                      if (failure == 'cleanup') throw const FileSystemException('Directory unavailable');
                      return directory;
                    },
                    cacheDirectory: () async => directory,
                    temporaryDirectory: () async => directory,
                    share: (_) => barrier.pause(),
                  );
                  final resources = ref.read(sessionResourcesProvider);
                  resources.register(destination.retire);
                  ref.onDispose(() {
                    resources.unregister(destination.retire);
                    unawaited(destination.retire());
                  });
                  return destination;
                }),
              ],
            );
            addTearDown(() => disposeSessionContainer(container));
            final controller = container.read(sessionProvider.notifier);
            final actions = container.read(accountActionsProvider);
            if (accountOnly) await controller.chooseWorkspace();
            final before = container.read(sessionProvider);
            const confirmation = WorkspaceConfirmation(confirmedTenantId: 'one');
            Future<void> checked(Future<AccountErasureResult> operation) async {
              final result = await operation;
              expect(result.status, 204);
              expect(result.localCleanupFailed, failure == 'cleanup');
            }

            final first = switch (command) {
              'leave' => checked(actions.leave(confirmation)),
              'delete' => checked(actions.deleteWorkspace(confirmation)),
              'close' => checked(
                actions.closeAccount(const CloseAccountRequest(confirmedUserId: 'a', confirmedExclusiveWorkspaces: [])),
              ),
              'export' => actions.export(),
              _ => actions.exportWorkspace(),
            };
            final firstResult = resultOf(first);
            await barrier.entered.future;
            var completed = false;
            final second = resultOf(runTransition(controller, next, opaque(clock, account: 'b'))).then((result) {
              completed = true;
              return result;
            });
            await container.pump();
            expect(completed, false);
            expect(container.read(sessionProvider), same(before));
            expect(world.rotations, isEmpty);
            expect(world.calls, isEmpty);
            barrier.release.complete();
            final result = await firstResult;
            final secondResult = await second;
            if (failure == 'network') {
              expect(result, isA<NetworkException>());
            } else if (command != 'export' && command != 'workspaceExport') {
              expect(result, isNull);
            }
            final cleared = command != 'export' && command != 'workspaceExport' && failure != 'network';
            if (cleared && next == Transition.select) {
              expect(secondResult, isA<StateError>());
            } else if (cleared && command == 'close' && next == Transition.logoutEverywhere) {
              expect(secondResult, isA<SessionRevocationException>());
            } else {
              expect(secondResult, isNull);
            }
            world.assertOwnership(container, {'family-a', if (next == Transition.connect) 'family-b'});
            expect(store.session, same(container.read(sessionProvider)));
            if (cleared &&
                ![Transition.connect, Transition.logoutCurrent, Transition.logoutEverywhere].contains(next)) {
              expect(container.read(sessionProvider), isNull);
              expect(controller.pendingRevocations, command == 'close' ? isEmpty : hasLength(1));
            }
            if (command == 'export' || command == 'workspaceExport') {
              expect(await File('${directory.path}/learntok-account-export.json').exists(), true);
            }
          });
        }
      }
    }
  }
}
