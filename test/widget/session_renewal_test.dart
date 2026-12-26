import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/presentation/privacy/local_recovery_access.dart';
import 'package:memoswish/presentation/providers.dart';

import '../support/fakes.dart';
import '../support/repository_http.dart';
import '../support/session_fakes.dart';

/// 续签时可以断网的服务器。
class _RenewalApi extends SessionApi {
  _RenewalApi(super.network, this.world, {required super.baseUrl, super.accessToken, super.mode});
  final _World world;
  @override
  Future<ServerInfo> serverInfo() async {
    world.probes++;
    if (world.offline) throw const NetworkException('Offline');
    return super.serverInfo();
  }
}

/// 写不下撤销记录的手机，例如存储已满。
class _FullStore extends MemorySessionStore {
  _FullStore({super.session});
  @override
  Future<void> savePendingRevocations(List<Session> sessions) async => throw const SessionStorageException('Full');
}

class _World {
  bool offline = false;
  int probes = 0;
}

void main() {
  late FakeClock clock;
  late MemorySessionStore store;
  late SessionNetwork network;
  late _World world;
  late ProviderContainer container;
  late ProviderContainer Function() build;
  late SessionController sessions;
  late Session session;
  var closed = 0;

  setUp(() {
    clock = FakeClock();
    closed = 0;
    store = MemorySessionStore(session: opaque(clock, workspace: true));
    world = _World();
    network = SessionNetwork();
    network.rotate = (token) async => token.contains('workspace')
        ? credential('workspace-${network.rotations.length}', tenant: 'one')
        : credential('root-${network.rotations.length}');
    build = () => ProviderContainer(
      overrides: [
        clockProvider.overrideWithValue(clock),
        schedulerProvider.overrideWithValue(ManualScheduler(clock)),
        sessionStoreProvider.overrideWithValue(store),
        apiFactoryProvider.overrideWithValue(
          (baseUrl, {accessToken, mode = ConnectionMode.selfHosted}) =>
              _RenewalApi(network, world, baseUrl: baseUrl, accessToken: accessToken, mode: mode),
        ),
      ],
    );
    container = build();
    addTearDown(() => container.dispose());
    sessions = container.read(sessionProvider.notifier);
    session = container.read(sessionProvider)!;
    container.read(sessionResourcesProvider).register(() async => closed++);
  });

  test('a session that is about to expire is renewed in place, once for all waiting requests', () async {
    var notified = 0;
    container.listen(sessionProvider, (_, _) => notified++);
    expect(sessions.freshAccess(session), isNull);
    clock.advance(const Duration(seconds: 55));
    final waiting = [for (var i = 0; i < 5; i++) sessions.freshAccess(session)!];
    await Future.wait(waiting);
    // 工作区与账户的令牌同时签发，也同时换新；页面不关闭，会话对象不变。
    expect(network.rotations, ['refresh-workspace-a', 'refresh-root-a']);
    expect(container.read(sessionProvider), same(session));
    expect((notified, closed), (0, 0));
    expect(session.accessToken, 'access-workspace-1');
    expect(session.isExpired(clock.nowUtc().add(const Duration(seconds: 50))), isFalse);
    expect(store.session!.accessToken, 'access-workspace-1');
    expect(store.session!.rotationPending, isFalse);
    expect(container.read(apiProvider)!.authHeaders, {'Authorization': 'Bearer access-workspace-1'});
    expect(sessions.freshAccess(session), isNull);
  });

  test('being offline when the session expires keeps the sign-in for the next try', () async {
    clock.advance(const Duration(seconds: 61));
    world.offline = true;
    await expectLater(sessions.freshAccess(session), throwsA(isA<NetworkException>()));
    expect(network.rotations, isEmpty);
    expect(container.read(sessionProvider), same(session));
    expect(store.session!.rotationPending, isFalse);
    world.offline = false;
    await sessions.freshAccess(session);
    expect(session.accessToken, 'access-workspace-1');
    expect(closed, 0);
  });

  test('a rejected request renews once in place, and a late rejection of the old token is ignored', () async {
    await Future.wait([for (var i = 0; i < 5; i++) sessions.authenticationFailed(session)]);
    expect(network.rotations, ['refresh-workspace-a']);
    expect(container.read(sessionProvider), same(session));
    expect(closed, 0);
  });

  test('an unknown renewal result still signs out and keeps the revocation', () async {
    clock.advance(const Duration(seconds: 61));
    network.rotate = (_) async => throw const NetworkException('Response lost');
    await expectLater(sessions.freshAccess(session), throwsA(isA<NetworkException>()));
    expect(container.read(sessionProvider), isNull);
    expect(store.session, isNull);
    expect(closed, 1);
    expect(sessions.pendingRevocations, hasLength(1));
    expect(container.read(sessionNoticeProvider), isA<ReauthenticationException>());
  });

  test('a renewal that cannot even be journaled still closes the session and never repeats the rotation', () async {
    store = _FullStore(session: store.session);
    container.dispose();
    container = build();
    sessions = container.read(sessionProvider.notifier);
    session = container.read(sessionProvider)!;
    container.read(sessionResourcesProvider).register(() async => closed++);
    clock.advance(const Duration(seconds: 61));
    network.rotate = (_) async => throw const NetworkException('Response lost');
    await expectLater(sessions.freshAccess(session), throwsA(isA<SessionStorageException>()));
    expect(container.read(sessionProvider), isNull);
    expect(closed, 1);
    expect(sessions.pendingRevocations, hasLength(1));
    // 没能写下撤销记录时，磁盘上带未决标记的会话留着，由下次启动接手。
    expect(store.session!.rotationPending, isTrue);
    expect(sessions.freshAccess(session), isNull);
    expect(network.rotations, hasLength(1));
  });

  test('losing the workspace falls back to the account and closes the private pages', () async {
    clock.advance(const Duration(seconds: 61));
    network.rotate = (token) async => token.contains('workspace')
        ? throw const ApiException(statusCode: 401, code: 'unauthorized', message: 'Gone')
        : credential('root-next');
    await sessions.freshAccess(session);
    expect(container.read(sessionProvider)!.isAccountOnly, isTrue);
    expect(closed, 1);
  });

  test('cached reading follows the renewed deadline', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final reading = container.listen(cachedReadingSessionProvider, (_, _) {});
    clock.advance(const Duration(seconds: 55));
    await sessions.freshAccess(session);
    await container.pump();
    clock.advance(const Duration(seconds: 30));
    await container.pump();
    expect(reading.read(), same(session));
  });

  group('requests', () {
    late RepositoryHttp http;
    late MemoswishApi api;
    var token = 'old';
    setUp(() {
      token = 'old';
      http = RepositoryHttp()..body = <String, Object?>{};
      api = MemoswishApi(baseUrl: 'https://learn.example', dio: Dio()..httpClientAdapter = http)
        ..currentToken = (() => token);
    });

    test('wait for the renewal and then carry the new token', () async {
      final renewal = Completer<void>();
      api.renewAccess = () => renewal.future;
      final request = api.deleteDeck('deck').then<Object?>((_) => null, onError: (Object error) => error);
      await Future<void>.delayed(Duration.zero);
      expect(http.requests, isEmpty);
      token = 'new';
      renewal.complete();
      await request;
      expect(http.requests.single.headers['Authorization'], 'Bearer new');
    });

    test('stop waiting when the session closes', () async {
      api.renewAccess = () => Completer<void>().future;
      final request = api.deleteDeck('deck');
      final failed = expectLater(request, throwsA(isA<RequestException>()));
      api.close();
      await failed;
      expect(http.requests, isEmpty);
    });

    test('do not report a rejection of a token that was already replaced', () async {
      var reported = 0;
      http.status = 401;
      api.onUnauthorized = () => reported++;
      http.onRequest = (_) => token = 'new';
      await expectLater(api.deleteDeck('deck'), throwsA(isA<ApiException>()));
      expect(reported, 0);
      await expectLater(api.deleteDeck('deck'), throwsA(isA<ApiException>()));
      expect(reported, 1);
    });

    test('do not report a late rejection of a diagnostic report either', () async {
      var reported = 0;
      http.status = 401;
      api.onUnauthorized = () => reported++;
      http.onRequest = (_) => token = 'new';
      final report = DiagnosticReport.fromJson(loadFixture('diagnostic-report.json'));
      await expectLater(api.sendDiagnostic(report, CancelToken()), throwsA(isA<RequestException>()));
      expect(reported, 0);
      await expectLater(api.sendDiagnostic(report, CancelToken()), throwsA(isA<RequestException>()));
      expect(reported, 1);
    });
  });

  testWidgets('an open page and what was typed survive the renewal', (tester) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Consumer(
            builder: (context, ref, _) => Scaffold(key: ObjectKey(ref.watch(sessionProvider)), body: const TextField()),
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'Half written');
    clock.advance(const Duration(seconds: 61));
    await tester.runAsync(() => sessions.freshAccess(session)!);
    await tester.pumpAndSettle();
    expect(find.text('Half written'), findsOneWidget);
  });
}
