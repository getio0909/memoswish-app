@Tags(['integration'])
@Timeout(Duration(seconds: 60))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/clock.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/data/storage/secure_session_store.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/presentation/providers.dart';

import '../test/data/secure_session_store_test.dart' show MemoryVault;
import '../test/support/appearance.dart';
import '../test/support/fakes.dart' show MemorySessionStore;
import 'test_daemon.dart';

void main() {
  late Directory directory;
  late Process process;
  MemoswishApi? public;
  late String baseUrl;
  StreamSubscription<String>? logs;
  StreamSubscription<List<int>>? errors;
  final clients = <MemoswishApi>[];
  MemoswishApi client(String access) {
    final api = MemoswishApi(baseUrl: baseUrl, accessToken: access);
    clients.add(api);
    return api;
  }

  final clock = SystemClock();

  Future<void> startFixture() async {
    final binary = File(testDaemonPath).absolute;
    if (!binary.existsSync()) throw StateError('Integration prerequisite missing: build memoswishd first');
    directory = await Directory.systemTemp.createTemp('memoswish-s22-auth-');
    final config = File('${directory.path}/test.toml');
    await config.writeAsString(
      'mode = "multi_tenant"\nregistration_open = true\nseed_demo = false\n[sessions]\nlegacy_verify_until = 0\n',
    );
    final environment = Map<String, String>.from(Platform.environment)
      ..removeWhere((key, _) => key.startsWith('MEMOSWISH_') || key == 'DATABASE_URL')
      ..addAll({'NO_COLOR': '1', 'RUST_LOG': 'info,sqlx=warn,tower_http=warn'});
    process = await Process.start(
      binary.path,
      ['--config', config.path, '--data-dir', '${directory.path}/data', '--bind', '127.0.0.1:0', 'serve'],
      environment: environment,
      includeParentEnvironment: false,
    );
    final ready = Completer<String>();
    logs = process.stderr.transform(utf8.decoder).transform(const LineSplitter()).listen((line) {
      final address = RegExp(r'listening.*addr=([0-9.:]+)').firstMatch(line)?.group(1);
      if (address != null && !ready.isCompleted) ready.complete('http://$address');
    });
    errors = process.stdout.listen((_) {});
    unawaited(
      process.exitCode.then((_) {
        if (!ready.isCompleted) ready.completeError(StateError('Session fixture exited before readiness'));
      }),
    );
    baseUrl = await ready.future;
    public = MemoswishApi(baseUrl: baseUrl);
  }

  Future<void> stopFixture() async {
    for (final api in clients) {
      api.close();
    }
    clients.clear();
    public?.close();
    process.kill();
    await process.exitCode;
    await logs?.cancel();
    await errors?.cancel();
    await directory.delete(recursive: true);
  }

  // 每个场景拥有独立 daemon、数据库、账户与认证桶，避免顺序和运行速度改变生产限流剩余额度。
  setUp(startFixture);
  tearDown(stopFixture);
  Future<SessionResponse> register(String name) => public!.registerSession(
    RegisterRequest(email: '$name@example.invalid', password: 'synthetic-session-password', displayName: name),
  );

  test('production authentication limiter rejects a burst over actual HTTP', () async {
    final http = HttpClient();
    addTearDown(() => http.close(force: true));
    // 默认桶允许 60 次并每秒补充 1 次；60 秒用例预算内的 120 次请求必然超额。
    final statuses = await Future.wait(
      List.generate(120, (_) async {
        final request = await http.postUrl(Uri.parse('$baseUrl/v1/auth/sessions/refresh'));
        request.headers.contentType = ContentType.json;
        request.write(jsonEncode({'refresh_token': 'synthetic-invalid-refresh'}));
        final response = await request.close();
        final body = jsonDecode(await utf8.decoder.bind(response).join()) as Map<String, dynamic>;
        if (response.statusCode == 429) {
          expect(body['code'], 'quota_exceeded');
          // refresh 原有限流器返回 1 秒；密码来源或账户准入的 10 秒响应不能冒充此覆盖。
          expect(response.headers.value(HttpHeaders.retryAfterHeader), '1');
        } else {
          expect(response.statusCode, 401);
          expect(body['code'], 'unauthorized');
        }
        return response.statusCode;
      }),
    );
    expect(statuses, everyElement(isIn([401, 429])));
    expect(statuses, contains(401));
    expect(statuses, contains(429));
  });

  test('opaque registration works after cutoff, controller selection and rotation survive secure restart', () async {
    final root = await register('first');
    final info = await public!.serverInfo();
    expect(info.opaqueSessions, true);
    await expectLater(
      public!.login(const LoginRequest(email: 'first@example.invalid', password: 'synthetic-session-password')),
      throwsA(isA<ApiException>().having((error) => error.statusCode, 'status', 401)),
    );
    final prefs = await resetTestPreferences();
    final vault = MemoryVault();
    final store = SecureSessionStore(prefs, vault);
    await store.initialize();
    final container = ProviderContainer(overrides: [sessionStoreProvider.overrideWithValue(store)]);
    addTearDown(container.dispose);
    final sessions = container.read(sessionProvider.notifier);
    await sessions.connect(
      Session(
        mode: ConnectionMode.selfHosted,
        baseUrl: baseUrl,
        serverInfo: info,
        accountCredentials: SessionCredential.issue(root, clock.nowUtc()),
      ),
    );
    expect(container.read(accountScopeProvider), isNull);
    final memberships = await sessions.memberships();
    expect(memberships, hasLength(1));
    await sessions.selectWorkspace(memberships.single.tenantId);
    final oldWorkspace = container.read(sessionProvider)!.workspaceCredentials!.response;
    expect((await client(oldWorkspace.accessToken).me()).userId, root.account.userId);
    await Future.wait(List.generate(12, (_) => sessions.refreshSession()));
    final fresh = container.read(sessionProvider)!;
    expect(fresh.workspaceCredentials!.response.accessToken, isNot(oldWorkspace.accessToken));
    expect((await client(fresh.accessToken!).me()).tenantId, memberships.single.tenantId);
    final restarted = SecureSessionStore(prefs, vault);
    await restarted.initialize();
    expect(restarted.loadSession()!.accessToken, fresh.accessToken);
    await sessions.logout();
    await expectLater(
      public!.rotateSession(root.refreshToken),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 401)),
    );
    await expectLater(
      public!.rotateSession(fresh.workspaceCredentials!.response.refreshToken),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 401)),
    );
  });
  test('logout everywhere revokes two first-party families while another account survives', () async {
    final root = await register('second');
    final other = await register('other');
    final second = await public!.loginSession(
      const LoginRequest(email: 'second@example.invalid', password: 'synthetic-session-password'),
    );
    await client(root.accessToken).revokeSession(everywhere: true);
    for (final pair in [root, second]) {
      await expectLater(
        public!.rotateSession(pair.refreshToken),
        throwsA(isA<ApiException>().having((error) => error.statusCode, 'status', 401)),
      );
    }
    expect(await client(other.accessToken).memberships(), hasLength(1));
  });
  for (final fresh in [false, true]) {
    for (final everywhere in [false, true]) {
      for (final stage in ['response', 'drain', 'save']) {
        test(
          'live selection $stage logout: fresh=$fresh everywhere=$everywhere preserves account boundaries',
          () async {
            final name = 'race-$fresh-$everywhere-$stage';
            final root = await register(name);
            final other = await register('$name-other');
            final second = await public!.loginSession(
              LoginRequest(email: '$name@example.invalid', password: 'synthetic-session-password'),
            );
            final session = Session(
              mode: ConnectionMode.selfHosted,
              baseUrl: baseUrl,
              serverInfo: await public!.serverInfo(),
              accountCredentials: SessionCredential.issue(root, clock.nowUtc()),
            );
            final barrier = SelectionBarrier(stage);
            final store = SelectionStore(barrier, session: fresh ? null : session);
            final container = ProviderContainer(
              overrides: [
                sessionStoreProvider.overrideWithValue(store),
                apiFactoryProvider.overrideWithValue(
                  (url, {accessToken, mode = ConnectionMode.selfHosted}) =>
                      SelectionApi(barrier, baseUrl: url, accessToken: accessToken, mode: mode),
                ),
              ],
            );
            addTearDown(container.dispose);
            final sessions = container.read(sessionProvider.notifier);
            if (fresh) await sessions.connect(session);
            if (stage == 'drain') {
              container.read(sessionResourcesProvider).register(barrier.pause);
            }
            final tenant = (await client(root.accessToken).memberships()).single.tenantId;
            final selecting = sessions.selectWorkspace(tenant);
            await barrier.entered.future;
            final logout = sessions.logout(everywhere: everywhere);
            barrier.release.complete();
            await Future.wait([selecting, logout]);
            expect(barrier.revocations, [everywhere]);
            expect(container.read(sessionProvider), isNull);
            expect(container.read(accountScopeProvider), isNull);
            expect(container.read(sessionNoticeProvider), isNull);
            expect(store.session, isNull);
            final unauthorized = throwsA(isA<ApiException>().having((error) => error.statusCode, 'status', 401));
            for (final pair in [root, barrier.selected!]) {
              await expectLater(public!.rotateSession(pair.refreshToken), unauthorized);
            }
            if (everywhere) {
              await expectLater(public!.rotateSession(second.refreshToken), unauthorized);
            } else {
              expect(await client(second.accessToken).memberships(), hasLength(1));
            }
            expect(await client(other.accessToken).memberships(), hasLength(1));
          },
        );
      }
    }
  }
  test('consumed refresh parent revokes its successor on actual HTTP', () async {
    final root = await register('replay');
    final next = await public!.rotateSession(root.refreshToken);
    await expectLater(
      public!.rotateSession(root.refreshToken),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 401)),
    );
    await expectLater(
      public!.rotateSession(next.refreshToken),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 401)),
    );
  });
  for (final transition in ['connect', 'choose']) {
    for (final stage in ['drain', 'save']) {
      for (final everywhere in [false, true]) {
        for (final offline in [false, true]) {
          test('live $transition/$stage logout everywhere=$everywhere offline=$offline owns full family', () async {
            final name = 'return-$transition-$stage-$everywhere-$offline';
            final root = await register(name);
            final other = await register('$name-other');
            final second = await public!.loginSession(
              LoginRequest(email: '$name@example.invalid', password: 'synthetic-session-password'),
            );
            final tenant = (await client(root.accessToken).memberships()).single.tenantId;
            final workspace = await client(root.accessToken).selectWorkspace(tenant);
            final session = Session(
              mode: ConnectionMode.selfHosted,
              baseUrl: baseUrl,
              serverInfo: await public!.serverInfo(),
              accountCredentials: SessionCredential.issue(root, clock.nowUtc()),
              workspaceCredentials: SessionCredential.issue(workspace, clock.nowUtc()),
            );
            final barrier = AccountReturnBarrier(stage, offline: offline);
            final store = AccountReturnStore(barrier, session: transition == 'choose' ? session : null);
            final container = ProviderContainer(
              overrides: [
                sessionStoreProvider.overrideWithValue(store),
                apiFactoryProvider.overrideWithValue(
                  (url, {accessToken, mode = ConnectionMode.selfHosted}) =>
                      AccountReturnApi(barrier, baseUrl: url, accessToken: accessToken, mode: mode),
                ),
              ],
            );
            addTearDown(container.dispose);
            final sessions = container.read(sessionProvider.notifier);
            if (stage == 'drain') container.read(sessionResourcesProvider).register(barrier.pause);
            final changing = transition == 'choose' ? sessions.chooseWorkspace() : sessions.connect(session);
            await barrier.entered.future;
            expect(container.read(sessionProvider), isNull);
            final logout = sessions.logout(everywhere: everywhere);
            final observed = offline ? expectLater(logout, throwsA(isA<NetworkException>())) : logout;
            barrier.release.complete();
            await Future.wait([changing, observed]);
            expect(barrier.revocations, [everywhere]);
            expect(container.read(sessionProvider), isNull);
            expect(container.read(accountScopeProvider), isNull);
            expect(store.session, isNull);
            expect(container.read(sessionNoticeProvider), offline ? isA<SessionRevocationException>() : isNull);
            final unauthorized = throwsA(isA<ApiException>().having((error) => error.statusCode, 'status', 401));
            if (offline) {
              expect(await client(root.accessToken).memberships(), hasLength(1));
              expect((await client(workspace.accessToken).me()).tenantId, tenant);
            } else {
              for (final pair in [root, workspace]) {
                await expectLater(client(pair.accessToken).memberships(), unauthorized);
                await expectLater(public!.rotateSession(pair.refreshToken), unauthorized);
              }
            }
            if (everywhere && !offline) {
              await expectLater(client(second.accessToken).memberships(), unauthorized);
              await expectLater(public!.rotateSession(second.refreshToken), unauthorized);
            } else {
              expect(await client(second.accessToken).memberships(), hasLength(1));
            }
            expect(await client(other.accessToken).memberships(), hasLength(1));
            expect((await public!.rotateSession(other.refreshToken)).account.userId, other.account.userId);
          });
        }
      }
    }
  }
  group('logout domain commands', () {
    for (final firstEverywhere in [false, true]) {
      for (final secondEverywhere in [false, true]) {
        for (final failure in ['none', 'network', 'drain']) {
          test('live logout $firstEverywhere/$failure -> $secondEverywhere owns its result', () async {
            final name = 'domains-$firstEverywhere-$failure-$secondEverywhere';
            final root = await register(name);
            final workspace = await client(root.accessToken)
                .selectWorkspace((await client(root.accessToken).memberships()).single.tenantId);
            final sibling = await public!.loginSession(
              LoginRequest(email: '$name@example.invalid', password: 'synthetic-session-password'),
            );
            final other = await register('$name-other');
            final barrier = AccountReturnBarrier(
              failure == 'network' ? 'request' : 'drain',
              offline: false,
              failFirstRequest: failure == 'network',
            );
            final store = MemorySessionStore(
              session: Session(
                mode: ConnectionMode.selfHosted,
                baseUrl: baseUrl,
                serverInfo: await public!.serverInfo(),
                accountCredentials: SessionCredential.issue(root, clock.nowUtc()),
                workspaceCredentials: SessionCredential.issue(workspace, clock.nowUtc()),
              ),
            );
            final container = ProviderContainer(
              overrides: [
                sessionStoreProvider.overrideWithValue(store),
                apiFactoryProvider.overrideWithValue(
                  (baseUrl, {accessToken, mode = ConnectionMode.selfHosted}) =>
                      AccountReturnApi(barrier, baseUrl: baseUrl, accessToken: accessToken, mode: mode),
                ),
              ],
            );
            addTearDown(container.dispose);
            final sessions = container.read(sessionProvider.notifier);
            var firstDrain = true;
            if (barrier.stage == 'drain') {
              container.read(sessionResourcesProvider).register(() async {
                await barrier.pause();
                if (firstDrain) {
                  firstDrain = false;
                  if (failure == 'drain') throw StateError('Drain failed');
                }
              });
            }
            final first = sessions.logout(everywhere: firstEverywhere);
            final observedFirst = failure == 'network'
                ? expectLater(first, throwsA(isA<NetworkException>()))
                : failure == 'drain'
                ? expectLater(first, throwsStateError)
                : first;
            await barrier.entered.future;
            final second = sessions.logout(everywhere: secondEverywhere);
            expect(identical(first, second), false);
            final unconfirmed = failure == 'none' && secondEverywhere;
            final observedSecond = unconfirmed
                ? expectLater(second, throwsA(isA<SessionRevocationException>()))
                : second;
            barrier.release.complete();
            await Future.wait([observedFirst, observedSecond]);
            expect(barrier.revocations, [
              if (failure != 'drain') firstEverywhere,
              if (failure != 'none') secondEverywhere,
            ]);
            expect(store.session, isNull);
            expect(container.read(sessionProvider), isNull);
            expect(container.read(sessionNoticeProvider), unconfirmed ? isA<SessionRevocationException>() : isNull);
            final unauthorized = throwsA(isA<ApiException>().having((error) => error.statusCode, 'status', 401));
            await expectLater(client(root.accessToken).memberships(), unauthorized);
            await expectLater(public!.rotateSession(root.refreshToken), unauthorized);
            await expectLater(client(workspace.accessToken).me(), unauthorized);
            await expectLater(public!.rotateSession(workspace.refreshToken), unauthorized);
            final allRevoked = failure == 'none' ? firstEverywhere : secondEverywhere;
            if (allRevoked) {
              await expectLater(client(sibling.accessToken).memberships(), unauthorized);
              await expectLater(public!.rotateSession(sibling.refreshToken), unauthorized);
            } else {
              expect(await client(sibling.accessToken).memberships(), hasLength(1));
              expect((await public!.rotateSession(sibling.refreshToken)).account.userId, sibling.account.userId);
            }
            expect(await client(other.accessToken).memberships(), hasLength(1));
            expect((await public!.rotateSession(other.refreshToken)).account.userId, other.account.userId);
          });
        }
      }
    }
  });
  group('issuance after logout commit before response', () {
    for (final outcome in ['install', 'cancel', 'compensationFails', 'compensationKeepsFailing']) {
      test('live response barrier $outcome preserves same-account ownership after restart', () async {
        final prefs = await resetTestPreferences();
        final vault = MemoryVault();
        final store = SecureSessionStore(prefs, vault);
        await store.initialize();
        final root = await register('response-barrier');
        final other = await register('response-other');
        final info = await public!.serverInfo();
        Session envelope(SessionResponse account, [SessionResponse? workspace]) => Session(
          mode: ConnectionMode.selfHosted,
          baseUrl: baseUrl,
          serverInfo: info,
          accountCredentials: SessionCredential.issue(account, clock.nowUtc()),
          workspaceCredentials: workspace == null ? null : SessionCredential.issue(workspace, clock.nowUtc()),
        );
        await store.saveSession(envelope(root));
        final barrier = CommitResponseBarrier(
          outcome == 'compensationFails'
              ? 1
              : outcome == 'compensationKeepsFailing'
              ? 100
              : 0,
        );
        ProviderContainer makeContainer(SessionStore storage) => ProviderContainer(
          overrides: [
            sessionStoreProvider.overrideWithValue(storage),
            apiFactoryProvider.overrideWithValue(
              (url, {accessToken, mode = ConnectionMode.selfHosted}) =>
                  CommitResponseApi(barrier, baseUrl: url, accessToken: accessToken, mode: mode),
            ),
          ],
        );
        final container = makeContainer(store);
        addTearDown(container.dispose);
        final sessions = container.read(sessionProvider.notifier);
        final logout = sessions.logout(everywhere: true);
        await barrier.entered.future;
        // 原子 DELETE 已返回成功；在交付给控制器之前实际签发同账户新族。
        final fresh = await public!.loginSession(
          const LoginRequest(email: 'response-barrier@example.invalid', password: 'synthetic-session-password'),
        );
        final workspace = await client(fresh.accessToken)
            .selectWorkspace((await client(fresh.accessToken).memberships()).single.tenantId);
        expect(fresh.account.userId, root.account.userId);
        expect(fresh.sessionId, isNot(root.sessionId));
        barrier.lateAccess = fresh.accessToken;
        final target = envelope(fresh, workspace);
        final connecting = sessions.connect(target, stillValid: () => outcome == 'install');
        final failed = outcome.startsWith('compensation');
        final observed = failed ? expectLater(connecting, throwsA(isA<NetworkException>())) : connecting;
        await Future<void>.delayed(Duration.zero);
        expect(
          store.loadPendingRevocations().any(
            (session) => session.accountCredentials!.response.sessionId == fresh.sessionId,
          ),
          true,
        );
        barrier.release.complete();
        await Future.wait([logout, observed]);
        final survives = outcome != 'cancel';
        expect(container.read(sessionProvider)?.toJson(), outcome == 'install' ? target.toJson() : isNull);
        expect(sessions.pendingRevocations, hasLength(failed ? 1 : 0));
        expect(container.read(sessionNoticeProvider), failed ? isA<SessionRevocationException>() : isNull);
        final recovered = SecureSessionStore(prefs, MemoryVault()..value = vault.value);
        await recovered.initialize();
        final restarted = makeContainer(recovered);
        addTearDown(restarted.dispose);
        final next = restarted.read(sessionProvider.notifier);
        if (survives) {
          expect(
            restarted.read(sessionProvider)?.accountCredentials?.response.sessionId == fresh.sessionId ||
                next.pendingRevocations.any(
                  (session) => session.accountCredentials!.response.sessionId == fresh.sessionId,
                ),
            true,
            reason: 'Live credentials must remain current or durable pending after restart',
          );
        }
        expect(recovered.loadPendingRevocations(), hasLength(failed ? 1 : 0));
        if (failed) {
          final retry = next.logout();
          if (outcome == 'compensationKeepsFailing') {
            await expectLater(retry, throwsA(isA<NetworkException>()));
            expect(next.pendingRevocations.single.toJson(), target.toJson());
            expect(recovered.loadPendingRevocations().single.toJson(), target.toJson());
          } else {
            await retry;
            expect(next.pendingRevocations, isEmpty);
          }
        }
        final stillValid = outcome == 'install' || outcome == 'compensationKeepsFailing';
        final unauthorized = throwsA(isA<ApiException>().having((error) => error.statusCode, 'status', 401));
        await expectLater(client(root.accessToken).memberships(), unauthorized);
        await expectLater(public!.rotateSession(root.refreshToken), unauthorized);
        if (stillValid) {
          expect(await client(fresh.accessToken).memberships(), hasLength(1));
          expect((await client(workspace.accessToken).me()).userId, fresh.account.userId);
          for (final response in [fresh, workspace]) {
            expect((await public!.rotateSession(response.refreshToken)).sessionId, fresh.sessionId);
          }
        } else {
          for (final response in [fresh, workspace]) {
            await expectLater(client(response.accessToken).memberships(), unauthorized);
            await expectLater(public!.rotateSession(response.refreshToken), unauthorized);
          }
        }
        expect(await client(other.accessToken).memberships(), hasLength(1));
        expect((await public!.rotateSession(other.refreshToken)).sessionId, other.sessionId);
      });
    }
  });
  group('queued connect cancellation ownership', () {
    for (final everywhere in [false, true]) {
      for (final repeatedFailure in [false, true]) {
        test('live queued cancellation everywhere=$everywhere repeatedFailure=$repeatedFailure', () async {
          final root = await register('queued');
          final workspace = await client(root.accessToken)
              .selectWorkspace((await client(root.accessToken).memberships()).single.tenantId);
          final sibling = await public!.loginSession(
            const LoginRequest(email: 'queued@example.invalid', password: 'synthetic-session-password'),
          );
          final other = await register('queued-other');
          final store = MemorySessionStore();
          final barrier = AccountReturnBarrier('drain', offline: false, failFirstRequest: true);
          final container = ProviderContainer(
            overrides: [
              sessionStoreProvider.overrideWithValue(store),
              apiFactoryProvider.overrideWithValue(
                (url, {accessToken, mode = ConnectionMode.selfHosted}) =>
                    AccountReturnApi(barrier, baseUrl: url, accessToken: accessToken, mode: mode),
              ),
            ],
          );
          addTearDown(container.dispose);
          final sessions = container.read(sessionProvider.notifier);
          // 空会话的前序注销停在排空；新签发族在此时交接并在开始前取消。
          container.read(sessionResourcesProvider).register(barrier.pause);
          final preceding = sessions.logout();
          await barrier.entered.future;
          var valid = true;
          final connecting = sessions.connect(
            Session(
              mode: ConnectionMode.selfHosted,
              baseUrl: baseUrl,
              serverInfo: await public!.serverInfo(),
              accountCredentials: SessionCredential.issue(root, clock.nowUtc()),
              workspaceCredentials: SessionCredential.issue(workspace, clock.nowUtc()),
            ),
            stillValid: () => valid,
          );
          final observedConnect = expectLater(connecting, throwsA(isA<NetworkException>()));
          valid = false;
          final logout = sessions.logout(everywhere: everywhere);
          if (repeatedFailure) {
            barrier.failRequests = true;
          }
          final observedLogout = repeatedFailure ? expectLater(logout, throwsA(isA<NetworkException>())) : logout;
          barrier.release.complete();
          await Future.wait([preceding, observedConnect, observedLogout]);
          expect(barrier.revocations, [false, everywhere]);
          expect(container.read(sessionProvider), isNull);
          expect(store.session, isNull);
          expect(sessions.pendingRevocations, hasLength(repeatedFailure ? 1 : 0));
          expect(store.pendingRevocations, hasLength(repeatedFailure ? 1 : 0));
          expect(container.read(sessionNoticeProvider), repeatedFailure ? isA<SessionRevocationException>() : isNull);
          final unauthorized = throwsA(isA<ApiException>().having((error) => error.statusCode, 'status', 401));
          if (repeatedFailure) {
            expect(await client(root.accessToken).memberships(), hasLength(1));
            expect((await client(workspace.accessToken).me()).userId, root.account.userId);
            final rotatedRoot = await public!.rotateSession(root.refreshToken);
            final rotatedWorkspace = await public!.rotateSession(workspace.refreshToken);
            expect(rotatedRoot.sessionId, root.sessionId);
            expect(rotatedWorkspace.sessionId, root.sessionId);
          } else {
            for (final response in [root, workspace]) {
              await expectLater(client(response.accessToken).memberships(), unauthorized);
              await expectLater(public!.rotateSession(response.refreshToken), unauthorized);
            }
          }
          if (everywhere && !repeatedFailure) {
            await expectLater(client(sibling.accessToken).memberships(), unauthorized);
            await expectLater(public!.rotateSession(sibling.refreshToken), unauthorized);
          } else {
            expect(await client(sibling.accessToken).memberships(), hasLength(1));
            expect((await public!.rotateSession(sibling.refreshToken)).sessionId, sibling.sessionId);
          }
          expect(await client(other.accessToken).memberships(), hasLength(1));
          expect((await public!.rotateSession(other.refreshToken)).account.userId, other.account.userId);
        });
      }
    }
  });
  test('account access inventory isolates owners and revokes selected family over real HTTP', () async {
    final root = await register('inventory-owner');
    final other = await register('inventory-other');
    final second = await public!.loginSession(
      const LoginRequest(email: 'inventory-owner@example.invalid', password: 'synthetic-session-password'),
    );
    final api = client(root.accessToken);
    final first = await api.accessPage(AccessKind.sessions);
    expect(first.items.map((r) => r.id), containsAll([root.sessionId, second.sessionId]));
    expect(first.items.any((r) => r.id == other.sessionId), false);
    expect(first.items.singleWhere((r) => r.id == root.sessionId).current, true);
    expect((await api.accessPage(AccessKind.apiTokens)).items, isEmpty);
    expect((await api.accessPage(AccessKind.grants)).items, isEmpty);
    final target = first.items.singleWhere((r) => r.id == second.sessionId);
    await api.revokeAccess(AccessKind.sessions, target);
    await expectLater(
      public!.rotateSession(second.refreshToken),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 401)),
    );
    expect((await client(other.accessToken).accessPage(AccessKind.sessions)).items.single.id, other.sessionId);
    expect(
      (await api.accessPage(AccessKind.sessions)).items.singleWhere((r) => r.id == second.sessionId).status,
      'revoked',
    );
    final own = first.items.singleWhere((r) => r.id == root.sessionId);
    await api.revokeAccess(AccessKind.sessions, own);
    await expectLater(
      api.accessPage(AccessKind.sessions),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 401)),
    );
  });
}

class CommitResponseBarrier extends SelectionBarrier {
  CommitResponseBarrier(this.failures) : super('response');
  int failures;
  bool first = true;
  String? lateAccess;
}

class CommitResponseApi extends MemoswishApi {
  CommitResponseApi(this.barrier, {required super.baseUrl, super.accessToken, super.mode});
  final CommitResponseBarrier barrier;

  @override
  Future<void> revokeSession({bool everywhere = false}) async {
    if (authHeaders['Authorization'] == 'Bearer ${barrier.lateAccess}' && barrier.failures > 0) {
      barrier.failures--;
      throw const NetworkException('Compensation unavailable');
    }
    await super.revokeSession(everywhere: everywhere);
    if (barrier.first) {
      barrier.first = false;
      await barrier.pause();
    }
  }
}

class AccountReturnBarrier extends SelectionBarrier {
  AccountReturnBarrier(super.stage, {required this.offline, this.failFirstRequest = false});
  final bool failFirstRequest;
  final bool offline;
  bool failRequests = false;
}

class AccountReturnStore extends MemorySessionStore {
  AccountReturnStore(this.barrier, {super.session});
  final AccountReturnBarrier barrier;
  @override
  Future<void> saveSession(Session session) async {
    if (barrier.stage == 'save') await barrier.pause();
    await super.saveSession(session);
  }
}

class AccountReturnApi extends MemoswishApi {
  AccountReturnApi(this.barrier, {required super.baseUrl, super.accessToken, super.mode});
  final AccountReturnBarrier barrier;
  @override
  Future<void> revokeSession({bool everywhere = false}) async {
    if (barrier.stage == 'request') await barrier.pause();
    barrier.revocations.add(everywhere);
    if (barrier.offline || barrier.failRequests || (barrier.failFirstRequest && barrier.revocations.length == 1)) {
      throw const NetworkException('Offline');
    }
    await super.revokeSession(everywhere: everywhere);
  }
}

class SelectionBarrier {
  SelectionBarrier(this.stage);
  final String stage;
  final entered = Completer<void>();
  final release = Completer<void>();
  final revocations = <bool>[];
  SessionResponse? selected;

  Future<void> pause() {
    if (!entered.isCompleted) entered.complete();
    return release.future;
  }
}

class SelectionApi extends MemoswishApi {
  SelectionApi(this.barrier, {required super.baseUrl, super.accessToken, super.mode});
  final SelectionBarrier barrier;

  @override
  Future<SessionResponse> selectWorkspace(String tenantId) async {
    final response = await super.selectWorkspace(tenantId);
    barrier.selected = response;
    if (barrier.stage == 'response') await barrier.pause();
    return response;
  }

  @override
  Future<void> revokeSession({bool everywhere = false}) async {
    barrier.revocations.add(everywhere);
    await super.revokeSession(everywhere: everywhere);
  }
}

class SelectionStore extends MemorySessionStore {
  SelectionStore(this.barrier, {super.session});
  final SelectionBarrier barrier;

  @override
  Future<void> saveSession(Session session) async {
    if (barrier.stage == 'save' && session.workspaceCredentials != null) await barrier.pause();
    await super.saveSession(session);
  }
}
