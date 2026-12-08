import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/bootstrap.dart';
import 'package:memoswish/data/storage/learning_database.dart';
import 'package:memoswish/data/storage/learning_outbox.dart';
import 'package:memoswish/data/storage/prefs_stores.dart';
import 'package:memoswish/data/storage/secure_session_store.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/presentation/appearance/appearance_controller.dart';
import 'package:memoswish/presentation/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fakes.dart';
import '../support/session_fakes.dart';
import 'secure_session_store_test.dart' show MemoryVault;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const native = MethodChannel('com.memoswish.app/edition');
  const secure = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
  const directories = MethodChannel('plugins.flutter.io/path_provider');
  const identity = {
    'edition': 'community',
    'applicationId': 'com.memoswish.app',
    'callbackScheme': 'com.memoswish.app',
    'namespace': '',
  };
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    for (final channel in [native, secure, directories]) {
      messenger.setMockMethodCallHandler(channel, null);
    }
  });

  test('native mismatch or missing bridge fails before vault access and legacy migration', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final legacy = jsonEncode(opaque(FakeClock()).toJson());
    SharedPreferences.setMockInitialValues({'ltk.session.v1': legacy});
    final prefs = await SharedPreferences.getInstance();
    var vaultCalls = 0;
    messenger.setMockMethodCallHandler(secure, (_) async {
      vaultCalls++;
      return null;
    });
    for (final field in identity.keys) {
      messenger.setMockMethodCallHandler(native, (_) async => {...identity, field: 'wrong'});
      await expectLater(prepareMemoswish(), throwsStateError);
      expect(vaultCalls, 0);
      expect(prefs.getString('ltk.session.v1'), legacy);
    }
    messenger.setMockMethodCallHandler(native, null);
    await expectLater(prepareMemoswish(), throwsA(isA<MissingPluginException>()));
    expect(vaultCalls, 0);
    expect(prefs.getString('ltk.session.v1'), legacy);
  });

  test('main app identity and original vault options on Android and iOS', () async {
    messenger.setMockMethodCallHandler(native, (_) async => identity);
    final options = <Map<String, String>>[];
    messenger.setMockMethodCallHandler(secure, (call) async {
      final args = Map<String, Object?>.from(call.arguments as Map);
      expect(args['key'], 'ltk.secure_session.v1');
      options.add(Map<String, String>.from(args['options']! as Map));
      return null;
    });
    for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
      debugDefaultTargetPlatformOverride = platform;
      await validateNativeIdentity(platform);
      await PlatformCredentialVault().read();
    }
    expect(options[0], containsPair('storageNamespace', ''));
    expect(options[0], containsPair('resetOnError', 'false'));
    expect(options[1], containsPair('accountName', 'flutter_secure_storage_service'));
    expect(options[1], containsPair('synchronizable', 'false'));
    expect(options[1], containsPair('accessibility', 'unlocked_this_device'));
  });

  test('boot restores the main app session, preferences, cache and durable queue', () async {
    final clock = FakeClock();
    final session = opaque(clock, workspace: true);
    final scope = AccountScope.fromSession(session);
    final hash = scopeKey(scope);
    final unfiltered = sha256.convert(utf8.encode('""'));
    final page = loadFixture('feed-page.json');
    final feedback = QueuedFeedback(
      sessionId: 'feed-session',
      event: FeedbackBatch.fromJson(loadFixture('feedback-batch.json')).events.first,
    );
    final stored = {
      'ltk.client_id': 'existing-installation',
      'ltk.settings.v1': '{"locale":"en"}',
      'ltk.last_server_url': session.baseUrl,
      'ltk.scope.v1.$hash': scope.encoding,
      'ltk.feed_snapshot.v2.$hash.$unfiltered': jsonEncode({
        'version': 3,
        'origin': 'live',
        'scope': scope.encoding,
        'deck_id': null,
        'limit': 10,
        'acquired_at': DateTime.utc(2026).toIso8601String(),
        'page': page,
      }),
      'ltk.feedback_queue.v2.$hash': jsonEncode({
        'scope': scope.encoding,
        'items': [feedback.toJson()],
      }),
      'appearance.v1': '{"mode":"light"}',
      'background-picker-scope': scope.encoding,
      'edition.commercial.ltk.client_id': 'foreign-installation',
    };
    SharedPreferences.setMockInitialValues(stored);
    final support = await Directory.systemTemp.createTemp('memoswish-upgrade-');
    addTearDown(() => support.delete(recursive: true));
    final previous = await LearningDatabase.open('${support.path}/learntok-community-learning.sqlite');
    await SqlLearningOutbox(previous, scope).enqueue(feedback);
    await previous.close();
    final asset = await File('${support.path}/learntok_assets/scoped-v2/$hash/kept').create(recursive: true);
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    messenger.setMockMethodCallHandler(native, (_) async => identity);
    messenger.setMockMethodCallHandler(directories, (_) async => support.path);
    messenger.setMockMethodCallHandler(secure, (call) async {
      expect(call.method, 'read');
      final args = Map<String, Object?>.from(call.arguments as Map);
      expect(args['key'], 'ltk.secure_session.v1');
      return jsonEncode({'credential_store_version': 1, 'session': session.toJson(), 'pending_revocations': []});
    });
    final root = await prepareMemoswish() as ProviderScope;
    final container = ProviderContainer(overrides: [...root.overrides, clockProvider.overrideWithValue(clock)]);
    addTearDown(container.dispose);
    final db = container.read(learningDatabaseProvider);
    addTearDown(db.close);
    final store = container.read(sessionStoreProvider);
    final prefs = container.read(sharedPreferencesProvider);
    expect(store.loadSession()!.toJson(), session.toJson());
    expect(container.read(sessionProvider)?.toJson(), session.toJson());
    expect(store.clientId(), 'existing-installation');
    expect(store.loadSettings().locale, 'en');
    expect(store.lastServerUrl(), session.baseUrl);
    expect(store.loadCachedFeedPage(scope: scope)?.page.toJson(), FeedPage.fromJson(page).toJson());
    final otherServer = AccountScope(
      server: 'https://example.com/elsewhere',
      tenantId: scope.tenantId,
      userId: scope.userId,
    );
    expect(store.loadCachedFeedPage(scope: otherServer), isNull);
    expect((await PrefsFeedbackQueueStore(prefs, scope: scope).load()).single.toJson(), feedback.toJson());
    expect((await SqlLearningOutbox(db, scope).load()).single.toJson(), feedback.toJson());
    expect(container.read(assetCacheDirectoryProvider).path, '${support.path}/learntok_assets');
    expect(await asset.exists(), isTrue);
    final appearance = container.read(appearanceStoreProvider);
    expect(appearance.read()['mode'], 'light');
    expect(appearance.pendingScope, scope.encoding);
    expect((await appearance.directory()).path, '${support.path}/learntok-community-backgrounds');
    expect(container.read(socialLoginProvider).callbackUri, 'com.memoswish.app:/auth/callback');
    expect(prefs.getKeys(), unorderedEquals(stored.keys));
    expect(prefs.getString('edition.commercial.ltk.client_id'), 'foreign-installation');
  });

  test('interrupted plaintext migration preserves original keys until secure write succeeds', () async {
    final session = opaque(FakeClock(), workspace: true);
    final raw = jsonEncode(session.toJson());
    SharedPreferences.setMockInitialValues({'ltk.session.v1': raw, 'ltk.client_id': 'existing-installation'});
    final prefs = await SharedPreferences.getInstance();
    final vault = MemoryVault()..fail = true;
    await expectLater(SecureSessionStore(prefs, vault).initialize(), throwsStateError);
    expect(prefs.getString('ltk.session.v1'), raw);
    vault.fail = false;
    final upgraded = SecureSessionStore(prefs, vault);
    await upgraded.initialize();
    expect(upgraded.loadSession()!.toJson(), session.toJson());
    expect(upgraded.clientId(), 'existing-installation');
    expect(prefs.containsKey('ltk.session.v1'), isFalse);
  });
}
