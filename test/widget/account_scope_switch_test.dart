import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/app.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/data/ai/byo_ai_service.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/data/auth/account_export.dart';
import 'package:memoswish/data/cache/asset_disk_cache.dart';
import 'package:memoswish/data/storage/learning_outbox.dart';
import 'package:memoswish/data/storage/prefs_stores.dart';
import 'package:memoswish/data/storage/secure_session_store.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/domain/ports/audio_session.dart';
import 'package:memoswish/domain/ports/learning_store.dart';
import 'package:memoswish/presentation/ai/ai_providers.dart';
import 'package:memoswish/presentation/appearance/appearance_controller.dart';
import 'package:memoswish/presentation/feed/feed_controller.dart';
import 'package:memoswish/presentation/feed/widgets/deep_explain_drawer.dart';
import 'package:memoswish/presentation/feed/widgets/stats_starred_sheet.dart';
import 'package:memoswish/presentation/privacy/privacy_controller.dart';
import 'package:memoswish/presentation/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/appearance.dart';
import '../support/fakes.dart';

Session account({
  String server = 'https://learn.example',
  String tenant = 'tenant',
  String user = 'a',
  String token = 'old',
}) => Session(
  mode: ConnectionMode.selfHosted,
  baseUrl: server,
  serverInfo: ServerInfo.fromJson({
    ...loadFixture('server-info.json'),
    'mode': 'multi_tenant',
    'opaque_sessions': false,
  }),
  accessToken: token,
  user: UserProfile(userId: user, tenantId: tenant, displayName: user, role: 'member'),
);

class SwitchingApi extends MemoswishApi {
  SwitchingApi({required super.baseUrl, super.accessToken});
  @override
  Future<ServerInfo> serverInfo() async => ServerInfo.fromJson(loadFixture('server-info.json'));

  @override
  Future<PrivacyPolicy> privacyPolicy() async => const PrivacyPolicy();
  @override
  Future<PrivacyState> privacyState() async => const PrivacyState();

  final batches = <FeedbackBatch>[];
  Completer<FeedbackAck>? submission;
  final submitted = Completer<void>();
  bool offline = false;

  @override
  Future<FeedPage> feed({String? sessionId, String? cursor, String? requestId, int? limit, String? deckId}) async {
    if (offline) throw const NetworkException('offline');
    return FeedPage.fromJson(loadFixture('feed-page.json'));
  }

  @override
  Future<FeedPage> studyFeed(FeedQuery query, {bool practice = false}) => feed();

  @override
  Future<LearningActivity> learningActivity(LearningActivityQuery query) async =>
      const LearningActivity(today: '2026-12-24', streakDays: 0, reviews: [], upcoming: []);

  @override
  Future<FeedbackAck> submitFeedback(FeedbackBatch batch) async {
    batches.add(batch);
    if (!submitted.isCompleted) submitted.complete();
    return submission == null ? FeedbackAck(accepted: batch.events.length, duplicates: 0) : submission!.future;
  }

  @override
  Future<AuthResponse> refreshToken() async =>
      AuthResponse(accessToken: 'new', tokenType: 'Bearer', expiresIn: 3600, user: account().user!);

  @override
  Future<int> eraseAccount() async => 204;

  @override
  Future<void> download(Uri url, String savePath, {int? expectedBytes}) async => File(savePath).writeAsBytes([1, 2, 3]);
}

class DeferredFeedRepository extends FakeFeedRepository {
  DeferredFeedRepository() : super([]);
  final pendingPages = <Completer<FeedPage>>[];
  final stats = Completer<LearningStats>();
  final explanation = Completer<CardExplanation>();

  @override
  Future<RepositoryResult<FeedPage>> fetchPage({
    String? sessionId,
    String? cursor,
    String? requestId,
    int? limit,
    String? deckId,
  }) {
    final result = Completer<FeedPage>();
    pendingPages.add(result);
    return result.future.then(liveResult);
  }

  @override
  Future<RepositoryResult<LearningStats>> fetchStats({String? deckId}) => stats.future.then(liveResult);

  @override
  Future<RepositoryResult<CardExplanation>> explainCard(
    LearnCard card, {
    String? question,
    String? locale,
    String? requestId,
    ExplainTask? task,
  }) => explanation.future.then(liveResult);
}

class TransitionVault implements CredentialVault {
  String? value;
  bool failWrite = false;
  bool persistBeforeFailure = false;
  Completer<void>? deleting;
  Completer<void>? releaseDelete;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String value) async {
    if (!failWrite || persistBeforeFailure) this.value = value;
    if (failWrite) throw StateError('Secure session write failed');
  }

  @override
  Future<void> delete() async {
    if (deleting != null && !deleting!.isCompleted) deleting!.complete();
    await releaseDelete?.future;
    value = null;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SharedPreferences prefs;
  late Directory root;
  late ProviderContainer container;
  late List<SwitchingApi> apis;
  late FakeClock clock;
  late ManualScheduler scheduler;
  late FakePlayerFactory players;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    root = await Directory.systemTemp.createTemp('ltk-s7-switch-');
    clock = FakeClock();
    scheduler = ManualScheduler(clock);
    apis = [];
    players = FakePlayerFactory();
    container = ProviderContainer(
      overrides: [
        studyAccessProvider.overrideWithValue(StudyAccess.confirmed),
        sharedPreferencesProvider.overrideWithValue(prefs),
        appearanceStoreProvider.overrideWithValue(testAppearanceStore(prefs)),
        sessionStoreProvider.overrideWithValue(MemorySessionStore(session: account())),
        assetCacheDirectoryProvider.overrideWithValue(root),
        // 迟到擦除也会访问导出目录，测试使用隔离目录替代原生路径插件。
        fileAccountExportProvider.overrideWith((ref) {
          final scope = ref.watch(accountScopeProvider)!;
          final destination = FileAccountExport(
            fileName: 'learntok-account-export-${scopeKey(scope)}.json',
            share: (_) async {},
            documentsDirectory: () async => root,
            cacheDirectory: () async => root,
            temporaryDirectory: () async => root,
          );
          final resources = ref.read(sessionResourcesProvider);
          resources.register(destination.retire);
          ref.onDispose(() {
            resources.unregister(destination.retire);
            unawaited(destination.retire());
          });
          return destination;
        }),
        clockProvider.overrideWithValue(clock),
        schedulerProvider.overrideWithValue(scheduler),
        apiFactoryProvider.overrideWithValue((baseUrl, {accessToken, mode = ConnectionMode.selfHosted}) {
          final api = SwitchingApi(baseUrl: baseUrl, accessToken: accessToken);
          apis.add(api);
          return api;
        }),
        audioPlayerFactoryProvider.overrideWithValue(() => players.call),
        audioSessionProvider.overrideWithValue(SilentAudioSession()),
      ],
    );
  });

  tearDown(() async {
    await container.read(sessionProvider.notifier).logout();
    container.dispose();
    await root.delete(recursive: true);
  });

  QueuedFeedback feedback(String id) {
    final original = FeedbackBatch.fromJson(loadFixture('feedback-batch.json')).events.first.toJson();
    return QueuedFeedback(
      sessionId: 'feed-a',
      event: ImplicitFeedback.fromJson({...original, 'event_id': id, 'delivery_id': 'dlv-$id'}),
    );
  }

  Future<SecureSessionStore> useSecureSession(TransitionVault vault) async {
    final store = SecureSessionStore(prefs, vault);
    await store.initialize();
    await store.saveSession(account());
    container.dispose();
    container = ProviderContainer(overrides: [sessionStoreProvider.overrideWithValue(store)]);
    expect(container.read(sessionProvider)!.user!.userId, 'a');
    return store;
  }

  Future<void> restartSecureSession(TransitionVault vault, {String? user}) async {
    container.dispose();
    final restored = SecureSessionStore(prefs, vault);
    await restored.initialize();
    container = ProviderContainer(overrides: [sessionStoreProvider.overrideWithValue(restored)]);
    expect(container.read(sessionProvider)?.user?.userId, user);
  }

  test('cancellation during retirement persists disconnected state across restart', () async {
    final vault = TransitionVault();
    final store = await useSecureSession(vault);
    final began = Completer<void>();
    final release = Completer<void>();
    container.read(sessionResourcesProvider).register(() async {
      if (!began.isCompleted) began.complete();
      await release.future;
    });
    var valid = true;
    final connecting = container.read(sessionProvider.notifier).connect(account(user: 'b'), stillValid: () => valid);
    await began.future;
    expect(container.read(sessionProvider), isNull);
    expect(store.loadSession()!.user!.userId, 'a');
    valid = false;
    release.complete();
    await connecting;
    expect(container.read(sessionProvider), isNull);
    expect(store.loadSession(), isNull);
    expect(vault.value, isNull);
    await restartSecureSession(vault);
  });

  for (final partialWrite in [false, true]) {
    test('failed secure save after retirement clears credentials with partialWrite=$partialWrite', () async {
      final vault = TransitionVault();
      final store = await useSecureSession(vault);
      final began = Completer<void>();
      final release = Completer<void>();
      container.read(sessionResourcesProvider).register(() async {
        if (!began.isCompleted) began.complete();
        await release.future;
      });
      final connecting = container.read(sessionProvider.notifier).connect(account(user: 'b'));
      final failed = expectLater(connecting, throwsStateError);
      await began.future;
      expect(container.read(sessionProvider), isNull);
      vault
        ..failWrite = true
        ..persistBeforeFailure = partialWrite;
      release.complete();
      await failed;
      expect(container.read(sessionProvider), isNull);
      expect(store.loadSession(), isNull);
      expect(vault.value, isNull);
      await restartSecureSession(vault);
    });
  }

  for (final logout in [false, true]) {
    test('cancelled retirement cleanup precedes newer ${logout ? 'logout' : 'connect'}', () async {
      final vault = TransitionVault();
      final store = await useSecureSession(vault);
      vault
        ..deleting = Completer<void>()
        ..releaseDelete = Completer<void>();
      final began = Completer<void>();
      final release = Completer<void>();
      container.read(sessionResourcesProvider).register(() async {
        if (!began.isCompleted) began.complete();
        await release.future;
      });
      final sessions = container.read(sessionProvider.notifier);
      var valid = true;
      final cancelled = sessions.connect(account(user: 'b'), stillValid: () => valid);
      await began.future;
      valid = false;
      release.complete();
      await vault.deleting!.future;
      var completed = false;
      final newer = (logout ? sessions.logout() : sessions.connect(account(user: 'c'))).then((_) {
        completed = true;
      });
      await Future<void>.delayed(Duration.zero);
      expect(completed, false);
      expect(container.read(sessionProvider), isNull);
      expect(store.loadSession()!.user!.userId, 'a');
      vault.releaseDelete!.complete();
      await Future.wait([cancelled, newer]);
      expect(container.read(sessionProvider)?.user?.userId, logout ? null : 'c');
      expect(store.loadSession()?.user?.userId, logout ? null : 'c');
      await restartSecureSession(vault, user: logout ? null : 'c');
    });
  }

  for (final next in [account(user: 'b'), account(tenant: 'other'), account(server: 'https://other.example')]) {
    test('production providers isolate and recover scope ${AccountScope.fromSession(next).encoding}', () async {
      final sessions = container.read(sessionProvider.notifier);
      final aScope = container.read(accountScopeProvider)!;
      final aSnapshots = container.read(feedSnapshotStoreProvider);
      await aSnapshots.saveCachedFeedPage(
        FeedPage.fromJson(loadFixture('feed-page.json')),
        deckId: 'deck',
        acquiredAt: DateTime.utc(2026),
      );
      final aUploader = container.read(feedbackUploaderProvider);
      await aUploader.enqueue('feed-a', feedback('pending-a').event);
      final aAssets = container.read(assetRepositoryProvider) as AssetDiskCache;
      const asset = AssetRef(
        key: 'image.png',
        url: '/assets/image.png',
        mime: 'image/png',
        bytes: 3,
        sha256: '039058c6f2c0cb492c533b0a4d14ef77cc0f78abccced5287d84a1a2011cfb81',
      );
      final aPath = await aAssets.fetch(asset);
      await sessions.logout();
      expect(container.read(accountScopeProvider), isNull);
      await sessions.connect(next);
      expect(container.read(accountScopeProvider), isNot(aScope));
      expect(container.read(feedSnapshotStoreProvider).loadCachedFeedPage(deckId: 'deck'), isNull);
      final bQueue = container.read(feedbackQueueStoreProvider);
      expect(await bQueue.load(), isEmpty);
      final bUploader = container.read(feedbackUploaderProvider);
      await bUploader.flush();
      expect(apis.last.batches, isEmpty);
      final bAssets = container.read(assetRepositoryProvider) as AssetDiskCache;
      await bAssets.init();
      expect(bAssets.cachedPath(asset.sha256), isNull);
      final bPath = await bAssets.fetch(asset);
      expect(bPath, isNot(aPath));
      expect(await File(aPath).exists(), true);
      await sessions.connect(account());
      expect(container.read(feedSnapshotStoreProvider).loadCachedFeedPage(deckId: 'deck'), isNotNull);
      final restored = container.read(feedbackUploaderProvider);
      await restored.start();
      expect(restored.pending.single.eventId, 'pending-a');
      expect(restored.pending.single.event.deliveryId, 'dlv-pending-a');
      await restored.flush();
      expect(apis.last.batches.single.events.single.eventId, 'pending-a');
      expect(apis.last.batches.single.events.single.deliveryId, 'dlv-pending-a');
      await aUploader.enqueue('late', feedback('late').event);
      await aSnapshots.saveCachedFeedPage(
        FeedPage.fromJson(loadFixture('feed-page.json')),
        acquiredAt: DateTime.utc(2026),
      );
      expect(aSnapshots.loadCachedFeedPage(), isNull);
    });
  }

  for (final fail in [false, true]) {
    test('refresh waits for old credential submission and preserves ${fail ? 'pending' : 'ACK'} queue', () async {
      final old = container.read(feedbackUploaderProvider);
      await old.enqueue('feed-a', feedback('one').event);
      final oldApi = apis.single;
      oldApi.submission = Completer<FeedbackAck>();
      final submitting = old.flush();
      await oldApi.submitted.future;
      final oldSnapshots = container.read(feedSnapshotStoreProvider);
      final namespace = container.read(accountScopeProvider);
      final began = Completer<void>();
      container.read(sessionResourcesProvider).register(() async {
        if (!began.isCompleted) began.complete();
      });
      var installed = false;
      final refreshing = container.read(sessionProvider.notifier).refreshSession().then((_) {
        installed = true;
      });
      await began.future;
      expect(container.read(sessionProvider), isNull);
      expect(installed, false);
      if (fail) {
        oldApi.submission!.completeError(const NetworkException('offline'));
      } else {
        oldApi.submission!.complete(const FeedbackAck(accepted: 1, duplicates: 0));
      }
      await submitting;
      await refreshing;
      expect(container.read(accountScopeProvider), namespace);
      expect(container.read(sessionProvider)!.accessToken, 'new');
      expect(oldApi.authHeaders['Authorization'], 'Bearer old');
      expect(identical(oldSnapshots, container.read(feedSnapshotStoreProvider)), false);
      final fresh = container.read(feedbackUploaderProvider);
      await fresh.start();
      expect(fresh.pendingCount, fail ? 1 : 0);
      await fresh.flush();
      expect(apis.last.authHeaders['Authorization'], 'Bearer new');
      expect(apis.last.batches.length, fail ? 1 : 0);
    });
  }

  for (final fail in [false, true]) {
    test('submission settles before refresh with failure=$fail', () async {
      final old = container.read(feedbackUploaderProvider);
      await old.enqueue('feed-a', feedback('settled').event);
      final api = apis.single;
      if (fail) api.submission = Completer<FeedbackAck>();
      final submission = old.flush();
      await api.submitted.future;
      if (fail) api.submission!.completeError(const NetworkException('offline'));
      await submission;
      await container.read(sessionProvider.notifier).refreshSession();
      final fresh = container.read(feedbackUploaderProvider);
      await fresh.start();
      expect(fresh.pendingCount, fail ? 1 : 0);
      await fresh.flush();
      expect(apis.last.batches.length, fail ? 1 : 0);
      expect(api.authHeaders['Authorization'], 'Bearer old');
      expect(apis.last.authHeaders['Authorization'], 'Bearer new');
    });
  }

  test('erasure of a retired scope preserves current account data and session', () async {
    final oldSession = account();
    final oldScope = AccountScope.fromSession(oldSession);
    final actions = container.read(accountActionsProvider);
    await actions.destination.save({'owner': 'a'});
    final oldExport = File('${root.path}/learntok-account-export-${scopeKey(oldScope)}.json');
    await container
        .read(feedSnapshotStoreProvider)
        .saveCachedFeedPage(FeedPage.fromJson(loadFixture('feed-page.json')), acquiredAt: DateTime.utc(2026));
    final oldAssets = container.read(assetRepositoryProvider) as AssetDiskCache;
    await oldAssets.init();
    final marker = await File('${root.path}/scoped-v2/${scopeKey(oldScope)}/abc.png').writeAsString('private');
    await container.read(sessionProvider.notifier).connect(account(user: 'b'));
    final b = container.read(sessionProvider);
    await container.read(accountExportDestinationProvider).save({'owner': 'b'});
    final bExport = File('${root.path}/learntok-account-export-${scopeKey(AccountScope.fromSession(b!))}.json');
    final snapshots = container.read(feedSnapshotStoreProvider);
    await snapshots.saveCachedFeedPage(
      FeedPage.fromJson(loadFixture('feed-page.json')),
      acquiredAt: DateTime.utc(2026),
    );
    await (container.read(feedbackQueueStoreProvider) as LearningOutbox).enqueue(feedback('b'));
    final result = await actions.erase();
    expect(result.localCleanupFailed, false);
    expect(container.read(sessionProvider), same(b));
    expect(snapshots.loadCachedFeedPage(), isNotNull);
    expect((await container.read(feedbackQueueStoreProvider).load()).single.eventId, 'b');
    expect(await marker.exists(), false);
    expect(await oldExport.exists(), false);
    expect(await bExport.readAsString(), contains('"owner":"b"'));
  });

  test('feed close drains playback and final exposure before account installation', () async {
    final loaded = Completer<FeedViewState>();
    final listener = container.listen(feedControllerProvider, (_, state) {
      if (!loaded.isCompleted && state.selectedDeckId == 'a-deck' && state.entries.isNotEmpty) {
        loaded.complete(state);
      }
    });
    final feed = container.read(feedControllerProvider.notifier);
    feed.start();
    feed.selectDeck('a-deck');
    final view = await loaded.future;
    final entry = view.entries[view.currentIndex - view.baseOffset] as MixedLearningItem;
    final oldPlayers = players.players.values.toList();
    expect(container.read(feedControllerProvider).selectedDeckId, 'a-deck');
    feed.onStudyPageVisible(view.currentIndex, entry, generation: feed.viewportGeneration);
    // 作答过的卡片，离开时照常保存。
    expect(feed.onRecallFailed(view.currentIndex, true), isTrue);
    clock.advance(const Duration(seconds: 1));
    final oldQueue = container.read(feedbackQueueStoreProvider);
    final oldScope = container.read(accountScopeProvider)!;
    final db = container.read(learningDatabaseProvider);
    await container.read(sessionProvider.notifier).connect(account(tenant: 'new'));
    await expectLater(oldQueue.load(), throwsA(isA<LearningStoreException>()));
    final exposure = (await SqlLearningOutbox(db, oldScope).load()).single;
    expect(exposure.sessionId, view.provenance!.value.sessionId);
    expect(exposure.event.cardId, entry.learning.card.id);
    expect(exposure.event.deliveryId, entry.learning.deliveryId);
    expect(oldPlayers, isNotEmpty);
    for (final player in oldPlayers) {
      expect(player.calls, contains('dispose'));
    }
    final freshFeed = container.read(feedControllerProvider);
    expect(freshFeed.selectedDeckId, isNull);
    expect(freshFeed.items, isEmpty);
    expect(freshFeed.favorites, isEmpty);
    listener.close();
  });

  test('erasure blocks same-scope reentry until captured cleanup settles', () async {
    final sessions = container.read(sessionProvider.notifier);
    final scope = container.read(accountScopeProvider)!;
    final began = Completer<void>();
    final release = Completer<void>();
    final erasing = sessions.eraseScope(scope, (active) async {
      expect(active, true);
      began.complete();
      await release.future;
    });
    await began.future;
    var installed = false;
    final entering = sessions.connect(account(token: 'reentered')).then((_) {
      installed = true;
    });
    await Future<void>.delayed(Duration.zero);
    expect(installed, false);
    expect(container.read(sessionProvider), isNull);
    release.complete();
    await erasing;
    await entering;
    expect(container.read(sessionProvider)!.accessToken, 'reentered');
  });

  test('failed retirement refuses new session and clears saved credentials', () async {
    Future<void> fail() async => throw StateError('Disk unavailable');
    final resources = container.read(sessionResourcesProvider);
    resources.register(fail);
    await expectLater(container.read(sessionProvider.notifier).connect(account(user: 'b')), throwsStateError);
    expect(container.read(sessionProvider), isNull);
    expect(container.read(sessionStoreProvider).loadSession(), isNull);
    resources.unregister(fail);
  });

  test('restored missing account identity creates no private resource namespace', () async {
    final invalid = Session(
      mode: ConnectionMode.selfHosted,
      baseUrl: 'https://learn.example',
      serverInfo: account().serverInfo,
      accessToken: 'invalid',
    );
    final store = MemorySessionStore(session: invalid);
    final local = ProviderContainer(overrides: [sessionStoreProvider.overrideWithValue(store)]);
    expect(local.read(sessionProvider), isNull);
    expect(local.read(accountScopeProvider), isNull);
    expect(
      () => local.read(feedbackQueueStoreProvider),
      throwsA(isA<ProviderException>().having((error) => error.exception, 'cause', isA<StateError>())),
    );
    await Future<void>.delayed(Duration.zero);
    expect(store.session, isNull);
    local.dispose();
  });

  test('same-generation deck reload ignores delayed old first page', () async {
    final repository = DeferredFeedRepository();
    final local = ProviderContainer(
      overrides: [
        sessionStoreProvider.overrideWithValue(MemorySessionStore(session: account())),
        feedRepositoryProvider.overrideWithValue(repository),
        feedbackRepositoryProvider.overrideWithValue(FakeFeedbackRepository()),
        feedbackQueueStoreProvider.overrideWithValue(MemoryFeedbackQueueStore()),
        assetRepositoryProvider.overrideWithValue(FakeAssetRepository()),
        clockProvider.overrideWithValue(clock),
        schedulerProvider.overrideWithValue(scheduler),
        audioPlayerFactoryProvider.overrideWithValue(() => FakePlayerFactory().call),
        audioSessionProvider.overrideWithValue(SilentAudioSession()),
      ],
    );
    final listener = local.listen(feedControllerProvider, (_, _) {});
    final controller = local.read(feedControllerProvider.notifier);
    controller.start();
    controller.selectDeck('new-deck');
    expect(repository.pendingPages.length, 2);
    final page = FeedPage.fromJson(loadFixture('feed-page.json'));
    repository.pendingPages[1].complete(page);
    await Future<void>.delayed(Duration.zero);
    repository.pendingPages[0].complete(FeedPage.fromJson({...page.toJson(), 'session_id': 'late', 'items': []}));
    await Future<void>.delayed(Duration.zero);
    expect(local.read(feedControllerProvider).items, page.items);
    expect(local.read(feedControllerProvider).selectedDeckId, 'new-deck');
    await local.read(sessionProvider.notifier).logout();
    listener.close();
    local.dispose();
  });

  for (final oldFirst in [false, true]) {
    test('late pagination cannot mutate replacement deck with old-first=$oldFirst', () async {
      final repository = DeferredFeedRepository();
      final local = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          appearanceStoreProvider.overrideWithValue(testAppearanceStore(prefs)),
          sessionStoreProvider.overrideWithValue(MemorySessionStore(session: account())),
          apiFactoryProvider.overrideWithValue(
            (url, {accessToken, mode = ConnectionMode.selfHosted}) =>
                SwitchingApi(baseUrl: url, accessToken: accessToken),
          ),
          feedRepositoryProvider.overrideWithValue(repository),
          feedbackRepositoryProvider.overrideWithValue(FakeFeedbackRepository()),
          feedbackQueueStoreProvider.overrideWithValue(MemoryFeedbackQueueStore()),
          assetRepositoryProvider.overrideWithValue(FakeAssetRepository()),
          clockProvider.overrideWithValue(clock),
          schedulerProvider.overrideWithValue(scheduler),
          audioPlayerFactoryProvider.overrideWithValue(() => FakePlayerFactory().call),
          audioSessionProvider.overrideWithValue(SilentAudioSession()),
        ],
      );
      final listener = local.listen(feedControllerProvider, (_, _) {});
      final controller = local.read(feedControllerProvider.notifier);
      controller.start();
      final page = FeedPage.fromJson(loadFixture('feed-page.json'));
      repository.pendingPages.first.complete(page);
      await Future<void>.delayed(Duration.zero);
      expect(repository.pendingPages.length, 2);
      controller.selectDeck('replacement');
      expect(repository.pendingPages.length, 3);
      final replacement = FeedPage.fromJson({...page.toJson(), 'session_id': 'replacement', 'items': []});
      if (oldFirst) {
        repository.pendingPages[1].complete(page);
        await Future<void>.delayed(Duration.zero);
        expect(local.read(feedControllerProvider).items, isEmpty);
      }
      repository.pendingPages[2].complete(replacement);
      await Future<void>.delayed(Duration.zero);
      if (!oldFirst) repository.pendingPages[1].complete(page);
      await Future<void>.delayed(Duration.zero);
      expect(local.read(feedControllerProvider).items.length, replacement.items.length);
      expect(local.read(feedControllerProvider).selectedDeckId, 'replacement');
      expect(local.read(feedControllerProvider).loadingMore, false);
      await local.read(sessionProvider.notifier).logout();
      listener.close();
      local.dispose();
    });
  }

  for (final stats in [false, true]) {
    testWidgets('scope switch closes ${stats ? 'stats' : 'explanation'} modal before late completion', (tester) async {
      final repository = DeferredFeedRepository();
      final local = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          appearanceStoreProvider.overrideWithValue(testAppearanceStore(prefs)),
          sessionStoreProvider.overrideWithValue(MemorySessionStore(session: account())),
          apiFactoryProvider.overrideWithValue(
            (url, {accessToken, mode = ConnectionMode.selfHosted}) =>
                SwitchingApi(baseUrl: url, accessToken: accessToken),
          ),
          feedRepositoryProvider.overrideWithValue(repository),
          byoAiSettingsProvider.overrideWith((ref) async => const ByoAiSettings()),
          serverAiConsentProvider.overrideWith((ref) async => true),
          feedbackRepositoryProvider.overrideWithValue(FakeFeedbackRepository()),
          feedbackQueueStoreProvider.overrideWithValue(MemoryFeedbackQueueStore()),
          assetRepositoryProvider.overrideWithValue(FakeAssetRepository()),
          clockProvider.overrideWithValue(clock),
          schedulerProvider.overrideWithValue(scheduler),
          audioPlayerFactoryProvider.overrideWithValue(() => FakePlayerFactory().call),
          audioSessionProvider.overrideWithValue(SilentAudioSession()),
        ],
      );
      await tester.pumpWidget(UncontrolledProviderScope(container: local, child: const MemoswishApp()));
      await tester.pump();
      final context = tester.element(find.byType(RootGate));
      final route = stats
          ? showStatsAndStarredSheet(context)
          : showDeepExplainDrawer(context, testCard('private-card'));
      await tester.pump();
      final switching = local.read(sessionProvider.notifier).connect(account(tenant: 'new'));
      await tester.pump();
      await tester.runAsync(() async {
        await Future<void>.delayed(Duration.zero);
      });
      await tester.pump();
      await switching;
      await tester.pump();
      await route;
      expect(find.byType(StatsAndStarredSheet), findsNothing);
      expect(find.byType(DeepExplainDrawer), findsNothing);
      repository.stats.complete(LearningStats.fromJson(loadFixture('learning-stats.json')));
      repository.explanation.complete(CardExplanation.fromJson(loadFixture('card-explanation.json')));
      repository.pendingPages.first.complete(FeedPage.fromJson(loadFixture('feed-page.json')));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(local.read(feedControllerProvider).items, isEmpty);
      final logout = local.read(sessionProvider.notifier).logout();
      await tester.pump();
      await tester.runAsync(() async {
        await Future<void>.delayed(Duration.zero);
      });
      await tester.pump();
      await logout;
      local.dispose();
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
