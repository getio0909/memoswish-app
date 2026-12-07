import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/presentation/providers.dart';

import '../support/fakes.dart';

class SlowStore extends MemorySessionStore {
  final began = Completer<void>();
  final release = Completer<void>();
  @override
  Future<void> saveSession(Session session) async {
    if (!began.isCompleted) began.complete();
    await release.future;
    await super.saveSession(session);
  }
}

void main() {
  Session session() => Session(
    mode: ConnectionMode.selfHosted,
    baseUrl: 'https://learn.example',
    serverInfo: ServerInfo.fromJson(loadFixture('server-info.json')),
    accessToken: 'jwt',
  );
  test('expired-session cleanup finishes before a new session is saved', () async {
    final expired = Session(
      mode: ConnectionMode.selfHosted,
      baseUrl: 'https://learn.example',
      serverInfo: session().serverInfo,
      accessToken: 'old-jwt',
      expiresAt: DateTime.utc(2000),
    );
    final store = SlowClearStore(expired);
    final container = ProviderContainer(overrides: [sessionStoreProvider.overrideWithValue(store)]);
    addTearDown(container.dispose);
    expect(container.read(sessionProvider), isNull);
    await store.began.future;
    final connecting = container.read(sessionProvider.notifier).connect(session());
    store.release.complete();
    await connecting;
    expect(store.session!.accessToken, 'jwt');
    expect(container.read(sessionProvider)!.accessToken, 'jwt');
  });
  test('logout during secure write cannot resurrect authenticated session', () async {
    final store = SlowStore();
    final container = ProviderContainer(overrides: [sessionStoreProvider.overrideWithValue(store)]);
    addTearDown(container.dispose);
    final controller = container.read(sessionProvider.notifier);
    final connecting = controller.connect(session());
    await store.began.future;
    final logout = controller.logout();
    expect(container.read(sessionProvider), isNull);
    store.release.complete();
    await Future.wait([connecting, logout]);
    expect(container.read(sessionProvider), isNull);
    expect(store.session, isNull);
  });
  test('cancelled login during secure write removes newly saved credentials', () async {
    final store = SlowStore();
    var valid = true;
    final container = ProviderContainer(overrides: [sessionStoreProvider.overrideWithValue(store)]);
    addTearDown(container.dispose);
    final connecting = container.read(sessionProvider.notifier).connect(session(), stillValid: () => valid);
    await store.began.future;
    valid = false;
    store.release.complete();
    await connecting;
    expect(container.read(sessionProvider), isNull);
    expect(store.session, isNull);
  });
}

class SlowClearStore extends MemorySessionStore {
  SlowClearStore(Session session) : super(session: session);
  final began = Completer<void>();
  final release = Completer<void>();
  @override
  Future<void> clearSession() async {
    if (!began.isCompleted) began.complete();
    await release.future;
    await super.clearSession();
  }
}
