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
import 'session_failure_matrix_test.dart' show MatrixApi, MatrixStore, MatrixWorld, Outcome, resultOf;
import 'session_transition_test.dart' show Transition, TransitionBarrier, isLogout, runTransition;

enum Cancellation { beforeStart, drain, save }

enum Compensation { success, failsOnce, keepsFailing }

void main() {
  test('invalid handoff stays owned without bypassing protocol validation for compensation', () async {
    final clock = FakeClock();
    final store = MemorySessionStore();
    var clients = 0;
    final original = opaque(clock);
    final invalid = Session(
      mode: original.mode,
      baseUrl: original.baseUrl,
      serverInfo: ServerInfo.fromJson(original.serverInfo.toJson()..['protocol_version'] = '99.0.0'),
      accountCredentials: original.accountCredentials,
    );
    final container = ProviderContainer(
      overrides: [
        clockProvider.overrideWithValue(clock),
        sessionStoreProvider.overrideWithValue(store),
        apiFactoryProvider.overrideWithValue((baseUrl, {accessToken, mode = ConnectionMode.selfHosted}) {
          clients++;
          throw StateError('Invalid handoffs must never create API clients');
        }),
      ],
    );
    addTearDown(container.dispose);
    final controller = container.read(sessionProvider.notifier);
    await expectLater(controller.connect(invalid), throwsA(isA<IncompatibleServerException>()));
    expect(controller.pendingRevocations.single.toJson(), invalid.toJson());
    expect(store.pendingRevocations.single.toJson(), invalid.toJson());
    expect(container.read(sessionProvider), isNull);
    expect(clients, 0);
  });
  test('failed handoff persistence and compensation retain memory ownership until later logout', () async {
    final clock = FakeClock();
    final store = PendingFaultStore();
    final world = MatrixWorld(Transition.connect, Outcome.success, TransitionBarrier());
    var offline = true;
    final container = ProviderContainer(
      overrides: [
        clockProvider.overrideWithValue(clock),
        sessionStoreProvider.overrideWithValue(store),
        apiFactoryProvider.overrideWithValue(
          (baseUrl, {accessToken, mode = ConnectionMode.selfHosted}) =>
              CancellationApi(world, () => offline, baseUrl: baseUrl, accessToken: accessToken, mode: mode),
        ),
      ],
    );
    addTearDown(container.dispose);
    final controller = container.read(sessionProvider.notifier);
    await expectLater(controller.connect(opaque(clock, account: 'b')), throwsStateError);
    expect(controller.pendingRevocations.single.accountCredentials!.response.sessionId, 'family-b');
    expect(world.validAccess('access-root-b'), true);
    expect(world.validRefresh('refresh-root-b'), true);
    expect(container.read(sessionProvider), isNull);
    expect(container.read(sessionNoticeProvider), isA<SessionRevocationException>());
    store.fail = false;
    offline = false;
    await controller.logout();
    expect(world.validAccess('access-root-b'), false);
    expect(world.validRefresh('refresh-root-b'), false);
    expect(controller.pendingRevocations, isEmpty);
    expect(store.pendingRevocations, isEmpty);
    expect(container.read(sessionNoticeProvider), isNull);
    world.assertOwnership(container, {'family-b'});
  });
  for (final everywhere in [false, true]) {
    test('confirmed revocation fences queued same-family installation everywhere=$everywhere', () async {
      final clock = FakeClock();
      final barrier = TransitionBarrier();
      final world = MatrixWorld(Transition.logoutCurrent, Outcome.success, TransitionBarrier());
      final store = MatrixStore(world, session: opaque(clock));
      final container = ProviderContainer(
        overrides: [
          clockProvider.overrideWithValue(clock),
          sessionStoreProvider.overrideWithValue(store),
          apiFactoryProvider.overrideWithValue(
            (baseUrl, {accessToken, mode = ConnectionMode.selfHosted}) =>
                MatrixApi(world, baseUrl: baseUrl, accessToken: accessToken, mode: mode),
          ),
        ],
      );
      addTearDown(container.dispose);
      final controller = container.read(sessionProvider.notifier);
      container.read(sessionResourcesProvider).register(barrier.pause);
      final logout = controller.logout(everywhere: everywhere);
      await barrier.entered.future;
      final connecting = controller.connect(opaque(clock));
      barrier.release.complete();
      await Future.wait([logout, connecting]);
      expect(container.read(sessionProvider), isNull);
      expect(store.session, isNull);
      expect(controller.pendingRevocations, isEmpty);
      expect(world.calls, [('Bearer access-root-a', everywhere)]);
      expect(world.validAccess('access-root-a'), false);
      expect(world.validRefresh('refresh-root-a'), false);
      world.assertOwnership(container, {'family-a'});
    });
  }
  for (final cancellation in Cancellation.values) {
    for (final compensation in Compensation.values) {
      for (final everywhere in [false, true]) {
        test(
          'secure restart ${cancellation.name}/${compensation.name}/everywhere=$everywhere drains ownership',
          () async {
            SharedPreferences.setMockInitialValues({});
            final prefs = await SharedPreferences.getInstance();
            final vault = MemoryVault();
            final barrier = TransitionBarrier();
            final clock = FakeClock();
            final store = CancellationSecureStore(prefs, vault, barrier);
            await store.initialize();
            await store.saveSession(opaque(clock));
            final world = MatrixWorld(Transition.connect, Outcome.success, TransitionBarrier());
            var failures = compensation == Compensation.success
                ? 0
                : compensation == Compensation.failsOnce
                ? 1
                : 100;
            ProviderContainer makeContainer(SessionStore storage) => ProviderContainer(
              overrides: [
                clockProvider.overrideWithValue(clock),
                sessionStoreProvider.overrideWithValue(storage),
                apiFactoryProvider.overrideWithValue(
                  (baseUrl, {accessToken, mode = ConnectionMode.selfHosted}) => CancellationApi(
                    world,
                    () {
                      if (failures == 0) return false;
                      failures--;
                      return true;
                    },
                    baseUrl: baseUrl,
                    accessToken: accessToken,
                    mode: mode,
                  ),
                ),
              ],
            );
            final original = makeContainer(store);
            final controller = original.read(sessionProvider.notifier);
            Future<void>? previous;
            if (cancellation == Cancellation.beforeStart) {
              original.read(sessionResourcesProvider).register(barrier.pause);
              previous = controller.chooseWorkspace();
              await barrier.entered.future;
            } else if (cancellation == Cancellation.drain) {
              original.read(sessionResourcesProvider).register(barrier.pause);
            } else {
              store.pause = true;
            }
            var valid = true;
            final installing = resultOf(controller.connect(opaque(clock, account: 'b'), stillValid: () => valid));
            if (cancellation != Cancellation.beforeStart) await barrier.entered.future;
            valid = false;
            barrier.release.complete();
            await previous;
            expect(await installing, compensation == Compensation.success ? isNull : isA<NetworkException>());
            world.assertOwnership(original, {'family-a', 'family-b'});
            original.dispose();
            final recovered = SecureSessionStore(prefs, MemoryVault()..value = vault.value);
            await recovered.initialize();
            final restarted = makeContainer(recovered);
            addTearDown(restarted.dispose);
            final next = restarted.read(sessionProvider.notifier);
            if (compensation != Compensation.success) {
              expect(next.restorationError, isA<SessionRevocationException>());
            }
            final result = await resultOf(next.logout(everywhere: everywhere));
            expect(result, compensation == Compensation.keepsFailing ? isA<NetworkException>() : isNull);
            expect(world.validAccess('access-root-b'), compensation == Compensation.keepsFailing);
            expect(world.validRefresh('refresh-root-b'), compensation == Compensation.keepsFailing);
            expect(world.validAccess('access-root-other'), true);
            expect(world.validRefresh('refresh-root-other'), true);
            expect(recovered.loadSession(), isNull);
            expect(restarted.read(sessionProvider), isNull);
            expect(
              restarted.read(sessionNoticeProvider),
              compensation == Compensation.keepsFailing ? isA<SessionRevocationException>() : isNull,
            );
            world.assertOwnership(restarted, {'family-a', 'family-b'});
          },
        );
      }
    }
  }
  for (final preceding in Transition.values) {
    for (final cancellation in Cancellation.values) {
      for (final compensation in Compensation.values) {
        for (final following in Transition.values) {
          test(
            'cancellation matrix ${preceding.name}/${cancellation.name}/${compensation.name} -> ${following.name}',
            () async {
              final clock = FakeClock();
              final barrier = TransitionBarrier();
              final world = MatrixWorld(preceding, Outcome.success, TransitionBarrier());
              world.families.add('family-b-other');
              world.issued['access-b-other'] = 'family-b-other';
              world.refreshFamilies['refresh-b-other'] = 'family-b-other';
              final store = CancellationStore(
                world,
                barrier,
                session: opaque(clock, expired: preceding == Transition.restore),
              );
              var failures = switch (compensation) {
                Compensation.success => 0,
                Compensation.failsOnce => 1,
                Compensation.keepsFailing => 100,
              };
              final container = ProviderContainer(
                overrides: [
                  clockProvider.overrideWithValue(clock),
                  sessionStoreProvider.overrideWithValue(store),
                  apiFactoryProvider.overrideWithValue(
                    (baseUrl, {accessToken, mode = ConnectionMode.selfHosted}) => CancellationApi(
                      world,
                      () {
                        if (failures == 0) return false;
                        failures--;
                        return true;
                      },
                      baseUrl: baseUrl,
                      accessToken: accessToken,
                      mode: mode,
                    ),
                  ),
                ],
              );
              addTearDown(container.dispose);
              final controller = container.read(sessionProvider.notifier);
              if (cancellation == Cancellation.beforeStart) {
                container.read(sessionResourcesProvider).register(barrier.pause);
              }
              final previous = resultOf(runTransition(controller, preceding, opaque(clock)));
              if (cancellation == Cancellation.beforeStart) {
                await barrier.entered.future;
              } else {
                expect(await previous, isNull);
                if (cancellation == Cancellation.drain) {
                  container.read(sessionResourcesProvider).register(barrier.pause);
                } else {
                  store.pause = true;
                }
              }
              var valid = true;
              final connecting = resultOf(controller.connect(opaque(clock, account: 'b'), stillValid: () => valid));
              // 此断言发生在 connect 返回后、任何入队命令开始前。
              expect(
                controller.pendingRevocations.any(
                  (session) => session.accountCredentials!.response.sessionId == 'family-b',
                ),
                true,
              );
              if (cancellation != Cancellation.beforeStart) await barrier.entered.future;
              valid = false;
              final next = resultOf(runTransition(controller, following, opaque(clock, account: 'c')));
              barrier.release.complete();
              expect(await previous, isNull);
              expect(await connecting, compensation == Compensation.success ? isNull : isA<NetworkException>());
              final hasCurrent = cancellation == Cancellation.beforeStart && !isLogout(preceding);
              final error = await next;
              expect(
                error,
                following == Transition.select && !hasCurrent
                    ? isA<StateError>()
                    : isLogout(following) && compensation == Compensation.keepsFailing
                    ? isA<NetworkException>()
                    : following == Transition.logoutEverywhere &&
                          isLogout(preceding) &&
                          compensation == Compensation.success
                    ? isA<SessionRevocationException>()
                    : isNull,
              );
              final bValid =
                  compensation == Compensation.keepsFailing ||
                  (compensation == Compensation.failsOnce && !isLogout(following));
              expect(world.validAccess('access-root-b'), bValid);
              expect(world.validRefresh('refresh-root-b'), bValid);
              expect(
                world.families.contains('family-b-other'),
                !(isLogout(following) &&
                    following == Transition.logoutEverywhere &&
                    compensation == Compensation.failsOnce),
              );
              expect(world.validAccess('access-root-other'), true);
              expect(world.validRefresh('refresh-root-other'), true);
              expect(world.rotations.toSet(), hasLength(world.rotations.length));
              if (bValid) {
                expect(
                  controller.pendingRevocations.any(
                    (session) => session.accountCredentials!.response.sessionId == 'family-b',
                  ),
                  true,
                );
                expect(container.read(sessionNoticeProvider), isA<SessionRevocationException>());
              }
              if (isLogout(following)) {
                expect(container.read(sessionProvider), isNull);
                expect(store.session, isNull);
                expect(
                  world.calls.where((call) => call.$1 == 'Bearer access-root-b'),
                  hasLength(compensation == Compensation.success ? 1 : 2),
                );
              }
              world.assertOwnership(container, {
                'family-a',
                'family-b',
                if (following == Transition.connect) 'family-c',
              });
            },
          );
        }
      }
    }
  }
}

class PendingFaultStore extends MemorySessionStore {
  bool fail = true;
  @override
  Future<void> savePendingRevocations(List<Session> sessions) async {
    if (fail) throw StateError('Secure storage unavailable');
    await super.savePendingRevocations(sessions);
  }
}

class CancellationSecureStore extends SecureSessionStore {
  CancellationSecureStore(super.prefs, super.vault, this.barrier);
  final TransitionBarrier barrier;
  bool pause = false;
  @override
  Future<void> saveSession(Session session) async {
    if (pause && session.accountCredentials!.response.sessionId == 'family-b') {
      pause = false;
      await barrier.pause();
    }
    await super.saveSession(session);
  }
}

class CancellationStore extends MatrixStore {
  CancellationStore(super.world, this.barrier, {super.session});
  final TransitionBarrier barrier;
  bool pause = false;
  @override
  Future<void> saveSession(Session session) async {
    if (pause && session.accountCredentials!.response.sessionId == 'family-b') {
      pause = false;
      await barrier.pause();
    }
    await super.saveSession(session);
  }
}

class CancellationApi extends MatrixApi {
  CancellationApi(super.world, this.fail, {required super.baseUrl, super.accessToken, super.mode});
  final bool Function() fail;
  @override
  Future<void> revokeSession({bool everywhere = false}) async {
    if (bearer == 'access-root-b' && fail()) {
      world.calls.add((authHeaders['Authorization'], everywhere));
      throw const NetworkException('Compensation unavailable');
    }
    await super.revokeSession(everywhere: everywhere);
    if (everywhere && bearer == 'access-root-b') world.families.remove('family-b-other');
  }
}
