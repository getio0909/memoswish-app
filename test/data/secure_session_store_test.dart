import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/data/storage/prefs_stores.dart';
import 'package:memoswish/data/storage/secure_session_store.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fakes.dart';
import '../support/session_fakes.dart';

class MemoryVault implements CredentialVault {
  String? value;
  bool fail = false;
  int writes = 0;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String value) async {
    if (fail) throw StateError('Secure storage unavailable');
    writes++;
    this.value = value;
  }

  @override
  Future<void> delete() async {
    value = null;
  }
}

void main() {
  late Session session;
  setUp(() {
    session = Session(
      mode: ConnectionMode.selfHosted,
      baseUrl: 'https://learn.example',
      serverInfo: ServerInfo.fromJson(loadFixture('server-info.json')),
      accessToken: 'private-jwt',
    );
  });
  test('a legacy workspace denial holds the account and clears from another workspace', () async {
    final a = AccountScope(server: 'https://example.com', tenantId: 'one', userId: 'member');
    final b = AccountScope(server: a.server, tenantId: 'two', userId: a.userId);
    final otherAccount = AccountScope(server: a.server, tenantId: a.tenantId, userId: 'other');
    final otherServer = AccountScope(server: 'https://example.com/other', tenantId: a.tenantId, userId: a.userId);
    SharedPreferences.setMockInitialValues({
      'flutter.ltk.scope.v1.${scopeKey(a)}': a.encoding,
      'flutter.ltk.study_policy_denied.v1.${scopeKey(a)}': true,
    });
    final prefs = await SharedPreferences.getInstance();
    final store = PrefsSessionStore(prefs);
    expect(store.cachedStudyDenied(b), isTrue);
    expect(store.cachedStudyDenied(otherAccount), isFalse);
    expect(store.cachedStudyDenied(otherServer), isFalse);
    await store.saveCachedStudyDecision(b, denied: false);
    expect(store.cachedStudyDenied(a), isFalse);
    expect(store.cachedStudyDenied(b), isFalse);

    await store.saveCachedStudyDecision(b, denied: true);
    await prefs.reload();
    final restarted = PrefsSessionStore(prefs);
    expect(restarted.cachedStudyDenied(a), isTrue);
    expect(restarted.cachedStudyDenied(b), isTrue);
    expect(restarted.cachedStudyDenied(otherAccount), isFalse);
    expect(restarted.cachedStudyDenied(otherServer), isFalse);
  });

  test('pending revocations survive current save clear and restart from secure bytes', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final vault = MemoryVault();
    final store = SecureSessionStore(prefs, vault);
    await store.initialize();
    final pending = opaque(FakeClock(), account: 'b');
    await Future.wait([
      store.savePendingRevocations([pending]),
      store.saveSession(opaque(FakeClock())),
      store.clearSession(),
    ]);
    expect(store.loadSession(), isNull);
    expect(prefs.getKeys(), isEmpty);
    final restarted = SecureSessionStore(prefs, MemoryVault()..value = vault.value);
    await restarted.initialize();
    expect(restarted.loadSession(), isNull);
    expect(restarted.loadPendingRevocations().single.toJson(), pending.toJson());
    await restarted.savePendingRevocations([]);
    expect(restarted.loadPendingRevocations(), isEmpty);
    expect(await restarted.vault.read(), isNull);
  });
  test('failed pending replacement preserves previous secure ownership', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final vault = DeleteFaultVault()..failDelete = false;
    final store = SecureSessionStore(prefs, vault);
    await store.initialize();
    final pending = opaque(FakeClock(), account: 'b');
    await store.savePendingRevocations([pending]);
    vault.failDelete = true;
    await expectLater(store.savePendingRevocations([]), throwsStateError);
    expect(store.loadPendingRevocations().single.toJson(), pending.toJson());
    final restarted = SecureSessionStore(prefs, MemoryVault()..value = vault.value);
    await restarted.initialize();
    expect(restarted.loadPendingRevocations().single.toJson(), pending.toJson());
  });
  test('one-time migration removes plaintext only after durable secure write', () async {
    SharedPreferences.setMockInitialValues({PrefsKeys.session: jsonEncode(session.toJson())});
    final prefs = await SharedPreferences.getInstance();
    final vault = MemoryVault();
    final store = SecureSessionStore(prefs, vault);
    await store.initialize();
    expect(store.loadSession()!.accessToken, 'private-jwt');
    expect(prefs.containsKey(PrefsKeys.session), false);
    expect(vault.value, contains('private-jwt'));
    await SecureSessionStore(prefs, vault).initialize();
    expect(vault.writes, 1);
  });
  test('failed migration preserves recoverable legacy data and exposes no session', () async {
    SharedPreferences.setMockInitialValues({PrefsKeys.session: jsonEncode(session.toJson())});
    final prefs = await SharedPreferences.getInstance();
    final vault = MemoryVault()..fail = true;
    final store = SecureSessionStore(prefs, vault);
    await expectLater(store.initialize(), throwsStateError);
    expect(store.loadSession(), isNull);
    expect(prefs.containsKey(PrefsKeys.session), true);
    // 初始化失败的实例不会进入应用依赖总装。
    expect(vault.value, isNull);
    vault.fail = false;
    await store.initialize();
    expect(store.loadSession()!.accessToken, 'private-jwt');
  });
  test('secure copy wins after interruption and removes leftover plaintext', () async {
    SharedPreferences.setMockInitialValues({PrefsKeys.session: jsonEncode(session.toJson())});
    final prefs = await SharedPreferences.getInstance();
    final vault = MemoryVault()..value = jsonEncode(session.toJson()..['access_token'] = 'new');
    final store = SecureSessionStore(prefs, vault);
    await store.initialize();
    expect(store.loadSession()!.accessToken, 'new');
    expect(prefs.containsKey(PrefsKeys.session), false);
  });
  test('login refresh and logout never write JWT to preferences', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final vault = MemoryVault();
    final store = SecureSessionStore(prefs, vault);
    await store.initialize();
    await store.saveSession(session);
    expect(prefs.getKeys(), isNot(contains(PrefsKeys.session)));
    final restarted = SecureSessionStore(prefs, vault);
    await restarted.initialize();
    expect(restarted.loadSession()!.accessToken, 'private-jwt');
    vault.fail = true;
    await expectLater(restarted.saveSession(session), throwsStateError);
    expect(restarted.loadSession()!.accessToken, 'private-jwt');
    await restarted.clearSession();
    expect(restarted.loadSession(), isNull);
    expect(vault.value, isNull);
    await store.saveSettings(const AppSettings(locale: 'en'));
    expect(store.loadSettings().locale, 'en');
  });
  test('corrupt secure cleanup removes plaintext before a failing secure delete', () async {
    SharedPreferences.setMockInitialValues({PrefsKeys.session: jsonEncode(session.toJson())});
    final prefs = await SharedPreferences.getInstance();
    final vault = DeleteFaultVault()..value = 'corrupt';
    final store = SecureSessionStore(prefs, vault);
    await expectLater(store.initialize(), throwsStateError);
    expect(store.loadSession(), isNull);
    expect(prefs.containsKey(PrefsKeys.session), false);
    vault.failDelete = false;
    final restarted = SecureSessionStore(prefs, vault);
    await restarted.initialize();
    expect(restarted.loadSession(), isNull);
  });
  test('corrupt secure session is discarded without restoring old plaintext', () async {
    SharedPreferences.setMockInitialValues({PrefsKeys.session: jsonEncode(session.toJson())});
    final prefs = await SharedPreferences.getInstance();
    final vault = MemoryVault()..value = 'invalid';
    final store = SecureSessionStore(prefs, vault);
    await store.initialize();
    expect(store.loadSession(), isNull);
    expect(vault.value, isNull);
    expect(prefs.containsKey(PrefsKeys.session), false);
  });
  test('a restart picks up what an upgraded server offers, and only for the same server', () async {
    final upgraded = ServerInfo.fromJson({
      ...loadFixture('server-info.json'),
      'features': ['published-decks-v1'],
    });
    for (final (url, applies) in [(session.baseUrl, true), ('https://other.example', false)]) {
      SharedPreferences.setMockInitialValues({
        PrefsKeys.serverInfo: jsonEncode({'url': url, 'info': upgraded.toJson()}),
      });
      final store = SecureSessionStore(
        await SharedPreferences.getInstance(),
        MemoryVault()
          ..value = jsonEncode(session.toJson()..['server_info'] = (upgraded.toJson()..['features'] = <String>[])),
      );
      await store.initialize();
      expect(store.loadSession()!.accessToken, 'private-jwt');
      expect(store.loadSession()!.serverInfo.supportsPublishedDecks, applies);
    }
  });
}

class DeleteFaultVault extends MemoryVault {
  bool failDelete = true;
  @override
  Future<void> delete() async {
    if (failDelete) throw StateError('Secure deletion failed');
    await super.delete();
  }
}
