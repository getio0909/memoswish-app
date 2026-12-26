import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/presentation/providers.dart';

import '../support/fakes.dart';
import '../support/session_fakes.dart';
import 'session_transition_test.dart' show Transition, TransitionBarrier, isLogout, runTransition;

enum Outcome { success, network, drain, persistence }

// 首命令的终态表独立于控制器；第二命令只根据执行时实际可用的身份决策。
enum AfterFirst { installed, retainedHidden, uncertainHidden, released, unchanged }

AfterFirst aftermath(Transition first, Outcome outcome) => switch ((first, outcome)) {
  (Transition.logoutCurrent || Transition.logoutEverywhere, Outcome.success || Outcome.persistence) =>
    AfterFirst.released,
  (Transition.logoutCurrent || Transition.logoutEverywhere, _) => AfterFirst.retainedHidden,
  (Transition.connect, Outcome.network) => AfterFirst.retainedHidden,
  (Transition.connect || Transition.choose, Outcome.drain || Outcome.persistence) => AfterFirst.released,
  (Transition.restore || Transition.refresh || Transition.choose, Outcome.network) => AfterFirst.uncertainHidden,
  (Transition.select, Outcome.network) => AfterFirst.unchanged,
  (_, Outcome.drain || Outcome.persistence) => AfterFirst.retainedHidden,
  (_, Outcome.success) => AfterFirst.installed,
};

Future<Object?> resultOf(Future<void> command) async {
  try {
    await command;
    return null;
  } catch (error) {
    return error;
  }
}

void main() {
  for (final firstEverywhere in [false, true]) {
    for (final secondEverywhere in [false, true]) {
      for (final failure in [Outcome.network, Outcome.drain]) {
        test('repeated logout failure $firstEverywhere/${failure.name} -> $secondEverywhere stays visible', () async {
          final clock = FakeClock();
          final store = MemorySessionStore(session: opaque(clock));
          final barrier = TransitionBarrier();
          final network = SessionNetwork()..revocationError = const NetworkException('Offline');
          final container = ProviderContainer(
            overrides: [
              clockProvider.overrideWithValue(clock),
              sessionStoreProvider.overrideWithValue(store),
              apiFactoryProvider.overrideWithValue(
                (baseUrl, {accessToken, mode = ConnectionMode.selfHosted}) =>
                    SessionApi(network, baseUrl: baseUrl, accessToken: accessToken, mode: mode),
              ),
            ],
          );
          addTearDown(container.dispose);
          container.read(sessionResourcesProvider).register(() async {
            await barrier.pause();
            if (failure == Outcome.drain) throw StateError('Drain failed');
          });
          final controller = container.read(sessionProvider.notifier);
          final first = resultOf(controller.logout(everywhere: firstEverywhere));
          await barrier.entered.future;
          final second = resultOf(controller.logout(everywhere: secondEverywhere));
          barrier.release.complete();
          final error = failure == Outcome.network ? isA<NetworkException>() : isA<StateError>();
          expect(await first, error);
          expect(await second, error);
          expect(
            network.revocations,
            failure == Outcome.drain
                ? isEmpty
                : [('Bearer access-root-a', firstEverywhere), ('Bearer access-root-a', secondEverywhere)],
          );
          expect(store.session, isNull);
          expect(container.read(sessionProvider), isNull);
          expect(container.read(sessionNoticeProvider), isA<SessionRevocationException>());
          expect(controller.pendingRevocations.single.toJson(), store.pendingRevocations.single.toJson());
          expect(controller.pendingRevocations.single.accountCredentials!.response.sessionId, 'family-a');
        });
      }
    }
  }
  for (final first in Transition.values) {
    for (final outcome in Outcome.values) {
      for (final second in Transition.values) {
        test('failure matrix ${first.name}/${outcome.name} -> ${second.name}', () async {
          final clock = FakeClock();
          final initial = opaque(clock, expired: first == Transition.restore);
          final barrier = TransitionBarrier();
          final world = MatrixWorld(first, outcome, barrier);
          final store = MatrixStore(world, session: initial);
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
          // choose 的普通路径无网络；让根在命令开始前到期以验证它的续签失败。
          if (first == Transition.choose && outcome == Outcome.network) {
            clock.advance(const Duration(seconds: 61));
          }
          var drainOnce = true;
          container.read(sessionResourcesProvider).register(() async {
            if (world.firstRunning && drainOnce) {
              drainOnce = false;
              if (outcome == Outcome.success || outcome == Outcome.drain) {
                await barrier.pause();
                if (outcome == Outcome.drain) throw StateError('Drain failed');
              }
            }
          });
          final target = opaque(clock, account: 'b');
          // connect 无正常网络步骤；安装取消后的补偿撤销仍是它拥有的远端操作。
          final firstTask = first == Transition.connect && outcome == Outcome.network
              ? controller.connect(target, stillValid: () => !world.cancelInstallation)
              : runTransition(controller, first, target);
          final firstResult = resultOf(firstTask);
          await barrier.entered.future;
          var secondCompleted = false;
          final secondTask = runTransition(controller, second, opaque(clock, account: 'c'));
          final secondResult = resultOf(secondTask).then((value) {
            secondCompleted = true;
            return value;
          });
          expect(identical(firstTask, secondTask), false);
          final paused = (world.calls.toList(), world.families.toSet(), store.session?.toJson());
          await Future<void>.delayed(Duration.zero);
          expect(secondCompleted, false);
          expect(world.calls, paused.$1);
          expect(world.families, paused.$2);
          expect(store.session?.toJson(), paused.$3);
          barrier.release.complete();
          final firstError = await firstResult;
          // 第二命令的故障注入不继承首命令；两个调用分别观察自己的结果。
          final secondError = await secondResult;
          expect(firstError, switch (outcome) {
            Outcome.success => isNull,
            Outcome.network => isA<NetworkException>(),
            Outcome.drain => isA<StateError>(),
            Outcome.persistence => isA<SessionStorageException>(),
          });

          final after = aftermath(first, outcome);
          final account = first == Transition.connect ? 'b' : 'a';
          final released = after == AfterFirst.released;
          final hidden = after == AfterFirst.retainedHidden || after == AfterFirst.uncertainHidden || released;
          final uncertain = after == AfterFirst.uncertainHidden;
          final secondMissingSelection = second == Transition.select && hidden;
          final secondUnconfirmed =
              isLogout(second) &&
              (uncertain || (released && first != Transition.connect && second == Transition.logoutEverywhere));
          expect(
            secondError,
            secondMissingSelection
                ? isA<StateError>()
                : secondUnconfirmed
                ? isA<SessionRevocationException>()
                : isNull,
          );

          final expectedCalls = <(String?, bool)>[];
          final expectedFamilies = {'family-a', 'family-a-other', 'family-b', 'family-c', 'family-other'};
          void revoked(String who, bool everywhere) {
            expectedFamilies.remove('family-$who');
            if (everywhere && who == 'a') expectedFamilies.remove('family-a-other');
          }

          final firstRotated =
              (first == Transition.restore || first == Transition.refresh) &&
              (outcome == Outcome.success || outcome == Outcome.persistence);
          final rootLabel = firstRotated ? 'root-rotated-1-a' : 'root-$account';
          if (isLogout(first) && outcome != Outcome.drain) {
            expectedCalls.add(('Bearer access-root-a', first == Transition.logoutEverywhere));
            if (outcome != Outcome.network) revoked('a', first == Transition.logoutEverywhere);
          }
          if ((first == Transition.connect || first == Transition.choose) && outcome != Outcome.success) {
            if (!(first == Transition.choose && outcome == Outcome.network)) {
              expectedCalls.add(('Bearer access-root-$account', false));
              if (outcome != Outcome.network) revoked(account, false);
            }
          }
          // restore 在排空失败时还未消费已过期根；后续注销可安全旋转一次再撤销。
          final logoutRenews = first == Transition.restore && outcome == Outcome.drain && isLogout(second);
          if (isLogout(second) && !released && !uncertain) {
            expectedCalls.add((
              'Bearer access-${logoutRenews ? 'root-rotated-1-a' : rootLabel}',
              second == Transition.logoutEverywhere,
            ));
            revoked(account, second == Transition.logoutEverywhere);
          }
          if (first == Transition.connect && isLogout(second)) {
            expectedCalls.add(('Bearer access-root-a', second == Transition.logoutEverywhere));
            revoked('a', second == Transition.logoutEverywhere);
          }
          expect(world.calls, expectedCalls);
          expect(world.families, expectedFamilies);
          // 每个存活族的根及工作区 access/refresh 必须同时遵守撤销域。
          for (final entry in world.issued.entries) {
            expect(
              world.validAccess(entry.key),
              expectedFamilies.contains(entry.value) && !world.consumedAccess.contains(entry.key),
            );
          }
          for (final entry in world.refreshFamilies.entries) {
            expect(
              world.validRefresh(entry.key),
              expectedFamilies.contains(entry.value) && !world.consumedRefresh.contains(entry.key),
            );
          }
          expect(world.rotations.toSet(), hasLength(world.rotations.length));
          final secondRotates = second == Transition.refresh && !hidden;
          final firstAttemptsRotation =
              first == Transition.restore ||
              first == Transition.refresh ||
              (first == Transition.choose && outcome == Outcome.network);
          expect(
            world.rotations,
            hasLength(
              (firstAttemptsRotation && outcome != Outcome.drain ? 1 : 0) + (secondRotates || logoutRenews ? 1 : 0),
            ),
          );

          Session? expected;
          if (second == Transition.connect) {
            expected = opaque(clock, account: 'c');
          } else if (!hidden && !isLogout(second)) {
            expected = first == Transition.connect ? target : initial;
            if (firstRotated) {
              expected = expected.withCredentials(
                root: SessionCredential.issue(credential('root-rotated-1-a'), clock.nowUtc()),
              );
            }
            if (first == Transition.select && outcome == Outcome.success) {
              expected = expected.withCredentials(
                workspace: SessionCredential.issue(credential('selected-a', tenant: 'one'), clock.nowUtc()),
              );
            }
            if (second == Transition.choose) expected = expected.withCredentials(accountOnly: true);
            if (second == Transition.select) {
              expected = expected.withCredentials(
                workspace: SessionCredential.issue(
                  credential('selected-$account', account: account, tenant: 'one'),
                  clock.nowUtc(),
                ),
              );
            }
            if (second == Transition.refresh) {
              final response = expected.isAccountOnly
                  ? credential('root-rotated-${world.rotations.length}-$account', account: account)
                  : credential('workspace-rotated-${world.rotations.length}-$account', account: account, tenant: 'one');
              final next = SessionCredential.issue(response, clock.nowUtc());
              expected = expected.isAccountOnly
                  ? expected.withCredentials(root: next)
                  : expected.withCredentials(workspace: next);
            }
          }
          expect(container.read(sessionProvider)?.toJson(), expected?.toJson());
          final stalePersisted =
              isLogout(first) && outcome == Outcome.persistence && second != Transition.connect && !isLogout(second);
          expect(store.session?.toJson(), (stalePersisted ? initial : expected)?.toJson());
          final clearedNotice =
              second == Transition.connect ||
              (isLogout(second) && !secondUnconfirmed) ||
              (!hidden && (second == Transition.choose || second == Transition.refresh));
          final pendingFamilies = expectedFamilies.intersection({
            'family-a',
            if (first == Transition.connect) 'family-b',
            if (second == Transition.connect) 'family-c',
          })..remove(expected?.accountCredentials?.response.sessionId);
          final notice = container.read(sessionNoticeProvider);
          expect(
            notice,
            (clearedNotice || outcome == Outcome.success) && pendingFamilies.isNotEmpty
                ? isA<SessionRevocationException>()
                : clearedNotice ||
                      (outcome == Outcome.success && !secondUnconfirmed) ||
                      (first == Transition.select && outcome == Outcome.network && !secondUnconfirmed)
                ? isNull
                : secondUnconfirmed ||
                      (isLogout(first) && outcome != Outcome.persistence) ||
                      (first == Transition.connect && outcome == Outcome.network)
                ? isA<SessionRevocationException>()
                : first == Transition.restore ||
                      first == Transition.refresh ||
                      (first == Transition.choose && outcome == Outcome.network)
                ? isA<ReauthenticationException>()
                : isA<SessionStorageException>(),
          );
          world.assertOwnership(container, {
            'family-a',
            if (first == Transition.connect) 'family-b',
            if (second == Transition.connect) 'family-c',
          });
        });
      }
    }
  }
}

class MatrixWorld {
  MatrixWorld(this.first, this.outcome, this.barrier) {
    for (final account in ['a', 'b', 'c', 'other']) {
      issue(credential('root-$account', account: account));
      issue(credential('workspace-$account', account: account, tenant: 'one'));
    }
    families.add('family-a-other');
    issued['access-other-device-a'] = 'family-a-other';
    refreshFamilies['refresh-other-device-a'] = 'family-a-other';
  }
  final Transition first;
  final Outcome outcome;
  final TransitionBarrier barrier;
  bool firstRunning = true;
  bool cancelInstallation = false;
  bool faultUsed = false;
  final families = <String>{};
  final issued = <String, String>{};
  final refreshFamilies = <String, String>{};
  final consumedAccess = <String>{};
  final consumedRefresh = <String>{};
  final calls = <(String?, bool)>[];
  final rotations = <String>[];

  // 旁观族从未交给控制器；逐一核对它接管过的每枚有效 access 和 refresh。
  void assertOwnership(ProviderContainer container, Set<String> handedOffFamilies) {
    final controller = container.read(sessionProvider.notifier);
    final current = container.read(sessionProvider)?.accountCredentials?.response.sessionId;
    final pending = controller.pendingRevocations
        .map((session) => session.accountCredentials!.response.sessionId)
        .toSet();
    final durable = container
        .read(sessionStoreProvider)
        .loadPendingRevocations()
        .map((session) => session.accountCredentials!.response.sessionId)
        .toSet();
    for (final tokens in [issued, refreshFamilies]) {
      for (final entry in tokens.entries) {
        final valid = identical(tokens, issued) ? validAccess(entry.key) : validRefresh(entry.key);
        if (valid && handedOffFamilies.contains(entry.value)) {
          expect(
            entry.value == current || pending.contains(entry.value),
            true,
            reason: 'Every remotely valid handed-off credential must be current or pending',
          );
          expect(
            entry.value == current || durable.contains(entry.value),
            true,
            reason: 'Hidden credential ownership must survive restart',
          );
        }
      }
    }
  }

  void issue(SessionResponse response) {
    families.add(response.sessionId);
    issued[response.accessToken] = response.sessionId;
    refreshFamilies[response.refreshToken] = response.sessionId;
  }

  bool validAccess(String token) => families.contains(issued[token]) && !consumedAccess.contains(token);
  bool validRefresh(String token) => families.contains(refreshFamilies[token]) && !consumedRefresh.contains(token);

  Future<void> networkFault() async {
    if (outcome == Outcome.network && !faultUsed) {
      faultUsed = true;
      await barrier.pause();
      throw const NetworkException('Offline');
    }
  }
}

class MatrixStore extends MemorySessionStore {
  MatrixStore(this.world, {super.session});
  final MatrixWorld world;
  @override
  Future<void> saveSession(Session session) async {
    if (world.firstRunning && !session.rotationPending) {
      if (world.first == Transition.connect && world.outcome == Outcome.network) {
        world.cancelInstallation = true;
      } else if (world.outcome == Outcome.persistence && !world.faultUsed) {
        world.faultUsed = true;
        await world.barrier.pause();
        throw const SessionStorageException('Save failed');
      }
    }
    await super.saveSession(session);
    if (!session.rotationPending) world.firstRunning = false;
  }

  @override
  Future<void> clearSession() async {
    if (isLogout(world.first) && world.outcome == Outcome.persistence && !world.faultUsed) {
      world.faultUsed = true;
      await world.barrier.pause();
      throw const SessionStorageException('Clear failed');
    }
    await super.clearSession();
    world.firstRunning = false;
  }
}

class MatrixApi extends MemoswishApi {
  MatrixApi(this.world, {required super.baseUrl, super.accessToken, super.mode});
  final MatrixWorld world;
  String get bearer => authHeaders['Authorization']!.substring('Bearer '.length);

  // 就地换新前先确认服务器可达，这一步不碰凭据。
  @override
  Future<ServerInfo> serverInfo() async => opaque(FakeClock()).serverInfo;

  @override
  Future<SessionResponse> rotateSession(String refreshToken) async {
    world.rotations.add(refreshToken);
    await world.networkFault();
    expect(world.validRefresh(refreshToken), true);
    world.consumedRefresh.add(refreshToken);
    world.consumedAccess.add(refreshToken.replaceFirst('refresh-', 'access-'));
    final account = world.refreshFamilies[refreshToken]!.substring('family-'.length);
    final workspace = refreshToken.contains('workspace') || refreshToken.contains('selected');
    final response = credential(
      '${workspace ? 'workspace' : 'root'}-rotated-${world.rotations.length}-$account',
      account: account,
      tenant: workspace ? 'one' : null,
    );
    world.issue(response);
    return response;
  }

  @override
  Future<SessionResponse> selectWorkspace(String tenantId) async {
    await world.networkFault();
    expect(world.validAccess(bearer), true);
    final account = world.issued[bearer]!.substring('family-'.length);
    final response = credential('selected-$account', account: account, tenant: tenantId);
    world.issue(response);
    return response;
  }

  @override
  Future<void> revokeSession({bool everywhere = false}) async {
    world.calls.add((authHeaders['Authorization'], everywhere));
    await world.networkFault();
    expect(world.validAccess(bearer), true);
    final family = world.issued[bearer]!;
    world.families.removeWhere(
      (candidate) => candidate == family || (everywhere && family == 'family-a' && candidate == 'family-a-other'),
    );
  }
}
