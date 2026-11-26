import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/bootstrap.dart';
import 'package:memoswish/core/edition.dart';
import 'package:memoswish/data/auth/account_export.dart';
import 'package:memoswish/data/storage/prefs_stores.dart';
import 'package:memoswish/data/storage/secure_session_store.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/presentation/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../engine/account_lifecycle_test.dart' show FakeLifecycleAccount;
import '../support/fakes.dart';
import '../support/session_fakes.dart';
import 'secure_session_store_test.dart' show MemoryVault;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const community = EditionConfiguration.community;
  const commercial = EditionConfiguration.commercial;
  const native = MethodChannel('com.memoswish.app/edition');
  const secure = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    messenger.setMockMethodCallHandler(native, null);
    messenger.setMockMethodCallHandler(secure, null);
  });

  test('flavor selection is strict and desktop is community only', () {
    for (final platform in TargetPlatform.values) {
      expect(resolveEdition(platform: platform), same(community));
      expect(() => resolveEdition(platform: platform, flavor: 'unknown'), throwsStateError);
      expect(
        () => resolveEdition(platform: platform, flavor: 'community', configuredEdition: 'commercial'),
        throwsStateError,
      );
    }
    for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
      expect(resolveEdition(platform: platform, flavor: 'commercial'), same(commercial));
    }
    for (final platform in [TargetPlatform.linux, TargetPlatform.macOS, TargetPlatform.windows]) {
      expect(() => resolveEdition(platform: platform, flavor: 'commercial'), throwsStateError);
    }
    for (final invalid in [
      const EditionConfiguration(
        name: 'private',
        applicationId: 'private.app',
        callbackScheme: 'private',
        namespace: '',
      ),
      const EditionConfiguration(
        name: 'private',
        applicationId: 'private.app',
        callbackScheme: 'private',
        namespace: '../x',
      ),
      const EditionConfiguration(
        name: 'private',
        applicationId: 'com.memoswish.app',
        callbackScheme: 'private',
        namespace: 'private',
      ),
    ]) {
      expect(invalid.validate, throwsStateError);
    }
  });

  test('native mismatch or missing bridge fails before vault access and legacy migration', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final legacy = jsonEncode(opaque(FakeClock()).toJson());
    SharedPreferences.setMockInitialValues({PrefsKeys.session: legacy});
    final prefs = await SharedPreferences.getInstance();
    var vaultCalls = 0;
    messenger.setMockMethodCallHandler(secure, (_) async {
      vaultCalls++;
      return null;
    });
    final identity = {
      'edition': community.name,
      'applicationId': community.applicationId,
      'callbackScheme': community.callbackScheme,
      'namespace': community.namespace,
    };
    for (final field in identity.keys) {
      messenger.setMockMethodCallHandler(native, (_) async => {...identity, field: 'wrong'});
      await expectLater(prepareMemoswish(), throwsStateError);
      expect(vaultCalls, 0);
      expect(prefs.getString(PrefsKeys.session), legacy);
    }
    messenger.setMockMethodCallHandler(native, null);
    await expectLater(prepareMemoswish(), throwsA(isA<MissingPluginException>()));
    expect(vaultCalls, 0);
    expect(prefs.getString(PrefsKeys.session), legacy);
  });

  test('both native identities are accepted on Android and iOS', () async {
    for (final edition in [community, commercial]) {
      messenger.setMockMethodCallHandler(
        native,
        (_) async => {
          'edition': edition.name,
          'applicationId': edition.applicationId,
          'callbackScheme': edition.callbackScheme,
          'namespace': edition.namespace,
        },
      );
      await validateNativeEdition(edition, TargetPlatform.android);
      await validateNativeEdition(edition, TargetPlatform.iOS);
    }
  });

  test('same account keeps separate vaults, preferences, queues, snapshots and export paths', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final vaultBytes = <String, String>{};
    final keys = <String>{};
    messenger.setMockMethodCallHandler(secure, (call) async {
      final args = Map<String, Object?>.from(call.arguments as Map);
      final key = args['key']! as String;
      keys.add(key);
      switch (call.method) {
        case 'read':
          return vaultBytes[key];
        case 'write':
          vaultBytes[key] = args['value']! as String;
          return null;
        case 'delete':
          vaultBytes.remove(key);
          return null;
        default:
          throw StateError('Unexpected vault operation');
      }
    });
    final stores = [
      for (final edition in [community, commercial])
        SecureSessionStore(prefs, PlatformCredentialVault(edition: edition), prefix: edition.preferencePrefix),
    ];
    final session = opaque(FakeClock(), workspace: true);
    final scope = AccountScope.fromSession(session);
    final page = FeedPage.fromJson(loadFixture('feed-page.json'));
    final feedback = QueuedFeedback(
      sessionId: 'feed-session',
      event: FeedbackBatch.fromJson(loadFixture('feedback-batch.json')).events.first,
    );
    final queues = [
      for (final edition in [community, commercial])
        PrefsFeedbackQueueStore(prefs, scope: scope, prefix: edition.preferencePrefix),
    ];
    for (var i = 0; i < stores.length; i++) {
      await stores[i].initialize();
      await stores[i].saveSession(session);
      await stores[i].saveSettings(AppSettings(locale: i == 0 ? 'zh' : 'en'));
      await stores[i].saveLastServerUrl('https://edition-$i.example');
      await stores[i].saveCachedFeedPage(page, scope: scope, acquiredAt: DateTime.utc(2026));
      await queues[i].save([feedback]);
    }
    expect(stores[0].clientId(), isNot(stores[1].clientId()));
    expect(stores[0].loadSettings().locale, 'zh');
    expect(stores[1].loadSettings().locale, 'en');
    expect(stores[0].lastServerUrl(), 'https://edition-0.example');
    expect(stores[1].lastServerUrl(), 'https://edition-1.example');
    expect(keys, containsAll([community.credentialKey, commercial.credentialKey]));
    for (final edition in [community, commercial]) {
      final restarted = SecureSessionStore(
        prefs,
        PlatformCredentialVault(edition: edition),
        prefix: edition.preferencePrefix,
      );
      await restarted.initialize();
      expect(restarted.loadSession()!.toJson(), session.toJson());
    }
    final roots = <String>[];
    final exports = <String>[];
    for (var i = 0; i < stores.length; i++) {
      final edition = [community, commercial][i];

      final container = ProviderContainer(
        overrides: [
          editionProvider.overrideWithValue(edition),
          sharedPreferencesProvider.overrideWithValue(prefs),
          sessionStoreProvider.overrideWithValue(stores[i]),
          assetCacheDirectoryProvider.overrideWithValue(Directory('/support/${edition.assetDirectoryName}')),
        ],
      );
      roots.add(container.read(assetCacheDirectoryProvider).path);
      expect(roots.last, '/support/${edition.assetDirectoryName}');
      exports.add(container.read(fileAccountExportProvider).fileName);
      expect(container.read(socialLoginProvider).callbackUri, edition.returnUri);
      container.dispose();
    }
    expect(roots[0], isNot(roots[1]));
    expect(exports[0], isNot(exports[1]));
    await stores[1].clearSession();
    await stores[1].eraseCachedData(scope);
    await queues[1].erase();
    expect(stores[1].loadSession(), isNull);
    expect(stores[1].loadCachedFeedPage(scope: scope), isNull);
    expect(await queues[1].load(), isEmpty);
    expect(stores[0].loadSession(), isNotNull);
    expect(stores[0].loadCachedFeedPage(scope: scope), isNotNull);
    expect(await queues[0].load(), hasLength(1));
  });

  test(
    'community upgrade preserves legacy settings and retries interrupted migration without commercial adoption',
    () async {
      final session = opaque(FakeClock(), workspace: true);
      final raw = jsonEncode(session.toJson());
      SharedPreferences.setMockInitialValues({
        PrefsKeys.session: raw,
        PrefsKeys.clientId: 'existing-installation',
        PrefsKeys.settings: jsonEncode(const AppSettings(locale: 'en').toJson()),
        PrefsKeys.lastServerUrl: session.baseUrl,
      });
      final prefs = await SharedPreferences.getInstance();
      final privateStore = SecureSessionStore(prefs, MemoryVault(), prefix: commercial.preferencePrefix);
      await privateStore.initialize();
      expect(privateStore.loadSession(), isNull);
      expect(privateStore.clientId(), isNot('existing-installation'));
      expect(prefs.getString(PrefsKeys.session), raw);
      final vault = MemoryVault()..fail = true;
      await expectLater(SecureSessionStore(prefs, vault).initialize(), throwsStateError);
      expect(prefs.getString(PrefsKeys.session), raw);
      vault.fail = false;
      final upgraded = SecureSessionStore(prefs, vault);
      await upgraded.initialize();
      expect(upgraded.loadSession()!.toJson(), session.toJson());
      expect(upgraded.clientId(), 'existing-installation');
      expect(upgraded.loadSettings().locale, 'en');
      expect(upgraded.lastServerUrl(), session.baseUrl);
      expect(prefs.containsKey(PrefsKeys.session), false);
      expect(community.assetDirectoryName, 'learntok_assets');
      expect(community.credentialKey, 'ltk.secure_session.v1');
    },
  );

  test('commercial account erasure preserves community files and stored account data', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final clock = FakeClock();
    final session = opaque(clock, workspace: true);
    final scope = AccountScope.fromSession(session);
    final directory = await Directory.systemTemp.createTemp('ltk-edition-erasure-');
    addTearDown(() => directory.delete(recursive: true));
    final publicStore = SecureSessionStore(prefs, MemoryVault());
    final privateStore = SecureSessionStore(prefs, MemoryVault(), prefix: commercial.preferencePrefix);
    final page = FeedPage.fromJson(loadFixture('feed-page.json'));
    for (final store in [publicStore, privateStore]) {
      await store.initialize();
      await store.saveSession(session);
      await store.saveCachedFeedPage(page, scope: scope, acquiredAt: DateTime.utc(2026));
    }
    final publicFile = File('${directory.path}/${community.exportPrefix}-${scopeKey(scope)}.json');
    final privateFile = File('${directory.path}/${commercial.exportPrefix}-${scopeKey(scope)}.json');
    await publicFile.writeAsString('public');
    await privateFile.writeAsString('private');
    final publicAsset = File('${directory.path}/${community.assetDirectoryName}/scoped-v2/${scopeKey(scope)}/owned');
    final privateAsset = File('${directory.path}/${commercial.assetDirectoryName}/scoped-v2/${scopeKey(scope)}/owned');
    for (final file in [publicAsset, privateAsset]) {
      await file.parent.create(recursive: true);
      await file.writeAsString('asset');
    }
    final destination = FileAccountExport(
      share: (_) async {},
      fileName: privateFile.uri.pathSegments.last,
      documentsDirectory: () async => directory,
      cacheDirectory: () async => directory,
      temporaryDirectory: () async => directory,
    );
    final container = ProviderContainer(
      overrides: [
        editionProvider.overrideWithValue(commercial),
        clockProvider.overrideWithValue(clock),
        sharedPreferencesProvider.overrideWithValue(prefs),
        sessionStoreProvider.overrideWithValue(privateStore),
        accountRepositoryProvider.overrideWithValue(FakeLifecycleAccount()..status = 204),
        accountExportDestinationProvider.overrideWithValue(destination),
        assetCacheDirectoryProvider.overrideWithValue(Directory('${directory.path}/${commercial.assetDirectoryName}')),
      ],
    );
    addTearDown(container.dispose);
    final result = await container
        .read(accountActionsProvider)
        .closeAccount(const CloseAccountRequest(confirmedUserId: 'a', confirmedExclusiveWorkspaces: []));
    expect(result.status, 204);
    expect(result.localCleanupFailed, false);
    expect(privateStore.loadSession(), isNull);
    expect(privateStore.loadCachedFeedPage(scope: scope), isNull);
    expect(await privateFile.exists(), false);
    expect(await privateAsset.exists(), false);
    expect(publicStore.loadSession()!.toJson(), session.toJson());
    expect(publicStore.loadCachedFeedPage(scope: scope), isNotNull);
    expect(await publicFile.readAsString(), 'public');
    expect(await publicAsset.readAsString(), 'asset');
  });

  test('late commercial refresh after logout cannot restore either edition', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final clock = FakeClock();
    final publicStore = SecureSessionStore(prefs, MemoryVault());
    final privateStore = SecureSessionStore(prefs, MemoryVault(), prefix: commercial.preferencePrefix);
    await publicStore.initialize();
    await privateStore.initialize();
    final original = opaque(clock);
    await publicStore.saveSession(original);
    await privateStore.saveSession(original);
    final began = Completer<void>();
    final response = Completer<SessionResponse>();
    final network = SessionNetwork()
      ..rotate = (_) {
        began.complete();
        return response.future;
      };
    final container = ProviderContainer(
      overrides: [
        editionProvider.overrideWithValue(commercial),
        clockProvider.overrideWithValue(clock),
        sharedPreferencesProvider.overrideWithValue(prefs),
        sessionStoreProvider.overrideWithValue(privateStore),
        apiFactoryProvider.overrideWithValue(
          (baseUrl, {accessToken, mode = ConnectionMode.selfHosted}) =>
              SessionApi(network, baseUrl: baseUrl, accessToken: accessToken, mode: mode),
        ),
      ],
    );
    addTearDown(container.dispose);
    final controller = container.read(sessionProvider.notifier);
    final refreshing = controller.refreshSession();
    await began.future;
    final logout = controller.logout();
    response.complete(credential('commercial-successor'));
    await Future.wait([refreshing, logout]);
    expect(network.revocations, [('Bearer access-commercial-successor', false)]);
    expect(container.read(sessionProvider), isNull);
    expect(privateStore.loadSession(), isNull);
    expect(publicStore.loadSession()!.toJson(), original.toJson());
    final publicRestart = SecureSessionStore(prefs, publicStore.vault);
    final privateRestart = SecureSessionStore(prefs, privateStore.vault, prefix: commercial.preferencePrefix);
    await publicRestart.initialize();
    await privateRestart.initialize();
    expect(publicRestart.loadSession()!.toJson(), original.toJson());
    expect(privateRestart.loadSession(), isNull);
  });

  test('native vault options preserve community service and isolate commercial storage', () async {
    final options = <Map<String, String>>[];
    messenger.setMockMethodCallHandler(secure, (call) async {
      final args = Map<String, Object?>.from(call.arguments as Map);
      options.add(Map<String, String>.from(args['options']! as Map));
      return null;
    });
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    await PlatformCredentialVault().read();
    await PlatformCredentialVault(edition: commercial).read();
    expect(options[0]['storageNamespace'], '');
    expect(options[1]['storageNamespace'], 'commercial');
    expect(options[0]['resetOnError'], 'false');
    expect(options[1]['resetOnError'], 'false');
    options.clear();
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    await PlatformCredentialVault().read();
    await PlatformCredentialVault(edition: commercial).read();
    expect(options[0]['accountName'], 'flutter_secure_storage_service');
    expect(options[1]['accountName'], 'learntok.commercial');
    expect(options[0]['synchronizable'], 'false');
    expect(options[1]['synchronizable'], 'false');
  });

  test('corrupt commercial envelope cannot clear or adopt community credentials', () async {
    final raw = jsonEncode(opaque(FakeClock()).toJson());
    SharedPreferences.setMockInitialValues({PrefsKeys.session: raw});
    final prefs = await SharedPreferences.getInstance();
    final vault = MemoryVault()..value = '{invalid';
    final store = SecureSessionStore(prefs, vault, prefix: commercial.preferencePrefix);
    await store.initialize();
    expect(store.loadSession(), isNull);
    expect(vault.value, isNull);
    expect(prefs.getString(PrefsKeys.session), raw);
  });

  test('edition ownership registry cannot discover sibling edition scopes', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final target = AccountScope.fromSession(opaque(FakeClock(), workspace: true));
    final sibling = AccountScope.fromEncoding(target.encoding.replaceAll('one', 'two'));
    final publicRegistry = PrefsScopeRegistry(prefs);
    final privateRegistry = PrefsScopeRegistry(prefs, prefix: commercial.preferencePrefix);
    await publicRegistry.remember(sibling);
    expect(privateRegistry.knownScopes(target), {target});
    await privateRegistry.remember(sibling);
    await publicRegistry.forget(sibling);
    expect(publicRegistry.knownScopes(target), {target});
    expect(privateRegistry.knownScopes(target), {target, sibling});
  });
}
