import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/app.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/data/ai/byo_ai_service.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/data/storage/prefs_stores.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/domain/ports/audio_session.dart';
import 'package:memoswish/engine/lifecycle/feed_lifecycle.dart';
import 'package:memoswish/presentation/ai/ai_providers.dart';
import 'package:memoswish/presentation/appearance/appearance_controller.dart';
import 'package:memoswish/presentation/connect/connect_controller.dart';
import 'package:memoswish/presentation/feed/feed_controller.dart';
import 'package:memoswish/presentation/feed/feed_screen.dart';
import 'package:memoswish/presentation/feed/widgets/deep_explain_drawer.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/l10n/localization.dart';
import 'package:memoswish/presentation/layout/main_navigation.dart';
import 'package:memoswish/presentation/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/appearance.dart';
import '../support/fakes.dart';

class ConnectApi extends MemoswishApi {
  ConnectApi({required super.baseUrl});
  @override
  Future<PrivacyPolicy> privacyPolicy() async => const PrivacyPolicy();

  @override
  Future<ServerInfo> serverInfo() async => ServerInfo.fromJson(loadFixture('server-info.json'));
}

class ResultFeedRepository extends FakeFeedRepository {
  ResultFeedRepository(FeedPage page) : first = liveResult(page), super([page]);
  RepositoryResult<FeedPage> first;
  RepositoryResult<FeedPage>? next;
  RepositoryResult<List<Deck>>? deckResult;
  Future<RepositoryResult<List<Deck>>>? pendingDecks;
  Future<RepositoryResult<FeedPage>>? pendingFirst;
  Future<RepositoryResult<FeedPage>>? pendingNext;
  RepositoryResult<LearningStats>? statistics;
  RepositoryResult<List<LearnCard>>? starred;
  RepositoryResult<CardExplanation>? explanation;
  String? lastExplainLocale;
  String? lastExplainRequestId;

  @override
  Future<RepositoryResult<FeedPage>> fetchPage({
    String? sessionId,
    String? cursor,
    String? requestId,
    int? limit,
    String? deckId,
  }) async {
    requests.add((sessionId: sessionId, cursor: cursor, requestId: requestId, deckId: deckId));
    if (cursor == null) return await (pendingFirst ?? Future.value(first));
    if (pendingNext != null) return await pendingNext!;
    if (next != null) return next!;
    final original = first;
    if (original is! RepositoryData<FeedPage>) return original;
    // 默认空续页沿用已加载页的身份与来源，避免夹具伪造会话切换。
    return Live(
      FeedPage(
        sessionId: sessionId!,
        items: const [],
        nextCursor: cursor,
        prefetch: const PrefetchManifest(windowBefore: 3, windowAfter: 5, entries: []),
        generatedAt: original.value.generatedAt,
      ),
      scope: original.scope,
      acquiredAt: original.acquiredAt,
    );
  }

  @override
  Future<RepositoryResult<List<Deck>>> fetchDecks() async =>
      await (pendingDecks ?? Future.value(deckResult ?? await super.fetchDecks()));

  @override
  Future<RepositoryResult<LearningStats>> fetchStats({String? deckId}) async =>
      statistics ?? await super.fetchStats(deckId: deckId);

  @override
  Future<RepositoryResult<List<LearnCard>>> fetchStarredCards({String? deckId}) async =>
      starred ?? await super.fetchStarredCards(deckId: deckId);

  @override
  Future<RepositoryResult<CardExplanation>> explainCard(
    LearnCard card, {
    String? question,
    String? locale,
    String? requestId,
    ExplainTask? task,
  }) async {
    explainRequests.add((cardId: card.id, question: question));
    lastExplainLocale = locale;
    lastExplainRequestId = requestId;
    return explanation ?? liveResult(CardExplanation.fromJson(loadFixture('card-explanation.json')));
  }
}

final testZh = lookupAppLocalizations(const Locale('zh'));
String testError(Object error) => localizedError(lookupAppLocalizations(const Locale('zh')), error);

void main() {
  late ResultFeedRepository repository;
  final failure = const Failed<FeedPage>(
    ApiException(statusCode: 503, code: 'unavailable', message: 'Unavailable'),
    StackTrace.empty,
  );
  late PrefsSessionStore store;
  late SharedPreferences prefs;
  late FakeClock clock;
  late ProviderContainer container;
  late void Function() createContainer;
  late Session session;
  final page = FeedPage.fromJson(loadFixture('feed-page.json'));
  final card = page.items.first.card;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    store = PrefsSessionStore(prefs);
    session = Session(
      mode: ConnectionMode.selfHosted,
      baseUrl: 'https://learn.example',
      serverInfo: ServerInfo.fromJson(loadFixture('server-info.json')),
    );
    await store.saveSession(session);
    clock = FakeClock();
    repository = ResultFeedRepository(page)
      ..statistics = liveResult(LearningStats.fromJson(loadFixture('learning-stats.json')));
    createContainer = () {
      container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          appearanceStoreProvider.overrideWithValue(testAppearanceStore(prefs)),
          sessionStoreProvider.overrideWithValue(store),
          apiFactoryProvider.overrideWithValue(
            (url, {accessToken, mode = ConnectionMode.selfHosted}) => ConnectApi(baseUrl: url),
          ),
          clockProvider.overrideWithValue(clock),
          schedulerProvider.overrideWithValue(ManualScheduler(clock)),
          feedRepositoryProvider.overrideWithValue(repository),
          serverAiConsentProvider.overrideWith((ref) async => true),
          byoAiSettingsProvider.overrideWith((ref) async => const ByoAiSettings()),
          feedbackRepositoryProvider.overrideWithValue(FakeFeedbackRepository()),
          feedbackQueueStoreProvider.overrideWithValue(MemoryFeedbackQueueStore()),
          assetRepositoryProvider.overrideWithValue(FakeAssetRepository()),
          audioPlayerFactoryProvider.overrideWithValue(() => FakePlayerFactory().call),
          audioSessionProvider.overrideWithValue(SilentAudioSession()),
        ],
      );
      addTearDown(container.dispose);
    };
  });

  Future<void> pumpFeed(WidgetTester tester, {Locale locale = const Locale('zh')}) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: locale,
          home: const FeedScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('first-page transport retries preserve identity and explicit refresh/deck changes renew it', (
    tester,
  ) async {
    repository.first = const Failed<FeedPage>(NetworkException('response lost'), StackTrace.empty);
    createContainer();
    await pumpFeed(tester);
    final first = repository.requests.first.requestId;
    expect(first, isNotNull);
    final controller = container.read(feedControllerProvider.notifier);
    controller.retry();
    await tester.pumpAndSettle();
    expect(repository.requests.last.requestId, first);
    repository.first = liveResult(page);
    controller.retry();
    await tester.pumpAndSettle();
    expect(repository.requests.where((r) => r.cursor == null).last.requestId, first);
    controller.retry();
    await tester.pumpAndSettle();
    final refreshed = repository.requests.where((r) => r.cursor == null).last.requestId;
    expect(refreshed, isNot(first));
    controller.selectDeck('deck-en-b2');
    await tester.pumpAndSettle();
    expect(repository.requests.where((r) => r.cursor == null).last.requestId, isNot(refreshed));
    expect(repository.requests.where((r) => r.cursor != null).every((r) => r.requestId == null), isTrue);
  });

  for (final changed in ['session', 'scope', 'provenance']) {
    testWidgets('continuation rejects changed $changed before cursor and history commit', (tester) async {
      createContainer();
      final wrongPage = FeedPage(
        sessionId: changed == 'session' ? 'foreign-session' : page.sessionId,
        items: const [],
        nextCursor: 'foreign-cursor',
        prefetch: page.prefetch,
        generatedAt: page.generatedAt,
      );
      final scope = changed == 'scope'
          ? AccountScope(server: 'https://other.example', tenantId: 'other', userId: 'other')
          : (repository.first as RepositoryData<FeedPage>).scope;
      repository.next = changed == 'provenance'
          ? Cached(wrongPage, scope: scope, acquiredAt: clock.nowUtc(), cause: failure)
          : Live(wrongPage, scope: scope, acquiredAt: clock.nowUtc());
      await pumpFeed(tester);
      final state = container.read(feedControllerProvider);
      expect(state.items.map((item) => item.slot), page.items.map((item) => item.slot));
      expect(state.error, isNotNull);
      final cursor = repository.requests.last.cursor;
      container.read(feedControllerProvider.notifier).retryMore();
      await tester.pumpAndSettle();
      expect(repository.requests.last.cursor, cursor);
      expect(container.read(feedControllerProvider).items.length, page.items.length);
    });
  }

  testWidgets('cached feed is labeled with acquisition time and retained through live retry', (tester) async {
    createContainer();
    final acquired = clock.nowUtc();
    await tester.runAsync(
      () => store.saveCachedFeedPage(page, scope: AccountScope.fromSession(session), acquiredAt: acquired),
    );
    final snapshot = store.loadCachedFeedPage(scope: AccountScope.fromSession(session))!;
    expect(snapshot.page.policyVersion, page.policyVersion);
    expect(snapshot.page.items.first.deliveryId, page.items.first.deliveryId);
    clock.advance(const Duration(days: 2));
    repository.first = Cached(
      snapshot.page,
      scope: AccountScope.fromSession(session),
      acquiredAt: acquired,
      cause: const Failed(NetworkException('Offline'), StackTrace.empty),
    );
    await pumpFeed(tester);
    final state = container.read(feedControllerProvider);
    expect(state.provenance, isA<Cached<FeedPage>>());
    clock.advance(const Duration(seconds: 1));
    final exposure = container
        .read(feedControllerProvider.notifier)
        .tracker
        .end(direction: SwipeDirection.none, velocity: 0);
    expect(exposure, isNotNull);
    expect(exposure!.deliveryId, snapshot.page.items.first.deliveryId);
    expect(state.prefetchHasMore, false);
    expect(find.byTooltip('${testZh.offlineModeBadge} · ${testZh.cachedAt(acquired)}'), findsOneWidget);
    expect(find.text(testZh.demoModeBadge), findsNothing);
    expect(repository.requests, hasLength(1));
    repository.first = liveResult(page);
    await tester.tap(find.byKey(const ValueKey('study-status')));
    await tester.pumpAndSettle();
    expect(container.read(feedControllerProvider).provenance, isA<Live<FeedPage>>());
    expect(find.text(testZh.offlineModeBadge), findsNothing);
    expect(find.byKey(const ValueKey('study-status')), findsNothing);
  });

  testWidgets('HTTP error remains visible with cached data available and no fabricated decks', (tester) async {
    createContainer();
    await tester.runAsync(
      () => store.saveCachedFeedPage(page, scope: AccountScope.fromSession(session), acquiredAt: clock.nowUtc()),
    );
    repository.first = failure;
    repository.deckResult = Failed(failure.error, failure.stackTrace);
    await pumpFeed(tester);
    final state = container.read(feedControllerProvider);
    expect(state.items.first.card.id, page.items.first.card.id);
    expect(find.text(testZh.demoModeBadge), findsNothing);
    expect(find.text(testZh.offlineModeBadge), findsNothing);
    expect(state.error, isNotNull);
    expect(find.text(testError(state.error!)), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('deck-filter-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('deck-option-deck-en-b2')), findsNothing);
  });

  for (final paginationFailure in [
    failure,
    const Failed<FeedPage>(NetworkException('response lost'), StackTrace.empty),
  ]) {
    testWidgets('pagination ${paginationFailure.error.runtimeType} retains content and retries the same cursor', (
      tester,
    ) async {
      createContainer();
      repository.next = paginationFailure;
      await pumpFeed(tester);
      final failed = container.read(feedControllerProvider);
      expect(failed.items, isNotEmpty);
      expect(failed.loadingMore, false);
      expect(failed.error, isNotNull);
      final provenance = failed.provenance;
      final continuation = repository.requests.last;
      expect(failed.prefetchHasMore, true);
      expect(continuation.sessionId, page.sessionId);
      expect(continuation.cursor, page.nextCursor);
      expect(provenance, isA<Live<FeedPage>>());
      expect(find.text(testError(failed.error!)), findsOneWidget);
      final more = FeedPage.fromJson({...page.toJson(), 'items': [], 'next_cursor': 'done'});
      repository.next = liveResult(more);
      await tester.tap(find.text(testZh.retry));
      await tester.pumpAndSettle();
      expect(repository.requests.last, continuation);
      final recovered = container.read(feedControllerProvider);
      expect(recovered.items.length, failed.items.length);
      expect(recovered.loadingMore, false);
      expect(recovered.error, isNull);
      expect(recovered.audioInterrupted, false);
      expect(recovered.prefetchHasMore, false);
      expect(recovered.provenance, same(provenance));
    });
  }

  testWidgets('expired continuation stops pagination and displayed retry starts a fresh context', (tester) async {
    createContainer();
    repository.next = const Failed<FeedPage>(
      ApiException(statusCode: 410, code: 'session_expired', message: 'Feed session expired'),
      StackTrace.empty,
    );
    await pumpFeed(tester);
    final expired = container.read(feedControllerProvider);
    expect(expired.items, isNotEmpty);
    expect(expired.loadingMore, false);
    expect(expired.prefetchHasMore, false);
    expect(expired.error, isNotNull);
    expect(repository.requests, hasLength(2));
    final firstRequestId = repository.requests.first.requestId;
    expect(firstRequestId, isNotNull);
    expect(repository.requests.last.sessionId, page.sessionId);
    expect(repository.requests.last.cursor, page.nextCursor);

    final viewport = find.byType(PageView);
    for (var index = 1; index <= page.items.length; index++) {
      await tester.fling(viewport, Offset(0, -tester.getSize(viewport).height * .8), 1800);
      await tester.pumpAndSettle();
      expect(container.read(feedControllerProvider).currentIndex, index);
    }
    expect(repository.requests, hasLength(2));

    final replacement = Completer<RepositoryResult<FeedPage>>();
    repository.pendingFirst = replacement.future;
    await tester.tap(find.byKey(const ValueKey('reshuffle-feed-button')).hitTestable());
    await tester.pump();
    expect(repository.requests, hasLength(3));
    final restarted = repository.requests.last;
    expect(restarted.requestId, isNotNull);
    expect(restarted.requestId, isNot(firstRequestId));
    expect(restarted.sessionId, isNull);
    expect(restarted.cursor, isNull);
    expect(container.read(feedControllerProvider).items, isEmpty);
    expect(container.read(feedControllerProvider).error, isNull);
    expect(container.read(feedControllerProvider).audioInterrupted, false);

    final freshPage = FeedPage.fromJson({
      ...page.toJson(),
      'session_id': 'fresh-session',
      'next_cursor': 'fresh-cursor',
    });
    repository.pendingFirst = null;
    repository.next = liveResult(testPage(0));
    replacement.complete(liveResult(freshPage));
    await tester.pumpAndSettle();
    expect(container.read(feedControllerProvider).provenance?.value.sessionId, 'fresh-session');
    expect(repository.requests.last.sessionId, 'fresh-session');
    expect(repository.requests.last.cursor, 'fresh-cursor');
    expect(repository.requests.last.requestId, isNull);
  });

  for (final lateResult in [
    liveResult(testPage(0)),
    const Failed<FeedPage>(
      ApiException(statusCode: 410, code: 'session_expired', message: 'Feed session expired'),
      StackTrace.empty,
    ),
  ]) {
    testWidgets('restart rejects late continuation ${lateResult.runtimeType}', (tester) async {
      createContainer();
      final oldContinuation = Completer<RepositoryResult<FeedPage>>();
      repository.pendingNext = oldContinuation.future;
      await pumpFeed(tester);
      expect(container.read(feedControllerProvider).loadingMore, true);
      repository.pendingNext = null;
      repository.next = failure;
      repository.first = liveResult(FeedPage.fromJson({...page.toJson(), 'session_id': 'fresh-session'}));
      container.read(feedControllerProvider.notifier).retry();
      await tester.pumpAndSettle();
      final settled = container.read(feedControllerProvider);
      expect(settled.prefetchHasMore, true);
      expect(settled.provenance?.value.sessionId, 'fresh-session');
      oldContinuation.complete(lateResult);
      await tester.pumpAndSettle();
      expect(container.read(feedControllerProvider), same(settled));
    });
  }

  test('newer deck request owns completion and retirement rejects late decks', () async {
    createContainer();
    final listener = container.listen(feedControllerProvider, (_, _) {});
    addTearDown(listener.close);
    final controller = container.read(feedControllerProvider.notifier);
    final oldDecks = Completer<RepositoryResult<List<Deck>>>();
    repository.pendingDecks = oldDecks.future;
    final oldRequest = controller.loadDecks();
    repository.pendingDecks = null;
    repository.deckResult = liveResult([Deck.fromJson(loadFixture('deck.json'))]);
    await controller.loadDecks();
    final settled = container.read(feedControllerProvider);
    oldDecks.complete(Failed(failure.error, failure.stackTrace));
    await oldRequest;
    expect(container.read(feedControllerProvider), same(settled));
    final lateDecks = Completer<RepositoryResult<List<Deck>>>();
    repository.pendingDecks = lateDecks.future;
    final lateRequest = controller.loadDecks();
    await container.read(sessionProvider.notifier).logout();
    final retired = container.read(feedControllerProvider);
    lateDecks.complete(liveResult([]));
    await lateRequest;
    expect(container.read(feedControllerProvider), same(retired));
  });

  test('controller rebuild rejects decks admitted before rebuild', () async {
    createContainer();
    final listener = container.listen(feedControllerProvider, (_, _) {});
    addTearDown(listener.close);
    final oldDecks = Completer<RepositoryResult<List<Deck>>>();
    repository.pendingDecks = oldDecks.future;
    final oldRequest = container.read(feedControllerProvider.notifier).loadDecks();
    container.invalidate(feedControllerProvider);
    final rebuilt = container.read(feedControllerProvider.notifier);
    repository.pendingDecks = null;
    repository.deckResult = liveResult([Deck.fromJson(loadFixture('deck.json'))]);
    await rebuilt.loadDecks();
    final settled = container.read(feedControllerProvider);
    oldDecks.complete(Failed(failure.error, failure.stackTrace));
    await oldRequest;
    expect(container.read(feedControllerProvider), same(settled));
    await container.read(sessionProvider.notifier).logout();
  });

  for (final cached in [false, true]) {
    for (final decksFail in [false, true]) {
      testWidgets('delayed decks settle across feed retry cached=$cached decksFail=$decksFail', (tester) async {
        final decks = Completer<RepositoryResult<List<Deck>>>();
        repository.pendingDecks = decks.future;
        repository.first = cached
            ? Cached(page, scope: AccountScope.fromSession(session), acquiredAt: clock.nowUtc(), cause: failure)
            : failure;
        createContainer();
        await pumpFeed(tester);
        expect(container.read(feedControllerProvider).decksLoading, true);
        repository.first = liveResult(page);
        await tester.tap(cached ? find.byKey(const ValueKey('study-status')) : find.text(testZh.retry));
        await tester.pumpAndSettle();
        final deck = Deck.fromJson(loadFixture('deck.json'));
        decks.complete(decksFail ? Failed(failure.error, failure.stackTrace) : liveResult([deck]));
        await tester.pumpAndSettle();
        final state = container.read(feedControllerProvider);
        expect(state.decksLoading, false);
        await tester.tap(find.byKey(const ValueKey('deck-filter-button')));
        await tester.pumpAndSettle();
        expect(find.byType(CircularProgressIndicator), findsNothing);
        if (decksFail) {
          expect(state.decksError, isNotNull);
          expect(find.text(testError(state.decksError!)), findsOneWidget);
          expect(find.text(testZh.retry), findsOneWidget);
        } else {
          expect(state.decksError, isNull);
          expect(find.byKey(ValueKey('deck-option-${deck.id}')), findsOneWidget);
        }
      });
    }
  }

  for (final cached in [false, true]) {
    testWidgets('retry of empty page clears discarded provenance cached=$cached', (tester) async {
      final empty = FeedPage.fromJson({...page.toJson(), 'items': []});
      repository.first = cached
          ? Cached(empty, scope: AccountScope.fromSession(session), acquiredAt: clock.nowUtc(), cause: failure)
          : Live(
              empty,
              scope: AccountScope.fromSession(session),
              acquiredAt: clock.nowUtc(),
              persistenceFailure: Failed<void>(StateError('Disk unavailable'), StackTrace.empty),
            );
      createContainer();
      await pumpFeed(tester);
      expect(container.read(feedControllerProvider).lifecycle, isA<FeedEmpty>());
      repository.first = failure;
      container.read(feedControllerProvider.notifier).retry();
      await tester.pumpAndSettle();
      expect(container.read(feedControllerProvider).provenance, isNull);
      expect(container.read(feedControllerProvider).lifecycle, isA<FeedError>());
      expect(find.text(testZh.offlineModeBadge), findsNothing);
      expect(find.text(testZh.snapshotSaveFailed), findsNothing);
    });

    for (final changeDeck in [false, true]) {
      testWidgets('failed replacement clears discarded provenance cached=$cached changeDeck=$changeDeck', (
        tester,
      ) async {
        repository.first = cached
            ? Cached(page, scope: AccountScope.fromSession(session), acquiredAt: clock.nowUtc(), cause: failure)
            : Live(
                page,
                scope: AccountScope.fromSession(session),
                acquiredAt: clock.nowUtc(),
                persistenceFailure: Failed<void>(StateError('Disk unavailable'), StackTrace.empty),
              );
        createContainer();
        await pumpFeed(tester);
        expect(
          cached ? find.byKey(const ValueKey('study-status')) : find.text(testZh.snapshotSaveFailed),
          findsOneWidget,
        );
        final replacement = Completer<RepositoryResult<FeedPage>>();
        repository.pendingFirst = replacement.future;
        final controller = container.read(feedControllerProvider.notifier);
        if (changeDeck) {
          controller.selectDeck('deck-b');
        } else {
          controller.retry();
        }
        await tester.pump();
        expect(container.read(feedControllerProvider).items, isEmpty);
        expect(container.read(feedControllerProvider).provenance, isNull);
        replacement.complete(failure);
        await tester.pumpAndSettle();
        final state = container.read(feedControllerProvider);
        expect(state.lifecycle, isA<FeedError>());
        expect(state.items, isEmpty);
        expect(state.provenance, isNull);
        expect(find.text(testZh.offlineModeBadge), findsNothing);
        expect(find.text(testZh.cachedAt(clock.nowUtc())), findsNothing);
        expect(find.text(testZh.snapshotSaveFailed), findsNothing);
        expect(find.text(testError(state.error!)), findsOneWidget);
      });
    }
  }

  for (final statsFails in [true, false]) {
    testWidgets('statistics and favorites independently show failure statsFails=$statsFails', (tester) async {
      createContainer();
      if (statsFails) {
        repository.statistics = Failed(failure.error, failure.stackTrace);
      } else {
        repository.starred = Failed(failure.error, failure.stackTrace);
      }
      await pumpFeed(tester);
      container.read(feedControllerProvider.notifier).onDoubleTap(0);
      await tester.tap(find.byKey(const ValueKey('stats-starred-button')));
      await tester.pumpAndSettle();
      expect(find.byKey(ValueKey(statsFails ? 'stats-error' : 'starred-error')), findsOneWidget);
      if (statsFails) {
        expect(find.byKey(ValueKey('starred-card-${card.id}')), findsOneWidget);
        expect(find.text(testZh.statsTotalCards), findsNothing);
      } else {
        expect(find.text(testZh.statsTotalCards), findsOneWidget);
        expect(find.textContaining(testZh.pendingFavorites), findsOneWidget);
        final original = LearningStats.fromJson(loadFixture('learning-stats.json'));
        expect(find.text('${original.starredCards}'), findsWidgets);
      }
      expect(find.text(testZh.demoModeBadge), findsNothing);
    });
  }

  testWidgets('failed follow-up shows attempted question and retries it without old answer', (tester) async {
    createContainer();
    await pumpFeed(tester);
    unawaited(showDeepExplainDrawer(tester.element(find.byType(FeedScreen)), card));
    await tester.pumpAndSettle();
    expect(find.text(testZh.explainSummary), findsOneWidget);
    expect(find.text(testZh.privacyHeuristic), findsOneWidget);
    repository.explanation = Failed(failure.error, failure.stackTrace);
    await tester.ensureVisible(find.byKey(const ValueKey('explain-question-field')));
    await tester.enterText(find.byKey(const ValueKey('explain-question-field')), 'Attempted question');
    await tester.ensureVisible(find.byKey(const ValueKey('explain-send-button')));
    await tester.tap(find.byKey(const ValueKey('explain-send-button')));
    await tester.pumpAndSettle();
    expect(find.text('Attempted question'), findsOneWidget);
    expect(find.byKey(const ValueKey('explanation-error')), findsOneWidget);
    expect(find.text(testZh.explainSummary), findsOneWidget);
    repository.explanation = null;
    await tester.ensureVisible(find.text(testZh.retry));
    await tester.tap(find.text(testZh.retry));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('explanation-error')), findsNothing);
    expect(find.text(testZh.explainSummary), findsOneWidget);
    expect(repository.explainRequests.last.question, 'Attempted question');
  });

  testWidgets('a pending paid explanation offers check again with the same request ID', (tester) async {
    final pending = {
      ...loadFixture('card-explanation.json'),
      'provider': 'builtin-heuristic',
      'operation': {'request_id': 'pending-request', 'disposition': 'pending'},
    };
    repository.explanation = liveResult(CardExplanation.fromJson(pending));
    createContainer();
    await pumpFeed(tester);
    unawaited(showDeepExplainDrawer(tester.element(find.byType(FeedScreen)), card));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('explanation-pending')), findsOneWidget);
    final firstId = repository.lastExplainRequestId;
    expect(firstId, isNotEmpty);

    repository.explanation = liveResult(
      CardExplanation.fromJson({...loadFixture('card-explanation.json'), 'provider': 'openai:example-model'}),
    );
    await tester.ensureVisible(find.text(testZh.explainCheckAgain));
    await tester.tap(find.text(testZh.explainCheckAgain));
    await tester.pumpAndSettle();
    expect(repository.lastExplainRequestId, firstId);
    expect(repository.explainRequests, hasLength(2));
    expect(find.byKey(const ValueKey('explanation-pending')), findsNothing);
  });

  for (final locale in [const Locale('zh'), const Locale('en')]) {
    testWidgets('confirmed AI keeps follow-ups and fallback discloses its source in $locale', (tester) async {
      final s = lookupAppLocalizations(locale);
      repository.explanation = liveResult(
        CardExplanation.fromJson({...loadFixture('card-explanation.json'), 'provider': 'openai:example-model'}),
      );
      createContainer();
      await pumpFeed(tester, locale: locale);
      await tester.tap(find.byTooltip(s.cardMoreActions));
      await tester.pumpAndSettle();
      await tester.tap(find.text(s.keyPointsTitle));
      await tester.pumpAndSettle();
      expect(find.text(s.deepExplainTitle), findsOneWidget);
      expect(repository.lastExplainLocale, locale.languageCode);
      expect(repository.lastExplainRequestId, isNotEmpty);
      expect(find.text(s.privacyHeuristic), findsNothing);
      expect(find.text(s.privacyHeuristicExternalFallback), findsNothing);
      expect(find.text('openai:example-model'), findsNothing);
      final question = find.byKey(const ValueKey('explain-question-field'));
      await tester.ensureVisible(question);
      await tester.enterText(question, 'More examples');
      repository.explanation = null;
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      expect(repository.explainRequests.last.question, 'More examples');
      expect(find.text(s.keyPointsTitle), findsOneWidget);
      expect(find.textContaining(locale.languageCode == 'zh' ? '未经教师审核' : 'A teacher hasn’t reviewed'), findsOneWidget);
      expect(
        find.textContaining(locale.languageCode == 'zh' ? '可能已经向该服务发送了数据' : 'may have already sent data'),
        findsOneWidget,
      );
      expect(find.text(s.deepExplainTitle), findsNothing);
      expect(find.text('builtin-heuristic'), findsNothing);
    });
  }

  testWidgets('explicit demo selection persists and remains labeled with demo provenance', (tester) async {
    createContainer();
    await tester.runAsync(() async {
      await container.read(sessionProvider.notifier).logout();
      await container.read(sessionRestorationProvider.future);
    });
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: RootGate()),
      ),
    );
    await tester.pumpAndSettle();
    repository.first = Demo(page, acquiredAt: clock.nowUtc());
    await tester.runAsync(() async {
      final selected = Completer<void>();
      final subscription = container.listen(sessionProvider, (_, next) {
        if (next?.mode == ConnectionMode.demo && !selected.isCompleted) selected.complete();
      });
      await tester.tap(find.byKey(const ValueKey('select-demo-button')));
      await selected.future;
      subscription.close();
    });
    await tester.pumpAndSettle();
    expect(store.loadSession()?.mode, ConnectionMode.demo);
    expect(container.read(accountScopeProvider), const AccountScope.demo());
    expect(container.read(sessionProvider)?.mode, ConnectionMode.demo);
    expect(find.text(testZh.demoModeBadge), findsOneWidget);
    expect(container.read(feedControllerProvider).prefetchHasMore, false);
    final raw = prefs.getString(PrefsKeys.session)!;
    expect(Session.fromJson(jsonDecode(raw) as Map<String, dynamic>).mode, ConnectionMode.demo);
    expect(prefs.getKeys().where((key) => key.startsWith('ltk.feed_snapshot.v2.')), isEmpty);
    await tester.tap(find.widgetWithText(NavigationTab, testZh.navProfile));
    await tester.pumpAndSettle();
    await tester.tap(find.text(testZh.settings));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text(testZh.leaveDemo), 300);
    await tester.ensureVisible(find.text(testZh.leaveDemo));
    await tester.pumpAndSettle();
    await tester.tap(find.text(testZh.leaveDemo));
    await tester.pumpAndSettle();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(container.read(accountScopeProvider), isNull);
    expect(prefs.containsKey('ltk.feedback_queue.v2.${scopeKey(AccountScope.fromSession(session))}'), false);
    expect(tester.widget<FilledButton>(find.byKey(const ValueKey('connect-button'))).onPressed, isNotNull);
    expect(tester.widget<TextButton>(find.byKey(const ValueKey('select-demo-button'))).onPressed, isNotNull);
    expect(find.byType(SegmentedButton<ConnectionMode>), findsNothing);
    final controller = container.read(connectControllerProvider.notifier);
    repository.first = liveResult(page);
    await tester.enterText(find.byKey(const ValueKey('server-url-field')), session.baseUrl);
    await tester.tap(find.byKey(const ValueKey('connect-button')));
    await tester.pumpAndSettle();
    expect(container.read(sessionProvider), isNull);
    await tester.tap(find.byKey(const ValueKey('start-learning-button')));
    await tester.pumpAndSettle();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(container.read(connectControllerProvider.notifier), same(controller));
    expect(container.read(sessionProvider)?.baseUrl, session.baseUrl);
    expect(container.read(sessionProvider)?.mode, ConnectionMode.selfHosted);
    expect(find.byType(FeedScreen), findsOneWidget);
    expect(find.text(testZh.demoModeBadge), findsNothing);
  });

  testWidgets('snapshot failure remains visible after pagination and retries the first page', (tester) async {
    createContainer();
    repository.first = Live(
      page,
      scope: AccountScope.fromSession(session),
      acquiredAt: clock.nowUtc(),
      persistenceFailure: Failed<void>(StateError('Disk unavailable'), StackTrace.empty),
    );
    await pumpFeed(tester);
    expect(find.text(testZh.snapshotSaveFailed), findsOneWidget);
    expect(container.read(feedControllerProvider).error, isNull);
    expect(container.read(feedControllerProvider).audioInterrupted, false);
    repository.first = liveResult(page);
    await tester.tap(find.text(testZh.retry));
    await tester.pumpAndSettle();
    expect(repository.requests.where((r) => r.cursor == null), hasLength(2));
    expect(find.text(testZh.snapshotSaveFailed), findsNothing);
  });

  testWidgets('401 retires the session and preserves the authentication error on connect screen', (tester) async {
    createContainer();
    repository.first = const Failed(
      ApiException(statusCode: 401, code: 'unauthorized', message: 'Session expired'),
      StackTrace.empty,
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: RootGate()),
      ),
    );
    await tester.pumpAndSettle();
    expect(container.read(sessionProvider), isNull);
    expect(find.byKey(const ValueKey('connect-button')), findsOneWidget);
    expect(
      find.text(testError(const ApiException(statusCode: 401, code: 'unauthorized', message: 'Session expired'))),
      findsOneWidget,
    );
    expect(find.text(testZh.demoModeBadge), findsNothing);
  });

  test('legacy sentinel sessions migrate to demo selected while new normal demo host remains live', () {
    for (final url in ['', 'http://demo', 'demo://local', 'offline://local']) {
      final json = {
        ...session.toJson(),
        'base_url': url,
        'access_token': 'legacy-demo-token',
        'expires_at': '2000-01-01T00:00:00Z',
      }..remove('connection_version');
      final migrated = Session.fromJson(json);
      expect(migrated.mode, ConnectionMode.demo);
      expect(migrated.accessToken, isNull);
      expect(migrated.expiresAt, isNull);
      expect(AccountScope.fromSession(migrated), const AccountScope.demo());
      expect(Session.fromJson(migrated.toJson()).mode, ConnectionMode.demo);
    }
    final ordinary = Session.fromJson({...session.toJson(), 'base_url': 'http://demo'});
    expect(ordinary.mode, ConnectionMode.selfHosted);
    expect(AccountScope.fromSession(ordinary).kind, 'single-user');
  });

  test('invalid connection input produces a visible validation error without selecting demo', () async {
    createContainer();
    await container.read(sessionProvider.notifier).logout();
    for (final url in ['', 'offline://local', 'demo://local']) {
      await container.read(connectControllerProvider.notifier).probe(url);
      expect(container.read(connectControllerProvider).error, isNotNull);
      expect(container.read(sessionProvider), isNull);
    }
  });

  test('reset cancels pending demo selection without changing newer connect state', () async {
    createContainer();
    await container.read(sessionProvider.notifier).logout();
    final controller = container.read(connectControllerProvider.notifier);
    final selecting = controller.selectDemo();
    controller.reset();
    final newer = container.read(connectControllerProvider);
    await selecting;
    expect(container.read(connectControllerProvider), same(newer));
    expect(container.read(sessionProvider), isNull);
    expect(store.loadSession(), isNull);
  });
}
