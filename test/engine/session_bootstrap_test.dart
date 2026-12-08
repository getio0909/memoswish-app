import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/engine/auth/session_bootstrap.dart';

import '../support/fakes.dart';
import '../support/session_fakes.dart' show opaque;

void main() {
  final clock = FakeClock();
  ServerInfo info({bool opaque = false, String version = '2.7.0'}) => ServerInfo.fromJson({
    ...loadFixture('server-info.json'),
    'mode': 'multi_tenant',
    'opaque_sessions': opaque,
    'protocol_version': version,
  });
  Session legacy() => Session(
    mode: ConnectionMode.selfHosted,
    baseUrl: 'https://learn.example',
    serverInfo: info(),
    accessToken: 'jwt',
    user: const UserProfile(userId: 'a', tenantId: 'one', displayName: 'A', role: 'member'),
  );
  test('legacy compatibility stops at the exact fixed deployment cutoff', () {
    expect(legacySessionAllowed(DateTime.fromMillisecondsSinceEpoch(999, isUtc: true), cutoff: 1), true);
    expect(legacySessionAllowed(DateTime.fromMillisecondsSinceEpoch(1000, isUtc: true), cutoff: 1), false);
    expect(legacySessionAllowed(clock.nowUtc(), cutoff: 0), true);
  });
  test('server upgrade forces interactive migration and preserves scoped snapshots', () async {
    final store = MemorySessionStore(session: legacy());
    final scope = AccountScope.fromSession(legacy());
    await store.saveCachedFeedPage(
      FeedPage.fromJson(loadFixture('feed-page.json')),
      scope: scope,
      acquiredAt: clock.nowUtc(),
    );
    final reason = await prepareStoredSession(store: store, fetchInfo: (_) async => info(opaque: true), clock: clock);
    expect(reason, isA<ReauthenticationException>());
    expect(store.session, isNull);
    expect(store.loadCachedFeedPage(scope: scope), isNotNull);
  });
  test('remote single-user HTTP restoration needs no credentials or discovery', () async {
    final saved = Session(
      mode: ConnectionMode.selfHosted,
      baseUrl: 'http://learn.example',
      serverInfo: ServerInfo.fromJson(loadFixture('server-info.json')),
    );
    final store = MemorySessionStore(session: saved);
    expect(
      await prepareStoredSession(store: store, clock: clock, fetchInfo: (_) => fail('Unexpected discovery')),
      isNull,
    );
    expect(store.session, same(saved));
  });
  for (final saved in [legacy(), opaque(clock, workspace: true), opaque(clock, workspace: true, expired: true)]) {
    test(
      'remote HTTP restoration clears credentials and preserves their original scope (opaque=${saved.isOpaque}, expired=${saved.isExpired(clock.nowUtc())})',
      () async {
        final session = Session.fromJson({...saved.toJson(), 'base_url': 'http://learn.example'});
        final scope = AccountScope.fromSession(session);
        final store = MemorySessionStore(session: session);
        await store.saveCachedFeedPage(
          FeedPage.fromJson(loadFixture('feed-page.json')),
          scope: scope,
          acquiredAt: clock.nowUtc(),
        );
        final reason = await prepareStoredSession(
          store: store,
          clock: clock,
          fetchInfo: (_) => fail('Unexpected discovery'),
        );
        expect(reason, isA<CredentialTransportException>());
        expect(store.session, isNull);
        expect(store.loadCachedFeedPage(scope: scope), isNotNull);
        expect(store.loadCachedFeedPage(scope: AccountScope.fromSession(saved)), isNull);
      },
    );
  }
  test('old server legacy flow survives until cutoff, incompatible majors never activate', () async {
    final store = MemorySessionStore(session: legacy());
    expect(await prepareStoredSession(store: store, fetchInfo: (_) async => info(), clock: clock), isNull);
    expect(store.session!.accessToken, 'jwt');
    expect(
      await prepareStoredSession(
        store: store,
        fetchInfo: (_) async => info(version: '3.0.0'),
        clock: clock,
      ),
      isA<IncompatibleServerException>(),
    );
    expect(store.session, isNull);
  });
  test('unknown envelope or mixed account/family profile is rejected from stored bytes', () {
    final saved = opaque(clock, workspace: true).toJson();
    expect(() => Session.fromJson({...saved, 'connection_version': 99}), throwsFormatException);
    final mixed = jsonDecode(jsonEncode(saved)) as Map<String, dynamic>;
    ((mixed['workspace_credentials'] as Map)['response'] as Map)['session_id'] = 'another-family';
    expect(() => Session.fromJson(mixed), throwsFormatException);
  });
}
