import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/presentation/connect/connect_controller.dart';
import 'package:memoswish/presentation/providers.dart';

import '../support/fakes.dart';
import '../support/session_fakes.dart';

void main() {
  for (final transition in ['connect', 'choose']) {
    for (final stage in ['queued', 'drain', 'save']) {
      for (final everywhere in [false, true]) {
        for (final offline in [false, true]) {
          test('$transition/$stage logout everywhere=$everywhere offline=$offline retains owner', () async {
            final clock = FakeClock();
            final initial = opaque(clock, workspace: true);
            final target = transition == 'connect' ? opaque(clock, account: 'b') : initial;
            final barrier = TransitionBarrier();
            final store = TransitionStore(barrier, session: initial)..pause = stage == 'save';
            final network = SessionNetwork();
            final container = sessionContainer(clock, store, network);
            addTearDown(container.dispose);
            final controller = container.read(sessionProvider.notifier);
            if (stage == 'drain') container.read(sessionResourcesProvider).register(barrier.pause);
            final changing = transition == 'connect' ? controller.connect(target) : controller.chooseWorkspace();
            if (stage != 'queued') await barrier.entered.future;
            if (offline) network.revocationError = const NetworkException('Offline');
            final logout = controller.logout(everywhere: everywhere);
            final observed = offline ? expectLater(logout, throwsA(isA<NetworkException>())) : logout;
            barrier.release.complete();
            await Future.wait([changing, observed]);
            expect(network.revocations, [
              ('Bearer ${target.accountCredentials!.response.accessToken}', everywhere),
              if (transition == 'connect') ('Bearer access-root-a', everywhere),
            ]);
            expect(container.read(sessionProvider), isNull);
            expect(container.read(accountScopeProvider), isNull);
            expect(store.session, isNull);
            expect(container.read(sessionNoticeProvider), offline ? isA<SessionRevocationException>() : isNull);
          });
        }
      }
    }
  }
  for (final everywhere in [false, true]) {
    test('logout before restore starts retains saved owner everywhere=$everywhere', () async {
      final clock = FakeClock();
      final store = MemorySessionStore(session: opaque(clock, expired: true));
      final network = SessionNetwork()..rotate = (_) async => credential('renewed');
      final container = sessionContainer(clock, store, network);
      addTearDown(container.dispose);
      final controller = container.read(sessionProvider.notifier);
      expect(container.read(sessionProvider), isNull);
      await controller.logout(everywhere: everywhere);
      await controller.restore();
      expect(network.rotations, ['refresh-root-a']);
      expect(network.revocations, [('Bearer access-renewed', everywhere)]);
      expect(container.read(sessionProvider), isNull);
      expect(store.session, isNull);
    });
  }
  for (final offline in [false, true]) {
    test('login hands cancellation and logout cleanup to one owner offline=$offline', () async {
      final clock = FakeClock();
      final barrier = TransitionBarrier();
      final store = TransitionStore(barrier)..pause = true;
      final network = SessionNetwork();
      final container = sessionContainer(clock, store, network);
      addTearDown(container.dispose);
      final connect = container.read(connectControllerProvider.notifier);
      await connect.probe('https://learn.example');
      final login = connect.login('synthetic@example.invalid', 'synthetic-password');
      await barrier.entered.future;
      if (offline) network.revocationError = const NetworkException('Offline');
      final logout = container.read(sessionProvider.notifier).logout(everywhere: true);
      final observed = offline ? expectLater(logout, throwsA(isA<NetworkException>())) : logout;
      barrier.release.complete();
      await Future.wait([login, observed]);
      expect(network.revocations, [('Bearer access-login', true)]);
      expect(store.session, isNull);
      expect(container.read(sessionProvider), isNull);
      expect(container.read(sessionNoticeProvider), offline ? isA<SessionRevocationException>() : isNull);
    });
  }
  test('cancelled login after handoff revokes once and cannot install', () async {
    final clock = FakeClock();
    final barrier = TransitionBarrier();
    final store = TransitionStore(barrier)..pause = true;
    final network = SessionNetwork();
    final container = sessionContainer(clock, store, network);
    addTearDown(container.dispose);
    final connect = container.read(connectControllerProvider.notifier);
    await connect.probe('https://learn.example');
    final login = connect.login('synthetic@example.invalid', 'synthetic-password');
    await barrier.entered.future;
    connect.cancelLogin();
    barrier.release.complete();
    await login;
    expect(network.revocations, [('Bearer access-login', false)]);
    expect(store.session, isNull);
    expect(container.read(sessionProvider), isNull);
  });
  test('disposed installation still owns credential cleanup through captured ports', () async {
    final clock = FakeClock();
    final barrier = TransitionBarrier();
    final store = TransitionStore(barrier)..pause = true;
    final network = SessionNetwork();
    final container = sessionContainer(clock, store, network);
    final connecting = container.read(sessionProvider.notifier).connect(opaque(clock));
    await barrier.entered.future;
    container.dispose();
    barrier.release.complete();
    await connecting;
    expect(network.revocations, [('Bearer access-root-a', false)]);
    expect(store.session, isNull);
  });
  test('disposed command owner cleans both active and queued credential handoffs', () async {
    final clock = FakeClock();
    final barrier = TransitionBarrier();
    final store = TransitionStore(barrier)..pause = true;
    final network = SessionNetwork();
    final container = sessionContainer(clock, store, network);
    final controller = container.read(sessionProvider.notifier);
    final active = controller.connect(opaque(clock));
    await barrier.entered.future;
    final queued = controller.connect(opaque(clock, account: 'b'));
    container.dispose();
    barrier.release.complete();
    await Future.wait([active, queued]);
    expect(network.revocations, [('Bearer access-root-a', false), ('Bearer access-root-b', false)]);
    expect(store.session, isNull);
  });
  test('choose renews expired root before installing account-only credentials', () async {
    final clock = FakeClock();
    final initial = opaque(clock, workspace: true).withCredentials(
      root: SessionCredential.issue(credential('root-a'), clock.nowUtc().subtract(const Duration(seconds: 50))),
    );
    final store = MemorySessionStore(session: initial);
    final network = SessionNetwork();
    network.rotate = (token) async => credential('renewed', tenant: token.contains('workspace') ? 'one' : null);
    final container = sessionContainer(clock, store, network);
    addTearDown(container.dispose);
    final controller = container.read(sessionProvider.notifier);
    clock.advance(const Duration(seconds: 11));
    await controller.chooseWorkspace();
    expect(container.read(sessionProvider)!.isAccountOnly, true);
    expect(container.read(sessionProvider)!.accountCredentials!.expired(clock.nowUtc()), false);
    await controller.logout(everywhere: true);
    expect(network.revocations, [('Bearer access-renewed', true)]);
  });
  for (final first in [Transition.refresh, Transition.select]) {
    test('${first.name} A -> connect B -> logout B does not transfer A into B owner', () async {
      final clock = FakeClock();
      final barrier = TransitionBarrier();
      final store = MemorySessionStore(session: opaque(clock));
      final network = SessionNetwork();
      network.rotate = (_) async {
        await barrier.pause();
        return credential('late-a');
      };
      network.select = (_) async {
        await barrier.pause();
        return credential('late-a', tenant: 'one');
      };
      final container = sessionContainer(clock, store, network);
      addTearDown(container.dispose);
      final controller = container.read(sessionProvider.notifier);
      final old = runTransition(controller, first, opaque(clock));
      await barrier.entered.future;
      final connect = controller.connect(opaque(clock, account: 'b'));
      final logout = controller.logout(everywhere: true);
      barrier.release.complete();
      await Future.wait([old, connect, logout]);
      expect(network.revocations, [
        ('Bearer access-root-b', true),
        (first == Transition.refresh ? 'Bearer access-late-a' : 'Bearer access-root-a', true),
      ]);
      expect(store.session, isNull);
      expect(container.read(sessionProvider), isNull);
      expect(container.read(sessionNoticeProvider), isNull);
    });
  }
  test('logout A -> connect B -> logout B has one requested revocation per owner', () async {
    final clock = FakeClock();
    final barrier = TransitionBarrier();
    final store = MemorySessionStore(session: opaque(clock));
    final network = SessionNetwork();
    final container = ProviderContainer(
      overrides: [
        clockProvider.overrideWithValue(clock),
        sessionStoreProvider.overrideWithValue(store),
        apiFactoryProvider.overrideWithValue(
          (baseUrl, {accessToken, mode = ConnectionMode.selfHosted}) =>
              PairApi(network, barrier, baseUrl: baseUrl, accessToken: accessToken, mode: mode),
        ),
      ],
    );
    addTearDown(container.dispose);
    final controller = container.read(sessionProvider.notifier);
    final first = controller.logout();
    await barrier.entered.future;
    final connect = controller.connect(opaque(clock, account: 'b'));
    final second = controller.logout(everywhere: true);
    barrier.release.complete();
    await Future.wait([first, connect, second]);
    expect(network.revocations, [('Bearer access-root-a', false), ('Bearer access-root-b', true)]);
    expect(store.session, isNull);
    expect(container.read(sessionProvider), isNull);
  });
  for (final transition in [Transition.refresh, Transition.select]) {
    test('queued connect completes B before ${transition.name} can use visible A', () async {
      final clock = FakeClock();
      final store = MemorySessionStore(session: opaque(clock));
      final network = SessionNetwork();
      network.rotate = (_) async => credential('renewed-b', account: 'b');
      network.select = (tenant) async => credential('workspace-b', account: 'b', tenant: tenant);
      final container = sessionContainer(clock, store, network);
      addTearDown(container.dispose);
      final controller = container.read(sessionProvider.notifier);
      final connecting = controller.connect(opaque(clock, account: 'b'));
      final stale = runTransition(controller, transition, opaque(clock));
      final logout = controller.logout(everywhere: true);
      await Future.wait([connecting, stale, logout]);
      expect(network.rotations, transition == Transition.refresh ? ['refresh-root-b'] : isEmpty);
      expect(network.revocations, [
        (transition == Transition.refresh ? 'Bearer access-renewed-b' : 'Bearer access-root-b', true),
        ('Bearer access-root-a', true),
      ]);
      expect(store.session, isNull);
      expect(container.read(sessionProvider), isNull);
    });
  }
  for (final first in Transition.values) {
    for (final second in Transition.values) {
      for (final stage in ['queued', 'drain', 'save']) {
        test('command pair ${first.name} -> ${second.name} at $stage', () async {
          final clock = FakeClock();
          final initial = opaque(clock, workspace: true, expired: first == Transition.restore);
          final barrier = TransitionBarrier();
          final store = TransitionStore(barrier, session: initial)..pause = stage == 'save' && !isLogout(first);
          final network = SessionNetwork();
          network.rotate = (token) async {
            final account = token.contains('-b') ? 'b' : 'a';
            return credential(
              '${token.contains('workspace') ? 'workspace' : 'root'}-renewed-${network.rotations.length}-$account',
              account: account,
              tenant: token.contains('workspace') ? 'one' : null,
            );
          };
          var selections = 0;
          network.select = (tenant) async {
            selections++;
            return credential(
              'workspace-selected',
              account: store.session!.accountCredentials!.response.account.userId,
              tenant: tenant,
            );
          };
          final container = ProviderContainer(
            overrides: [
              clockProvider.overrideWithValue(clock),
              sessionStoreProvider.overrideWithValue(store),
              apiFactoryProvider.overrideWithValue(
                (baseUrl, {accessToken, mode = ConnectionMode.selfHosted}) => PairApi(
                  network,
                  isLogout(first) && stage == 'save' ? barrier : null,
                  baseUrl: baseUrl,
                  accessToken: accessToken,
                  mode: mode,
                ),
              ),
            ],
          );
          addTearDown(container.dispose);
          final controller = container.read(sessionProvider.notifier);
          if (stage == 'drain') container.read(sessionResourcesProvider).register(barrier.pause);
          final firstTask = runTransition(controller, first, opaque(clock, account: 'b'));
          if (stage != 'queued') {
            await barrier.entered.future;
            expect(container.read(sessionProvider), isNull);
          }
          final before = (network.rotations.length, network.revocations.length, store.session);
          var secondCompleted = false;
          final secondTask = runTransition(controller, second, opaque(clock, account: 'c'));
          expect(identical(firstTask, secondTask), false);
          final missingSelection = isLogout(first) && second == Transition.select;
          final unconfirmed = isLogout(first) && second == Transition.logoutEverywhere;
          final secondObserved =
              (missingSelection
                      ? expectLater(secondTask, throwsStateError)
                      : unconfirmed
                      ? expectLater(secondTask, throwsA(isA<SessionRevocationException>()))
                      : secondTask)
                  .whenComplete(() => secondCompleted = true);
          if (stage != 'queued') {
            await Future<void>.delayed(Duration.zero);
            expect(secondCompleted, false);
            expect((network.rotations.length, network.revocations.length, store.session), before);
          }
          barrier.release.complete();
          await Future.wait([firstTask, secondObserved]);
          final session = container.read(sessionProvider);
          if (second == Transition.connect) {
            expect(session!.accountCredentials!.response.account.userId, 'c');
            expect(session.isAccountOnly, true);
          } else if (isLogout(first) || isLogout(second)) {
            expect(session, isNull);
          } else {
            expect(session!.accountCredentials!.response.account.userId, first == Transition.connect ? 'b' : 'a');
            final accountOnly =
                second == Transition.choose ||
                (second != Transition.select && (first == Transition.connect || first == Transition.choose));
            expect(session.isAccountOnly, accountOnly);
          }
          expect(store.session, same(session));
          expect(
            network.revocations,
            hasLength(
              first == Transition.connect && isLogout(second)
                  ? 2
                  : isLogout(first) || isLogout(second)
                  ? 1
                  : 0,
            ),
          );
          if (network.revocations.isNotEmpty) {
            expect(network.revocations.first.$2, (isLogout(first) ? first : second) == Transition.logoutEverywhere);
            expect(
              network.revocations.first.$1,
              contains(
                first == Transition.connect
                    ? 'root-b'
                    : first == Transition.restore
                    ? 'renewed-'
                    : 'root-a',
              ),
            );
          }
          final pending =
              !isLogout(second) && (first == Transition.connect || (second == Transition.connect && !isLogout(first)));
          expect(
            container.read(sessionNoticeProvider),
            unconfirmed || pending ? isA<SessionRevocationException>() : isNull,
          );
          final firstRotations = first == Transition.restore
              ? 2
              : first == Transition.refresh
              ? 1
              : 0;
          final secondRotations = second == Transition.refresh && !isLogout(first) ? 1 : 0;
          expect(network.rotations, hasLength(firstRotations + secondRotations));
          // 远端族仅在成功撤销时退出集合，切换与取消本身不能释放所有权。
          final validFamilies = {
            'family-a',
            if (first == Transition.connect) 'family-b',
            if (second == Transition.connect) 'family-c',
          };
          for (final revocation in network.revocations) {
            validFamilies.remove('family-${revocation.$1!.substring(revocation.$1!.length - 1)}');
          }
          final represented = {
            if (session != null) session.accountCredentials!.response.sessionId,
            ...controller.pendingRevocations.map((pending) => pending.accountCredentials!.response.sessionId),
          };
          final durable = {
            if (session != null) session.accountCredentials!.response.sessionId,
            ...store.pendingRevocations.map((pending) => pending.accountCredentials!.response.sessionId),
          };
          expect(represented, containsAll(validFamilies));
          expect(durable, containsAll(validFamilies));
          expect(
            selections,
            (first == Transition.select ? 1 : 0) + (second == Transition.select && !isLogout(first) ? 1 : 0),
          );
          expect(network.rotations.toSet(), hasLength(network.rotations.length));
        });
      }
    }
  }
}

enum Transition { connect, choose, restore, refresh, select, logoutCurrent, logoutEverywhere }

bool isLogout(Transition transition) =>
    transition == Transition.logoutCurrent || transition == Transition.logoutEverywhere;

Future<void> runTransition(SessionController controller, Transition transition, Session target) => switch (transition) {
  Transition.connect => controller.connect(target),
  Transition.choose => controller.chooseWorkspace(),
  Transition.restore => controller.restore(),
  Transition.refresh => controller.refreshSession(),
  Transition.select => controller.selectWorkspace('one'),
  Transition.logoutCurrent => controller.logout(),
  Transition.logoutEverywhere => controller.logout(everywhere: true),
};

class PairApi extends SessionApi {
  PairApi(super.network, this.barrier, {required super.baseUrl, super.accessToken, super.mode});
  final TransitionBarrier? barrier;
  @override
  Future<void> revokeSession({bool everywhere = false}) async {
    await barrier?.pause();
    await super.revokeSession(everywhere: everywhere);
  }
}

ProviderContainer sessionContainer(FakeClock clock, SessionStore store, SessionNetwork network) => ProviderContainer(
  overrides: [
    clockProvider.overrideWithValue(clock),
    sessionStoreProvider.overrideWithValue(store),
    apiFactoryProvider.overrideWithValue(
      (baseUrl, {accessToken, mode = ConnectionMode.selfHosted}) =>
          SessionApi(network, baseUrl: baseUrl, accessToken: accessToken, mode: mode),
    ),
  ],
);

class TransitionBarrier {
  final entered = Completer<void>();
  final release = Completer<void>();
  Future<void> pause() {
    if (!entered.isCompleted) entered.complete();
    return release.future;
  }
}

class TransitionStore extends MemorySessionStore {
  TransitionStore(this.barrier, {super.session});
  final TransitionBarrier barrier;
  bool pause = false;
  @override
  Future<void> saveSession(Session session) async {
    if (pause && !session.rotationPending) await barrier.pause();
    await super.saveSession(session);
  }
}
