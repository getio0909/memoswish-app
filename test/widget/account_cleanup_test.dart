import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/data/auth/account_export.dart';
import 'package:memoswish/data/storage/prefs_stores.dart';
import 'package:memoswish/data/storage/secure_session_store.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/presentation/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fakes.dart';
import '../support/provider_lifecycle.dart';
import '../support/session_fakes.dart';

class CleanupVault implements CredentialVault {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String value) async => this.value = value;
  @override
  Future<void> delete() async => value = null;
}

class CleanupApi extends MemoswishApi {
  CleanupApi({required super.baseUrl, super.accessToken});
  Future<int>? closeResponse;
  Future<int>? workspaceResponse;
  final workspaceBegan = Completer<void>();
  @override
  Future<int> leaveWorkspace(WorkspaceConfirmation request) {
    workspaceBegan.complete();
    return workspaceResponse ?? Future.value(204);
  }

  @override
  Future<int> deleteWorkspace(WorkspaceConfirmation request) {
    workspaceBegan.complete();
    return workspaceResponse ?? Future.value(204);
  }

  @override
  Future<int> closeAccount(CloseAccountRequest request) => closeResponse ?? Future.value(204);
  final began = Completer<void>();
  final release = Completer<void>();
  final payload = <String, Object?>{
    'metadata': {'subject': 'private-subject'},
    'assets': ['complete-asset-bytes'],
  };

  @override
  Future<Map<String, Object?>> exportAccountData() async => payload;
  @override
  Future<int> eraseAccount() async => 204;
  @override
  Future<AuthResponse> refreshToken() async => AuthResponse.fromJson(loadFixture('auth-response.json'));
  @override
  Future<void> download(Uri url, String savePath, {int? expectedBytes}) async {
    began.complete();
    await release.future;
    // 模拟响应头晚到后 Dio 创建父目录的行为。
    final file = File(savePath);
    await file.parent.create(recursive: true);
    await file.writeAsBytes([1, 2, 3]);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late Directory documents;
  late Directory cache;
  late Directory temporary;
  late ProviderContainer container;
  late List<CleanupApi> apis;
  late FileAccountExport destination;
  late File shareCopy;
  late int sharesDismissed;
  late bool scopedExports;
  late bool failCapturedExportCleanup;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('ltk-production-cleanup-');
    documents = await Directory('${root.path}/documents').create();
    cache = await Directory('${root.path}/cache').create();
    temporary = await Directory('${root.path}/temporary').create();
    shareCopy = File('${cache.path}/share_plus/learntok-account-export.json');
    sharesDismissed = 0;
    scopedExports = false;
    failCapturedExportCleanup = false;
    destination = FileAccountExport(
      documentsDirectory: () async => documents,
      cacheDirectory: () async => cache,
      temporaryDirectory: () async => temporary,
      share: (path) async {
        // 模拟锁定版本 share_plus 的应用内缓存行为，然后关闭选择器。
        await shareCopy.parent.create(recursive: true);
        await File(path).copy(shareCopy.path);
        sharesDismissed++;
      },
    );
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final auth = AuthResponse.fromJson(loadFixture('auth-response.json'));
    final session = Session(
      mode: ConnectionMode.selfHosted,
      baseUrl: 'https://learn.example',
      serverInfo: ServerInfo.fromJson({...loadFixture('server-info.json'), 'protocol_version': '2.5.0'}),
      accessToken: 'old-jwt',
      user: auth.user,
    );
    final secureStore = SecureSessionStore(prefs, CleanupVault());
    await secureStore.initialize();
    await secureStore.saveSession(session);
    apis = [];
    container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        sessionStoreProvider.overrideWith((ref) => scopedExports ? secureStore : MemorySessionStore(session: session)),
        assetCacheDirectoryProvider.overrideWithValue(Directory('${cache.path}/assets')),
        fileAccountExportProvider.overrideWith((ref) {
          if (!scopedExports) return destination;
          final scope = ref.watch(accountScopeProvider)!;
          final scoped = FileAccountExport(
            fileName: 'learntok-account-export-${scopeKey(scope)}.json',
            documentsDirectory: () async {
              if (failCapturedExportCleanup && scope.tenantId == 'a') {
                throw const FileSystemException('Export directory unavailable');
              }
              return documents;
            },
            cacheDirectory: () async => cache,
            temporaryDirectory: () async => temporary,
            share: (path) async {
              final source = File(path);
              await Directory('${cache.path}/share_plus').create(recursive: true);
              await source.copy('${cache.path}/share_plus/${source.uri.pathSegments.last}');
            },
          );
          final resources = ref.read(sessionResourcesProvider);
          resources.register(scoped.retire);
          ref.onDispose(() {
            resources.unregister(scoped.retire);
            unawaited(scoped.retire());
          });
          return scoped;
        }),
        apiFactoryProvider.overrideWithValue((baseUrl, {accessToken, mode = ConnectionMode.selfHosted}) {
          final api = CleanupApi(baseUrl: baseUrl, accessToken: accessToken);
          apis.add(api);
          return api;
        }),
      ],
    );
  });
  tearDown(() async {
    await disposeSessionContainer(container);
    if (await root.exists()) await root.delete(recursive: true);
  });

  for (final deleting in [false, true]) {
    for (final cleanupFailure in [false, true]) {
      test('serialized workspace command preserves B deleting=$deleting cleanupFailure=$cleanupFailure', () async {
        scopedExports = true;
        final original = container.read(sessionProvider)!;
        Session session(String tenant) => Session(
          mode: ConnectionMode.selfHosted,
          baseUrl: original.baseUrl,
          serverInfo: ServerInfo.fromJson({...loadFixture('server-info.json'), 'mode': 'multi_tenant'}),
          accessToken: 'token-$tenant',
          user: UserProfile(userId: 'u', tenantId: tenant, displayName: tenant, role: 'owner'),
        );
        final a = session('a');
        final b = session('b');
        final prefs = container.read(sharedPreferencesProvider);
        final copies = <List<File>>[];
        final assets = <File>[];
        for (final current in [a, b]) {
          await container.read(sessionProvider.notifier).connect(current);
          final scope = AccountScope.fromSession(current);
          final fileName = 'learntok-account-export-${scopeKey(scope)}.json';
          // 使用生产账户 provider 的捕获句柄，目录与系统分享以本机临时目录替代。
          await container.read(accountExportDestinationProvider).save({'tenant': scope.tenantId});
          final files = [File('${documents.path}/$fileName'), File('${cache.path}/share_plus/$fileName')];
          for (final directory in [cache, temporary]) {
            files.add(await File('${directory.path}/$fileName').writeAsString('private'));
          }
          await Directory('${temporary.path}/share_plus').create(recursive: true);
          files.add(await File('${temporary.path}/share_plus/$fileName').writeAsString('private'));
          copies.add(files);
          final directory = await Directory('${cache.path}/assets/scoped-v2/${scopeKey(scope)}')
              .create(recursive: true);
          assets.add(await File('${directory.path}/owned.bin').writeAsString('private'));
          await PrefsSessionStore(prefs).saveCachedFeedPage(
            FeedPage.fromJson(loadFixture('feed-page.json')),
            scope: scope,
            acquiredAt: DateTime.utc(2026),
          );
        }
        await container.read(sessionProvider.notifier).connect(a);
        final actions = container.read(accountActionsProvider);
        final response = Completer<int>();
        final api = apis.last;
        api.workspaceResponse = response.future;
        const confirmation = WorkspaceConfirmation(confirmedTenantId: 'a');
        final command = deleting ? actions.deleteWorkspace(confirmation) : actions.leave(confirmation);
        await api.workspaceBegan.future;
        var connected = false;
        final connecting = container.read(sessionProvider.notifier).connect(b).then((_) => connected = true);
        await container.pump();
        expect(connected, false);
        expect(container.read(sessionProvider), same(a));
        failCapturedExportCleanup = cleanupFailure;
        // A 的请求与清理完整结束后，才允许 B 安装。
        response.complete(deleting ? 202 : 204);
        final result = await command;
        await connecting;
        final bActions = container.read(accountActionsProvider);
        expect(result.status, deleting ? 202 : 204);
        expect(result.localCleanupFailed, cleanupFailure);
        for (final file in copies[0]) {
          expect(await file.exists(), cleanupFailure, reason: file.path);
        }
        for (final file in copies[1]) {
          expect(await file.exists(), true, reason: file.path);
        }
        expect(await assets[0].exists(), false);
        expect(await assets[1].exists(), true);
        expect(PrefsSessionStore(prefs).loadCachedFeedPage(scope: AccountScope.fromSession(a)), isNull);
        expect(PrefsSessionStore(prefs).loadCachedFeedPage(scope: AccountScope.fromSession(b)), isNotNull);
        expect(container.read(sessionProvider), same(b));
        expect(container.read(accountActionsProvider), same(bActions));
        await container.read(accountExportDestinationProvider).save({'still': 'writable'});
        await container.read(sessionResourcesProvider).retire();
      });
    }
  }

  test('production export -> dismissed share -> erase deletes every app-owned export copy', () async {
    final actions = container.read(accountActionsProvider);
    await actions.export();
    expect(sharesDismissed, 1);
    expect(await shareCopy.readAsString(), contains('private-subject'));
    final directCacheCopy = await File('${cache.path}/learntok-account-export.json').writeAsString('private');
    final directTemporaryCopy = await File('${temporary.path}/learntok-account-export.json').writeAsString('private');
    final temporaryShareCopy = await Directory('${temporary.path}/share_plus').create();
    await File('${temporaryShareCopy.path}/learntok-account-export.json').writeAsString('private');
    final unrelated = await File('${shareCopy.parent.path}/unrelated.txt').writeAsString('keep');
    final result = await actions.erase();
    expect(result.localCleanupFailed, false);
    expect(result.status, 204);
    expect(container.read(sessionProvider), isNull);
    expect(await File('${documents.path}/learntok-account-export.json').exists(), false);
    expect(await shareCopy.exists(), false);
    expect(await directCacheCopy.exists(), false);
    expect(await directTemporaryCopy.exists(), false);
    expect(await File('${temporaryShareCopy.path}/learntok-account-export.json').exists(), false);
    expect(await unrelated.readAsString(), 'keep');
    await expectLater(destination.save({'late': 'export'}), throwsStateError);
  });

  test('refresh -> erase -> late old download cannot recreate erased assets', () async {
    final targetScope = AccountScope.fromSession(container.read(sessionProvider)!);
    final oldCache = container.read(assetRepositoryProvider);
    const asset = AssetRef(
      key: 'tenants/one/asset.png',
      url: '/assets/one',
      mime: 'image/png',
      bytes: 3,
      sha256: '039058c6f2c0cb492c533b0a4d14ef77cc0f78abccced5287d84a1a2011cfb81',
    );
    final downloading = expectLater(oldCache.fetch(asset), throwsStateError);
    final oldApi = apis.single;
    await oldApi.began.future;
    final retirementBegan = Completer<void>();
    container.read(sessionResourcesProvider).register(() async {
      if (!retirementBegan.isCompleted) retirementBegan.complete();
    });
    var refreshed = false;
    final refreshing = container.read(sessionProvider.notifier).refreshSession().then((_) {
      refreshed = true;
    });
    await retirementBegan.future;
    expect(refreshed, false);
    expect(container.read(sessionProvider), isNull);
    oldApi.release.complete();
    await downloading;
    await refreshing;
    final currentCache = container.read(assetRepositoryProvider);
    expect(identical(currentCache, oldCache), false);
    expect(apis, hasLength(2));
    await expectLater(
      oldCache.fetch(const AssetRef(key: 'late', url: '/late', mime: 'image/png', bytes: 1, sha256: 'late')),
      throwsStateError,
    );
    final actions = container.read(accountActionsProvider);
    var erased = false;
    final erasing = actions.erase().then((result) {
      erased = true;
      return result;
    });
    // 刷新已等待旧世代排空，擦除只移除该范围。
    await container.pump();
    expect(erased, false);
    final result = await erasing;
    expect(result.localCleanupFailed, false);
    expect(container.read(sessionProvider), isNull);
    expect(await Directory('${cache.path}/assets/scoped-v2/${scopeKey(targetScope)}').exists(), false);
    await expectLater(oldCache.fetch(asset), throwsStateError);
    await expectLater(currentCache.fetch(asset), throwsStateError);
    expect(await Directory('${cache.path}/assets/scoped-v2/${scopeKey(targetScope)}').exists(), false);
  });
  test('deleting an account without workspaces also clears copies of its former workspaces', () async {
    final clock = FakeClock();
    final account = opaque(clock);
    final prefs = container.read(sharedPreferencesProvider);
    final registry = PrefsScopeRegistry(prefs);
    AccountScope scope(String tenant, String user) =>
        AccountScope(server: account.baseUrl, tenantId: tenant, userId: user);
    final former = [scope('one', 'a'), scope('two', 'a')];
    final other = scope('one', 'b');
    final files = <AccountScope, File>{};
    for (final known in [...former, other]) {
      await registry.remember(known);
      final directory = await Directory('${cache.path}/assets/scoped-v2/${scopeKey(known)}').create(recursive: true);
      files[known] = await File('${directory.path}/owned.bin').writeAsString('private');
      await PrefsSessionStore(prefs).saveCachedFeedPage(
        FeedPage.fromJson(loadFixture('feed-page.json')),
        scope: known,
        acquiredAt: DateTime.utc(2026),
      );
    }
    final network = SessionNetwork();
    final deleting = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        clockProvider.overrideWithValue(clock),
        sessionStoreProvider.overrideWithValue(MemorySessionStore(session: account)),
        assetCacheDirectoryProvider.overrideWithValue(Directory('${cache.path}/assets')),
        accountExportDestinationProvider.overrideWithValue(destination),
        apiFactoryProvider.overrideWithValue(
          (url, {accessToken, mode = ConnectionMode.selfHosted}) =>
              SessionApi(network, baseUrl: url, accessToken: accessToken, mode: mode),
        ),
      ],
    );
    addTearDown(() => disposeSessionContainer(deleting));
    await deleting.read(sessionProvider.notifier).restore();
    expect(await deleting.read(sessionProvider.notifier).closeEmptyAccount(), isTrue);
    expect(network.emptyAccountsClosed, 1);
    for (final known in former) {
      expect(await files[known]!.exists(), isFalse);
      expect(PrefsSessionStore(prefs).loadCachedFeedPage(scope: known), isNull);
    }
    expect(registry.knownScopes(former.first).difference({former.first}), isEmpty);
    // 同一台设备上别的账号不受影响。
    expect(await files[other]!.exists(), isTrue);
    expect(PrefsSessionStore(prefs).loadCachedFeedPage(scope: other), isNotNull);
  });

  for (final sameAccount in [true, false]) {
    test('serialized CloseAccount cleans all known A scopes and preserves queued B sameAccount=$sameAccount', () async {
      final original = container.read(sessionProvider)!;
      Session session(String tenant, String user) => Session(
        mode: ConnectionMode.selfHosted,
        baseUrl: original.baseUrl,
        serverInfo: ServerInfo.fromJson({...loadFixture('server-info.json'), 'mode': 'multi_tenant'}),
        accessToken: 'new',
        user: UserProfile(userId: user, tenantId: tenant, displayName: user, role: 'owner'),
      );
      final a = session('a', 'u');
      final a2 = session('a2', 'u');
      final b = session('b', sameAccount ? 'u' : 'foreign');
      final scopes = [AccountScope.fromSession(a), AccountScope.fromSession(a2), AccountScope.fromSession(b)];
      final prefs = container.read(sharedPreferencesProvider);
      final registry = PrefsScopeRegistry(prefs);
      final files = <File>[];
      for (final scope in scopes) {
        await registry.remember(scope);
        final directory = Directory('${cache.path}/assets/scoped-v2/${scopeKey(scope)}');
        await directory.create(recursive: true);
        files.add(await File('${directory.path}/owned.bin').writeAsString('private'));
        await PrefsSessionStore(prefs).saveCachedFeedPage(
          FeedPage.fromJson(loadFixture('feed-page.json')),
          scope: scope,
          acquiredAt: DateTime.utc(2026),
        );
      }
      final unknown = await Directory('${cache.path}/assets/scoped-v2/unknown').create(recursive: true);
      final unknownFile = await File('${unknown.path}/unattributed.bin').writeAsString('keep isolated');
      await container.read(sessionProvider.notifier).connect(a);
      final actions = container.read(accountActionsProvider);
      final response = Completer<int>();
      apis.last.closeResponse = response.future;
      final closing = actions.closeAccount(
        const CloseAccountRequest(confirmedUserId: 'u', confirmedExclusiveWorkspaces: ['a', 'a2']),
      );
      final connecting = container.read(sessionProvider.notifier).connect(b);
      response.complete(204);
      final result = await closing;
      await connecting;
      if (container.read(sessionProvider) != null) container.read(accountActionsProvider);
      expect(result.localCleanupFailed, false);
      expect(await files[0].exists(), false);
      expect(await files[1].exists(), false);
      expect(await files[2].exists(), !sameAccount);
      expect(await unknownFile.exists(), true);
      expect(container.read(sessionProvider), same(b));
      expect(PrefsSessionStore(prefs).loadCachedFeedPage(scope: scopes[1]), isNull);
      if (!sameAccount) expect(PrefsSessionStore(prefs).loadCachedFeedPage(scope: scopes[2]), isNotNull);
      await container.read(sessionResourcesProvider).retire();
    });
  }
}
