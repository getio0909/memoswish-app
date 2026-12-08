import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/config.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/data/api/api_repositories.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/data/storage/prefs_stores.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/domain/ports/learning_store.dart';
import 'package:memoswish/presentation/connect/connect_controller.dart';
import 'package:memoswish/presentation/privacy/privacy_controller.dart';
import 'package:memoswish/presentation/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fakes.dart';
import '../support/repository_http.dart';

class RecoveringSnapshotStore extends MemorySessionStore {
  int attempts = 0;
  final started = Completer<void>();
  final release = Completer<void>();
  final failure = StateError('Snapshot storage unavailable');

  @override
  Future<void> saveCachedFeedPage(
    FeedPage page, {
    required AccountScope scope,
    required DateTime acquiredAt,
    String? deckId,
    int? limit,
  }) async {
    attempts++;
    if (attempts == 1) throw failure;
    started.complete();
    await release.future;
    await super.saveCachedFeedPage(page, scope: scope, acquiredAt: acquiredAt, deckId: deckId, limit: limit);
  }
}

class PausedSnapshotStore extends PrefsSessionStore {
  PausedSnapshotStore(super.prefs);
  final started = Completer<void>();
  final release = Completer<void>();

  @override
  Future<void> saveCachedFeedPage(
    FeedPage page, {
    required AccountScope scope,
    required DateTime acquiredAt,
    String? deckId,
    int? limit,
  }) async {
    if (!started.isCompleted) {
      started.complete();
      await release.future;
    }
    await super.saveCachedFeedPage(page, scope: scope, acquiredAt: acquiredAt, deckId: deckId, limit: limit);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final scope = AccountScope(server: 'https://learn.example', tenantId: 'tenant', userId: 'user');
  late RepositoryHttp http;
  late FakeClock clock;
  late PrefsSessionStore storage;
  late ScopedFeedStore snapshots;
  late ApiFeedRepository repo;
  late MemoswishApi api;
  final page = FeedPage.fromJson(loadFixture('feed-page.json'));
  final card = page.items.first.card;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    storage = PrefsSessionStore(await SharedPreferences.getInstance());
    snapshots = ScopedFeedStore(storage, scope);
    http = RepositoryHttp();
    clock = FakeClock();
    api = MemoswishApi(baseUrl: scope.server, dio: Dio()..httpClientAdapter = http);
    repo = ApiFeedRepository(api, sessionStore: snapshots, clock: clock);
  });

  test('invalidation rejects an older HTTP response before it can restore a snapshot', () async {
    http.body = page.toJson();
    final response = Completer<void>();
    http.barrier = response;
    final started = Completer<void>();
    http.onRequest = (_) => started.complete();
    final pending = repo.fetchPage();
    await started.future;
    await snapshots.invalidateCachedPages();
    response.complete();
    expect(await pending, isA<Failed<FeedPage>>());
    expect(storage.loadCachedFeedPage(scope: scope), isNull);
    http.onRequest = null;
    http.barrier = null;
    http.failure = DioExceptionType.connectionError;
    expect(await repo.fetchPage(), isA<Failed<FeedPage>>());
  });

  test('invalidation drains active writes, cancels queued writes and persists across repository restart', () async {
    final prefs = await SharedPreferences.getInstance();
    final paused = PausedSnapshotStore(prefs);
    final scoped = ScopedFeedStore(paused, scope);
    repo = ApiFeedRepository(api, sessionStore: scoped, clock: clock);
    http.body = page.toJson();
    final pending = repo.fetchPage();
    await paused.started.future;
    final queued = scoped.saveCachedFeedPage(page, acquiredAt: clock.nowUtc(), deckId: 'other-query');
    final peer = AccountScope(server: scope.server, tenantId: scope.tenantId, userId: 'other-user');
    await storage.saveCachedFeedPage(page, scope: peer, acquiredAt: clock.nowUtc());
    final invalidation = scoped.invalidateCachedPages();
    expect(scoped.loadCachedFeedPage(), isNull);
    paused.release.complete();
    expect(await pending, isA<Failed<FeedPage>>());
    await queued;
    await invalidation;
    expect(storage.loadCachedFeedPage(scope: scope), isNull);
    expect(storage.loadCachedFeedPage(scope: scope, deckId: 'other-query'), isNull);
    expect(storage.loadCachedFeedPage(scope: peer), isNotNull);
    final restarted = ApiFeedRepository(api, sessionStore: ScopedFeedStore(storage, scope), clock: clock);
    http.failure = DioExceptionType.connectionError;
    expect(await restarted.fetchPage(), isA<Failed<FeedPage>>());
    http.failure = null;
    final fresh = FeedPage.fromJson({...page.toJson(), 'items': <Object?>[]});
    http.body = fresh.toJson();
    expect((await restarted.fetchPage()).requireValue().items, isEmpty);
    http.failure = DioExceptionType.connectionError;
    expect((await restarted.fetchPage()).requireValue().items, isEmpty);
  });

  test('stable first-page request identity reaches Dio unchanged across a lost response', () async {
    http.failure = DioExceptionType.connectionError;
    expect(await repo.fetchPage(requestId: 'first-retry'), isA<Failed<FeedPage>>());
    http.failure = null;
    http.body = page.toJson();
    expect(await repo.fetchPage(requestId: 'first-retry'), isA<Live<FeedPage>>());
    expect(http.requests.map((r) => r.uri.queryParameters['request_id']), ['first-retry', 'first-retry']);
    await repo.fetchPage(sessionId: page.sessionId, cursor: page.nextCursor);
    expect(http.requests.last.uri.queryParameters.containsKey('request_id'), isFalse);
  });

  final fixtures = <String, Object? Function()>{
    'feed': page.toJson,
    'decks': () => [loadFixture('deck.json')],
    'stats': () => loadFixture('learning-stats.json'),
    'starred': () => [card.toJson()],
    'explain': () => loadFixture('card-explanation.json'),
    'export': () => loadFixture('deck-pack.json'),
  };
  Future<RepositoryResult<Object?>> request(String operation) => switch (operation) {
    'feed' => repo.fetchPage(),
    'decks' => repo.fetchDecks(),
    'stats' => repo.fetchStats(),
    'starred' => repo.fetchStarredCards(),
    'explain' => repo.explainCard(card, question: 'Why?'),
    'export' => repo.exportDeck(card.deckId),
    _ => throw ArgumentError(operation),
  };

  for (final operation in fixtures.keys) {
    test('$operation returns live payload with scope and acquisition time', () async {
      http.body = fixtures[operation]!();
      final result = await request(operation);
      expect(result, isA<Live<Object?>>());
      final live = result as Live<Object?>;
      expect(live.scope, scope);
      expect(live.acquiredAt, clock.nowUtc());
      expect(live.value, isNotNull);
      expect(http.requests, hasLength(1));
    });
    for (final status in [400, 401, 403, 429, 500, 503]) {
      for (final malformed in [false, true]) {
        test('$operation HTTP $status malformed=$malformed remains typed failure even with cache', () async {
          await snapshots.saveCachedFeedPage(page, acquiredAt: clock.nowUtc());
          http.status = status;
          http.body = {'code': 'denied', 'message': 'Request denied'};
          if (malformed) http.rawBody = '{invalid JSON';
          final result = await request(operation);
          expect(result, isA<Failed<Object?>>());
          final error = (result as Failed<Object?>).error;
          expect(
            error,
            isA<ApiException>()
                .having((e) => e.statusCode, 'status', status)
                .having((e) => e.code, 'code', malformed ? 'http_$status' : 'denied'),
          );
          expect(result.stackTrace.toString(), isNotEmpty);
          expect(result.requireValue, throwsA(same(error)));
        });
      }
    }
  }

  final eligible = {
    DioExceptionType.connectionError,
    DioExceptionType.connectionTimeout,
    DioExceptionType.sendTimeout,
    DioExceptionType.receiveTimeout,
  };
  for (final failure in DioExceptionType.values) {
    test('$failure restores only an eligible exact first-page snapshot', () async {
      final acquired = clock.nowUtc();
      await snapshots.saveCachedFeedPage(page, acquiredAt: acquired, deckId: 'requested');
      clock.advance(const Duration(days: 1));
      http.failure = failure;
      final result = await repo.fetchPage(deckId: 'requested');
      if (eligible.contains(failure)) {
        expect(result, isA<Cached<FeedPage>>());
        final cached = result as Cached<FeedPage>;
        expect(cached.acquiredAt, acquired);
        expect(cached.scope, scope);
        expect(cached.cause.error, isA<NetworkException>());
        expect(cached.value.toJson(), page.toJson());
      } else {
        expect(result, isA<Failed<FeedPage>>());
        expect((result as Failed<FeedPage>).error, isA<RequestException>());
      }
      expect(await repo.fetchPage(deckId: 'missing'), isA<Failed<FeedPage>>());
      expect(await repo.fetchPage(deckId: 'requested', limit: 1), isA<Failed<FeedPage>>());
      expect(
        await repo.fetchPage(sessionId: page.sessionId, cursor: page.nextCursor, deckId: 'requested'),
        isA<Failed<FeedPage>>(),
      );
    });
  }

  test('missing exact-deck cache cannot restore unfiltered data', () async {
    await snapshots.saveCachedFeedPage(page, acquiredAt: clock.nowUtc());
    http.failure = DioExceptionType.connectionError;
    expect(await repo.fetchPage(deckId: 'requested'), isA<Failed<FeedPage>>());
  });

  test('offline cache miss is failure and other methods have no transport fallback', () async {
    http.failure = DioExceptionType.connectionError;
    for (final operation in fixtures.keys) {
      expect(await request(operation), isA<Failed<Object?>>());
    }
  });

  test('successful empty live page replaces old snapshot, retry returns live', () async {
    await snapshots.saveCachedFeedPage(page, acquiredAt: clock.nowUtc());
    final empty = FeedPage.fromJson({...page.toJson(), 'items': <Object?>[]});
    http.body = empty.toJson();
    expect((await repo.fetchPage()).requireValue().items, isEmpty);
    http.failure = DioExceptionType.connectionError;
    final cached = await repo.fetchPage();
    expect(cached, isA<Cached<FeedPage>>());
    expect(cached.requireValue().items, isEmpty);
    http.failure = null;
    http.body = page.toJson();
    expect(await repo.fetchPage(), isA<Live<FeedPage>>());
  });

  test('untagged, wrong-origin, wrong-scope, wrong-query and malformed snapshots remain quarantined', () async {
    final prefs = await SharedPreferences.getInstance();
    await snapshots.saveCachedFeedPage(page, acquiredAt: clock.nowUtc());
    final key = prefs.getKeys().singleWhere((key) => key.startsWith('ltk.feed_snapshot.v2.'));
    final original = jsonDecode(prefs.getString(key)!) as Map<String, dynamic>;
    final envelopes = [
      {'scope': scope.encoding, 'page': page.toJson()},
      {...original, 'origin': 'demo'},
      {...original, 'scope': const AccountScope.demo().encoding},
      {...original, 'deck_id': 'other'},
      {...original, 'limit': AppConfig.feedPageLimit + 1},
      {...original, 'acquired_at': 'invalid'},
      {
        ...original,
        'page': {'items': []},
      },
    ];
    http.failure = DioExceptionType.connectionError;
    for (final envelope in envelopes) {
      final raw = jsonEncode(envelope);
      await prefs.setString(key, raw);
      expect(await repo.fetchPage(), isA<Failed<FeedPage>>());
      expect(prefs.getString(key), raw);
    }
  });

  test('malformed success JSON and payload shape never restore cache', () async {
    await snapshots.saveCachedFeedPage(page, acquiredAt: clock.nowUtc());
    for (final body in ['{broken', '{"items":[]}']) {
      http.rawBody = body;
      expect(await repo.fetchPage(), isA<Failed<FeedPage>>());
    }
  });

  test(
    'write failure preserves live success, later write recovers, retirement drains and reports original error',
    () async {
      final recovering = RecoveringSnapshotStore();
      final scoped = ScopedFeedStore(recovering, scope);
      repo = ApiFeedRepository(api, sessionStore: scoped, clock: clock);
      http.body = page.toJson();
      final first = await repo.fetchPage();
      expect(first, isA<Live<FeedPage>>());
      expect((first as Live<FeedPage>).persistenceFailure?.error, same(recovering.failure));
      final second = repo.fetchPage();
      await recovering.started.future;
      var retired = false;
      final retirement = scoped.retire().whenComplete(() => retired = true);
      final assertion = expectLater(retirement, throwsA(same(recovering.failure)));
      await Future<void>.delayed(Duration.zero);
      expect(retired, false);
      recovering.release.complete();
      final next = await second;
      await assertion;
      expect(next, isA<Live<FeedPage>>());
      expect((next as Live<FeedPage>).persistenceFailure, isNull);
      expect(recovering.loadCachedFeedPage(scope: scope)?.page.toJson(), page.toJson());
      expect(await repo.fetchPage(), isA<Failed<FeedPage>>());
      expect(recovering.attempts, 2);
    },
  );

  test('demo requires explicit mode, stays isolated and never writes a trusted snapshot', () async {
    final demoScope = const AccountScope.demo();
    final demoApi = MemoswishApi(baseUrl: '', mode: ConnectionMode.demo, dio: Dio()..httpClientAdapter = http);
    final demoSnapshots = ScopedFeedStore(storage, demoScope);
    repo = ApiFeedRepository(demoApi, sessionStore: demoSnapshots, clock: clock);
    for (final operation in fixtures.keys) {
      expect(await request(operation), isA<Demo<Object?>>());
    }
    expect(http.requests, isEmpty);
    expect(demoSnapshots.loadCachedFeedPage(), isNull);
    await expectLater(demoSnapshots.saveCachedFeedPage(page, acquiredAt: clock.nowUtc()), throwsStateError);
    final batch = FeedbackBatch.fromJson(loadFixture('feedback-batch.json'));
    expect((await demoApi.submitFeedback(batch)).accepted, batch.events.length);
    expect(await demoApi.fetchUsage(), contains('plan'));
    expect(await demoApi.exportAccountData(), contains('cards'));
    final pack = (await repo.exportDeck(card.deckId)).requireValue();
    expect((await demoApi.importDeck(pack)).id, pack.deck.id);
    expect(http.requests, isEmpty);
  });

  test('empty and sentinel URLs fail validation, ordinary http demo host uses actual HTTP', () async {
    for (final url in ['', 'demo://local', 'offline://local']) {
      expect(() => MemoswishApi(baseUrl: url), throwsFormatException);
    }
    final normal = MemoswishApi(baseUrl: 'http://demo', dio: Dio()..httpClientAdapter = http);
    expect(normal.isOfflineDemo, false);
    http.status = 503;
    await expectLater(normal.fetchUsage(), throwsA(isA<ApiException>()));
    await expectLater(normal.exportAccountData(), throwsA(isA<ApiException>()));
    expect(http.requests, hasLength(2));
  });
  Future<ProviderContainer> productionContainer() async {
    final prefs = await SharedPreferences.getInstance();
    await storage.saveSession(
      Session(
        mode: ConnectionMode.selfHosted,
        baseUrl: scope.server,
        serverInfo: ServerInfo.fromJson(loadFixture('server-info.json')),
      ),
    );
    final container = ProviderContainer(
      overrides: [
        studyAccessProvider.overrideWithValue(StudyAccess.confirmed),
        sharedPreferencesProvider.overrideWithValue(prefs),
        sessionStoreProvider.overrideWithValue(storage),
        clockProvider.overrideWithValue(clock),
        apiFactoryProvider.overrideWithValue(
          (url, {accessToken, mode = ConnectionMode.selfHosted}) =>
              MemoswishApi(baseUrl: url, accessToken: accessToken, mode: mode, dio: Dio()..httpClientAdapter = http),
        ),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  test('production providers retain typed provenance, explicit persisted demo and isolated feedback', () async {
    final container = await productionContainer();
    repo = container.read(feedRepositoryProvider) as ApiFeedRepository;
    final activeScope = container.read(accountScopeProvider)!;
    for (final operation in fixtures.keys) {
      http.body = fixtures[operation]!();
      final result = await request(operation);
      expect(result, isA<Live<Object?>>());
      expect((result as Live<Object?>).scope, activeScope);
    }
    http.status = 401;
    expect(await repo.fetchPage(), isA<Failed<FeedPage>>());
    final requestsBeforeDemo = http.requests.length;
    await container.read(connectControllerProvider.notifier).selectDemo();
    repo = container.read(feedRepositoryProvider) as ApiFeedRepository;
    for (final operation in fixtures.keys) {
      expect(await request(operation), isA<Demo<Object?>>());
    }
    final batch = FeedbackBatch.fromJson(loadFixture('feedback-batch.json'));
    final ack = await container.read(feedbackRepositoryProvider).submit(batch);
    expect(ack.accepted, batch.events.length);
    final queue = container.read(feedbackQueueStoreProvider);
    await (queue as LearningOutbox).enqueue(QueuedFeedback(sessionId: 'demo', event: batch.events.first));
    expect((await queue.load()).single.sessionId, 'demo');
    expect(await PrefsFeedbackQueueStore(await SharedPreferences.getInstance(), scope: activeScope).load(), isEmpty);
    expect(http.requests, hasLength(requestsBeforeDemo));
    expect(storage.loadSession()?.mode, ConnectionMode.demo);
    final restarted = ProviderContainer(overrides: [sessionStoreProvider.overrideWithValue(storage)]);
    addTearDown(restarted.dispose);
    expect(restarted.read(accountScopeProvider), const AccountScope.demo());
  });

  test('production provider retirement fences delayed actual HTTP completion', () async {
    final container = await productionContainer();
    final activeScope = container.read(accountScopeProvider)!;
    final repository = container.read(feedRepositoryProvider);
    http.body = page.toJson();
    final started = Completer<void>();
    http.onRequest = (_) => started.complete();
    http.barrier = Completer<void>();
    final pending = repository.fetchPage();
    await started.future;
    await container.read(sessionProvider.notifier).logout();
    http.barrier!.complete();
    expect(await pending, isA<Failed<FeedPage>>());
    expect(storage.loadCachedFeedPage(scope: activeScope), isNull);
    expect(container.read(sessionProvider), isNull);
  });
}
