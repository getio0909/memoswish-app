import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/data/storage/secure_session_store.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/presentation/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/secure_session_store_test.dart' show MemoryVault;
import '../support/fakes.dart';
import '../support/session_fakes.dart';
import 'session_cancellation_matrix_test.dart' show Compensation;
import 'session_failure_matrix_test.dart' show MatrixApi, MatrixWorld, Outcome, resultOf;
import 'session_transition_test.dart' show Transition, TransitionBarrier;

enum Issuance { beforeRequest, afterCommit }

enum Handoff { install, cancelQueued, cancelDrain, cancelSave }

void main() {
  for (final issuance in Issuance.values) {
    for (final everywhere in [false, true]) {
      for (final handoff in Handoff.values) {
        for (final compensation in Compensation.values) {
          test('issuance matrix ${issuance.name}/all=$everywhere/${handoff.name}/${compensation.name}', () async {
            SharedPreferences.setMockInitialValues({});
            final prefs = await SharedPreferences.getInstance();
            final vault = MemoryVault();
            final clock = FakeClock();
            final installation = TransitionBarrier();
            final store = SnapshotStore(prefs, vault, installation);
            await store.initialize();
            await store.saveSession(opaque(clock));
            final world = SnapshotWorld(handoff == Handoff.install ? Compensation.success : compensation);
            ProviderContainer makeContainer(SessionStore storage) => ProviderContainer(
              overrides: [
                clockProvider.overrideWithValue(clock),
                sessionStoreProvider.overrideWithValue(storage),
                apiFactoryProvider.overrideWithValue(
                  (baseUrl, {accessToken, mode = ConnectionMode.selfHosted}) =>
                      SnapshotApi(world, baseUrl: baseUrl, accessToken: accessToken, mode: mode),
                ),
              ],
            );
            final container = makeContainer(store);
            addTearDown(container.dispose);
            final controller = container.read(sessionProvider.notifier);
            final draining = TransitionBarrier();
            final resources = container.read(sessionResourcesProvider);
            resources.register(draining.pause);
            final logout = resultOf(controller.logout(everywhere: everywhere));
            await draining.entered.future;
            resources.unregister(draining.pause);
            if (issuance == Issuance.afterCommit) {
              draining.release.complete();
              // 远端事务已完成，但控制器尚未收到成功响应。
              await world.response.entered.future;
            }
            final response = SessionResponse.fromJson(credential('late-a').toJson()..['session_id'] = 'family-late-a');
            final workspace = SessionResponse.fromJson(
              credential('late-workspace-a', tenant: 'one').toJson()..['session_id'] = response.sessionId,
            );
            world.issue(response);
            world.issue(workspace);
            final target = opaque(clock).withCredentials(
              root: SessionCredential.issue(response, clock.nowUtc()),
              workspace: SessionCredential.issue(workspace, clock.nowUtc()),
            );
            var valid = true;
            final connecting = resultOf(controller.connect(target, stillValid: () => valid));
            if (issuance == Issuance.beforeRequest) {
              draining.release.complete();
              await world.response.entered.future;
            }
            final covered = issuance == Issuance.beforeRequest && everywhere;
            if (handoff == Handoff.cancelQueued) valid = false;
            if (handoff == Handoff.cancelDrain) resources.register(installation.pause);
            if (handoff == Handoff.cancelSave) store.pause = true;
            await Future<void>.delayed(Duration.zero);
            world.assertOwnership(container, {'family-a', 'family-late-a'});
            world.response.release.complete();
            if (!covered && (handoff == Handoff.cancelDrain || handoff == Handoff.cancelSave)) {
              await installation.entered.future;
              valid = false;
              installation.release.complete();
            }
            expect(await logout, isNull);
            final cancelled = handoff != Handoff.install && !covered;
            final failedCompensation = cancelled && compensation != Compensation.success;
            expect(await connecting, failedCompensation ? isA<NetworkException>() : isNull);
            final survives = !covered && (!cancelled || failedCompensation);
            expect(world.validAccess(response.accessToken), survives);
            expect(world.validRefresh(response.refreshToken), survives);
            expect(world.validAccess(workspace.accessToken), survives);
            expect(world.validRefresh(workspace.refreshToken), survives);
            world.assertOwnership(container, {'family-a', 'family-late-a'});
            expect(container.read(sessionProvider)?.toJson(), !covered && !cancelled ? target.toJson() : isNull);
            expect(controller.pendingRevocations, hasLength(failedCompensation ? 1 : 0));
            expect(
              container.read(sessionNoticeProvider),
              failedCompensation ? isA<SessionRevocationException>() : isNull,
            );
            expect(world.calls, [('Bearer access-root-a', everywhere), if (cancelled) ('Bearer access-late-a', false)]);
            world.assertOwnership(container, {'family-a', 'family-late-a'});

            // 从安全字节恢复独立控制器；隐藏所有权不能靠旧内存补足。
            final recovered = SecureSessionStore(prefs, MemoryVault()..value = vault.value);
            await recovered.initialize();
            final restarted = makeContainer(recovered);
            addTearDown(restarted.dispose);
            restarted.read(sessionProvider);
            world.assertOwnership(restarted, {'family-a', 'family-late-a'});
            final next = restarted.read(sessionProvider.notifier);
            if (survives) {
              final result = await resultOf(next.logout());
              final stillPending = cancelled && compensation == Compensation.keepsFailing;
              expect(result, stillPending ? isA<NetworkException>() : isNull);
              expect(world.validAccess(response.accessToken), stillPending);
              expect(world.validRefresh(response.refreshToken), stillPending);
              expect(next.pendingRevocations, hasLength(stillPending ? 1 : 0));
              expect(restarted.read(sessionNoticeProvider), stillPending ? isA<SessionRevocationException>() : isNull);
            }
            expect(world.validAccess('access-root-other'), true);
            expect(world.validRefresh('refresh-root-other'), true);
            expect(world.families.contains('family-a-other'), !everywhere);
            world.assertOwnership(restarted, {'family-a', 'family-late-a'});
          });
        }
      }
    }
  }
}

class SnapshotWorld extends MatrixWorld {
  SnapshotWorld(Compensation compensation) : super(Transition.logoutEverywhere, Outcome.success, TransitionBarrier()) {
    failures = switch (compensation) {
      Compensation.success => 0,
      Compensation.failsOnce => 1,
      Compensation.keepsFailing => 100,
    };
  }
  final response = TransitionBarrier();
  bool firstRequest = true;
  late int failures;
}

class SnapshotApi extends MatrixApi {
  SnapshotApi(SnapshotWorld super.world, {required super.baseUrl, super.accessToken, super.mode});

  @override
  Future<void> revokeSession({bool everywhere = false}) async {
    final snapshot = world as SnapshotWorld;
    world.calls.add((authHeaders['Authorization'], everywhere));
    if (bearer == 'access-late-a' && snapshot.failures > 0) {
      snapshot.failures--;
      throw const NetworkException('Compensation unavailable');
    }
    expect(world.validAccess(bearer), true);
    final family = world.issued[bearer]!;
    // 同账户的事务只覆盖提交时已经签发的族，之后签发不被追溯撤销。
    world.families.removeWhere(
      (candidate) =>
          candidate == family || (everywhere && {'family-a', 'family-a-other', 'family-late-a'}.contains(candidate)),
    );
    if (snapshot.firstRequest) {
      snapshot.firstRequest = false;
      await snapshot.response.pause();
    }
  }
}

class SnapshotStore extends SecureSessionStore {
  SnapshotStore(super.prefs, super.vault, this.barrier);
  final TransitionBarrier barrier;
  bool pause = false;

  @override
  Future<void> saveSession(Session session) async {
    if (pause) {
      pause = false;
      await barrier.pause();
    }
    await super.saveSession(session);
  }
}
