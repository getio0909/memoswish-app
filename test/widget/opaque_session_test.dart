import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/data/storage/prefs_stores.dart';
import 'package:memoswish/data/storage/secure_session_store.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/presentation/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/secure_session_store_test.dart' show MemoryVault;
import '../support/fakes.dart';
import '../support/session_fakes.dart';

void main() {
  late FakeClock clock;
  late MemorySessionStore store;
  late SessionNetwork network;
  late ProviderContainer container;
  late SessionController controller;
  void setup({Session? saved, SessionStore? storage}) {
    store = MemorySessionStore(session: saved ?? opaque(clock));
    network = SessionNetwork()..rotate = (_) async => credential('next');
    container = ProviderContainer(
      overrides: [
        clockProvider.overrideWithValue(clock),
        sessionStoreProvider.overrideWithValue(storage ?? store),
        apiFactoryProvider.overrideWithValue(
          (baseUrl, {accessToken, mode = ConnectionMode.selfHosted}) =>
              SessionApi(network, baseUrl: baseUrl, accessToken: accessToken, mode: mode),
        ),
      ],
    );
    controller = container.read(sessionProvider.notifier);
    addTearDown(container.dispose);
  }

  setUp(() {
    clock = FakeClock();
  });

  test('account-root state has no private scope; explicit selection validates and persists both profiles', () async {
    setup();
    expect(container.read(accountScopeProvider), isNull);
    expect(
      () => container.read(feedbackQueueStoreProvider),
      throwsA(predicate<Object>((error) => error.toString().contains('No active account scope'))),
    );
    network.select = (_) async => credential('workspace', tenant: 'one');
    await controller.selectWorkspace('one');
    expect(container.read(accountScopeProvider)!.tenantId, 'one');
    final restarted = Session.fromJson(jsonDecode(jsonEncode(store.session!.toJson())) as Map<String, dynamic>);
    expect(restarted.accountCredentials!.response.refreshToken, 'refresh-root-a');
    expect(restarted.workspaceCredentials!.response.refreshToken, 'refresh-workspace');
  });
  test('foreign account or workspace selection cannot activate a cache', () async {
    setup();
    network.select = (_) async => credential('foreign', account: 'b', tenant: 'one');
    await expectLater(controller.selectWorkspace('one'), throwsA(isA<ProtocolException>()));
    expect(container.read(accountScopeProvider), isNull);
    expect(container.read(sessionProvider)!.accessToken, 'access-root-a');
  });
  for (final fresh in [false, true]) {
    for (final everywhere in [false, true]) {
      for (final stage in ['response', 'drain', 'save']) {
        for (final offline in [false, true]) {
          test(
            'selection $stage: fresh=$fresh everywhere=$everywhere offline=$offline logout owns revocation',
            () async {
              final slow = WorkspaceWriteStore(session: opaque(clock));
              setup(storage: slow);
              if (fresh) await controller.connect(opaque(clock));
              final entered = Completer<void>();
              final release = Completer<void>();
              network.select = (_) async {
                if (stage == 'response') {
                  entered.complete();
                  await release.future;
                }
                return credential('selected', tenant: 'one');
              };
              if (stage == 'drain') {
                container.read(sessionResourcesProvider).register(() {
                  if (!entered.isCompleted) entered.complete();
                  return release.future;
                });
              }
              slow.pause = stage == 'save';
              final selecting = controller.selectWorkspace('one');
              await (stage == 'save' ? slow.entered.future : entered.future);
              if (offline) network.revocationError = const NetworkException('Offline');
              final logout = controller.logout(everywhere: everywhere);
              final observed = offline ? expectLater(logout, throwsA(isA<NetworkException>())) : logout;
              if (stage == 'save') {
                slow.release.complete();
              } else {
                release.complete();
              }
              await Future.wait([selecting, observed]);
              expect(network.revocations, [('Bearer access-root-a', everywhere)]);
              expect(slow.session, isNull);
              expect(container.read(sessionProvider), isNull);
              expect(container.read(accountScopeProvider), isNull);
              expect(container.read(sessionNoticeProvider), offline ? isA<SessionRevocationException>() : isNull);
            },
          );
        }
      }
    }
  }
  test('captured 401 commands have independent results, drain once and ignore delayed old generations', () async {
    setup();
    final source = container.read(sessionProvider)!;
    final drain = Completer<void>();
    final began = Completer<void>();
    container.read(sessionResourcesProvider).register(() {
      began.complete();
      return drain.future;
    });
    final response = Completer<SessionResponse>();
    final rotationBegan = Completer<void>();
    network.rotate = (_) {
      rotationBegan.complete();
      return response.future;
    };
    final first = controller.refreshSession();
    final followers = List.generate(20, (_) => controller.authenticationFailed(source));
    expect(followers.every((f) => !identical(f, first)), true);
    await began.future;
    expect(network.rotations, isEmpty);
    expect(container.read(sessionProvider), isNull);
    drain.complete();
    await rotationBegan.future;
    expect(store.session!.rotationPending, true);
    expect(network.rotations, ['refresh-root-a']);
    response.complete(credential('next'));
    await Future.wait([first, ...followers]);
    expect(store.session!.rotationPending, false);
    final fresh = container.read(sessionProvider);
    await controller.authenticationFailed(source);
    expect(container.read(sessionProvider), same(fresh));
    expect(network.rotations, hasLength(1));
  });
  test('expired restoration never activates private API before renewal', () async {
    setup(saved: opaque(clock, expired: true));
    expect(container.read(sessionProvider), isNull);
    expect(container.read(apiProvider), isNull);
    await controller.restore();
    expect(container.read(sessionProvider)!.isExpired(clock.nowUtc()), false);
    expect(network.rotations, ['refresh-root-a']);
  });
  test('interrupted rotation from stored bytes requires reauthentication without sending the parent', () async {
    setup(
      saved: Session.fromJson(
        jsonDecode(jsonEncode(opaque(clock).withCredentials(pending: true).toJson())) as Map<String, dynamic>,
      ),
    );
    expect(container.read(sessionProvider), isNull);
    await controller.restore();
    await container.pump();
    expect(network.rotations, isEmpty);
    expect(store.session, isNull);
    expect(controller.restorationError, isA<ReauthenticationException>());
  });
  test('lost response cannot retry a consumed parent and exposes terminal recovery', () async {
    setup();
    network.rotate = (_) async => throw const NetworkException('Response lost');
    await expectLater(controller.refreshSession(), throwsA(isA<NetworkException>()));
    await controller.refreshSession();
    expect(network.rotations, ['refresh-root-a']);
    expect(store.session, isNull);
    expect(container.read(sessionProvider), isNull);
    expect(container.read(sessionNoticeProvider), isA<ReauthenticationException>());
  });
  test('refresh versus logout revokes available successor and never reinstalls it', () async {
    setup();
    final response = Completer<SessionResponse>();
    final began = Completer<void>();
    network.rotate = (_) {
      began.complete();
      return response.future;
    };
    final refreshing = controller.refreshSession();
    await began.future;
    final logout = controller.logout();
    response.complete(credential('successor'));
    await Future.wait([refreshing, logout]);
    expect(network.revocations, [('Bearer access-successor', false)]);
    expect(store.session, isNull);
    expect(container.read(sessionProvider), isNull);
  });
  for (final failed in [false, true]) {
    test('late A refresh success=$failed cannot overwrite B credentials or errors', () async {
      setup();
      final response = Completer<SessionResponse>();
      final began = Completer<void>();
      network.rotate = (_) {
        began.complete();
        return response.future;
      };
      final refreshing = controller.refreshSession();
      final observed = refreshing.catchError((Object _) {});
      await began.future;
      final b = opaque(clock, account: 'b');
      final switching = controller.connect(b);
      if (failed) {
        response.completeError(const NetworkException('Response lost'));
      } else {
        response.complete(credential('late'));
      }
      await Future.wait([observed, switching]);
      expect(container.read(sessionProvider), same(b));
      expect(store.session, same(b));
      expect(container.read(sessionNoticeProvider), isA<SessionRevocationException>());
      expect(
        controller.pendingRevocations.single.accountCredentials!.response.accessToken,
        failed ? 'access-root-a' : 'access-late',
      );
      expect(store.pendingRevocations.single.rotationPending, failed);
      expect(network.revocations, isEmpty);
      expect(network.rotations, ['refresh-root-a']);
    });
  }
  test('member removal falls back to renewed account root; a revoked family has no demo fallback', () async {
    setup(saved: opaque(clock, workspace: true));
    network.rotate = (token) async {
      if (token.contains('workspace')) {
        throw const ApiException(statusCode: 401, code: 'unauthorized', message: 'Expired');
      }
      return credential('root-next');
    };
    await controller.refreshSession();
    expect(container.read(sessionProvider)!.isAccountOnly, true);
    expect(container.read(accountScopeProvider), isNull);
    expect(network.rotations, ['refresh-workspace-a', 'refresh-root-a']);
    network.rotate = (_) async => throw const ApiException(statusCode: 401, code: 'unauthorized', message: 'Revoked');
    await expectLater(controller.refreshSession(), throwsA(isA<ApiException>()));
    expect(container.read(sessionProvider), isNull);
  });
  test('expired workspace and root rotate separately within one marked envelope', () async {
    setup(saved: opaque(clock, workspace: true, expired: true));
    network.rotate = (token) async => credential('next-$token', tenant: token.contains('workspace') ? 'one' : null);
    await controller.restore();
    expect(network.rotations, ['refresh-workspace-a', 'refresh-root-a']);
    final saved = Session.fromJson(store.session!.toJson());
    expect(saved.workspaceCredentials!.expired(clock.nowUtc()), false);
    expect(saved.accountCredentials!.expired(clock.nowUtc()), false);
  });
  test('logout everywhere uses root, reports remote failure and keeps local data outside credentials', () async {
    setup(saved: opaque(clock, workspace: true));
    network.revocationError = const NetworkException('Offline');
    await expectLater(controller.logout(everywhere: true), throwsA(isA<NetworkException>()));
    expect(network.revocations, [('Bearer access-root-a', true)]);
    expect(store.session, isNull);
    expect(container.read(sessionNoticeProvider), isA<SessionRevocationException>());
  });
  test('logout during successor write hands revocation to the logout owner once', () async {
    final slow = SuccessorWriteStore(session: opaque(clock));
    setup(storage: slow);
    final refreshing = controller.refreshSession();
    await slow.entered.future;
    final logout = controller.logout();
    slow.release.complete();
    await Future.wait([refreshing, logout]);
    expect(network.revocations, [('Bearer access-next', false)]);
    expect(container.read(sessionProvider), isNull);
    expect(slow.session, isNull);
  });
  test('logout after access expiry renews once solely to revoke the family', () async {
    setup();
    clock.advance(const Duration(seconds: 61));
    await controller.logout();
    expect(network.rotations, ['refresh-root-a']);
    expect(network.revocations, [('Bearer access-next', false)]);
    expect(container.read(sessionProvider), isNull);
  });
  test('logout everywhere during lost root rotation never retries its uncertain parent', () async {
    setup(saved: opaque(clock, workspace: true));
    clock.advance(const Duration(seconds: 61));
    final rootResponse = Completer<SessionResponse>();
    final rootBegan = Completer<void>();
    network.rotate = (token) async {
      if (token.contains('workspace')) return credential('workspace-next', tenant: 'one');
      rootBegan.complete();
      return rootResponse.future;
    };
    final refreshing = controller.refreshSession();
    final observedRefresh = expectLater(refreshing, throwsA(isA<NetworkException>()));
    await rootBegan.future;
    final logout = controller.logout(everywhere: true);
    final observedLogout = expectLater(logout, throwsA(isA<SessionRevocationException>()));
    rootResponse.completeError(const NetworkException('Response lost'));
    await Future.wait([observedRefresh, observedLogout]);
    expect(network.rotations, ['refresh-workspace-a', 'refresh-root-a']);
    expect(network.revocations, isEmpty);
    expect(container.read(sessionProvider), isNull);
    expect(container.read(sessionNoticeProvider), isA<SessionRevocationException>());
  });
  test('failed pending-marker write prevents any refresh consumption', () async {
    final failing = MarkerFaultStore(session: opaque(clock));
    setup(storage: failing);
    await expectLater(controller.refreshSession(), throwsStateError);
    expect(network.rotations, isEmpty);
    expect(container.read(sessionProvider), isNull);
    expect(failing.session, isNull);
  });
  test('readback failure never installs mixed pair; restarted store cannot resume ambiguous rotation', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final vault = ReadbackFaultVault();
    final secure = SecureSessionStore(prefs, vault);
    await secure.initialize();
    await secure.saveSession(opaque(clock));
    setup(storage: secure);
    network.rotate = (_) async {
      vault.corruptNext = true;
      return credential('new');
    };
    await expectLater(controller.refreshSession(), throwsStateError);
    expect(container.read(sessionProvider), isNull);
    expect(prefs.containsKey(PrefsKeys.session), false);
    final restart = SecureSessionStore(prefs, vault);
    await restart.initialize();
    expect(restart.loadSession(), isNull);
  });
}

class ReadbackFaultVault extends MemoryVault {
  bool corruptNext = false;
  @override
  Future<void> write(String value) async {
    await super.write(corruptNext ? 'corrupt' : value);
  }
}

class MarkerFaultStore extends MemorySessionStore {
  MarkerFaultStore({super.session});
  @override
  Future<void> saveSession(Session session) async {
    if (session.rotationPending) throw StateError('Pending marker write failed');
    await super.saveSession(session);
  }
}

class SuccessorWriteStore extends MemorySessionStore {
  SuccessorWriteStore({super.session});
  final entered = Completer<void>();
  final release = Completer<void>();
  @override
  Future<void> saveSession(Session session) async {
    if (!session.rotationPending && session.accessToken == 'access-next') {
      entered.complete();
      await release.future;
    }
    await super.saveSession(session);
  }
}

class WorkspaceWriteStore extends MemorySessionStore {
  WorkspaceWriteStore({super.session});
  bool pause = false;
  final entered = Completer<void>();
  final release = Completer<void>();
  @override
  Future<void> saveSession(Session session) async {
    if (pause && session.workspaceCredentials != null) {
      entered.complete();
      await release.future;
    }
    await super.saveSession(session);
  }
}
