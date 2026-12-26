import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/app.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/data/storage/appearance_store.dart';
import 'package:memoswish/data/storage/secure_session_store.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/domain/ports/audio_session.dart';
import 'package:memoswish/engine/lifecycle/feed_lifecycle.dart';
import 'package:memoswish/presentation/appearance/appearance_controller.dart';
import 'package:memoswish/presentation/community/guest_feed.dart';
import 'package:memoswish/presentation/connect/connect_controller.dart';
import 'package:memoswish/presentation/feed/feed_controller.dart';
import 'package:memoswish/presentation/feed/reader_screen.dart';
import 'package:memoswish/presentation/feed/widgets/card_view.dart';
import 'package:memoswish/presentation/feed/widgets/study_loading_card.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/layout/main_navigation.dart';
import 'package:memoswish/presentation/privacy/privacy_controller.dart';
import 'package:memoswish/presentation/privacy/privacy_screen.dart';
import 'package:memoswish/presentation/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/secure_session_store_test.dart' show MemoryVault;
import '../support/fakes.dart';
import '../support/library_fakes.dart';
import '../support/session_fakes.dart';
import 'privacy_test.dart' show eligible, policy, record;

const origin = 'https://example.com';
final en = lookupAppLocalizations(const Locale('en'));
const manifest = PrefetchManifest(windowBefore: 3, windowAfter: 5, entries: []);

FeedPage page(String id, List<String> cards, {Map<String, LearnCard> overrides = const {}}) => FeedPage(
  sessionId: id,
  items: [
    for (final (slot, id) in cards.indexed)
      FeedItem(slot: slot, reason: FeedReason.new_, card: overrides[id] ?? testCard(id), deliveryId: 'delivery-$id'),
  ],
  nextCursor: 'next-$id',
  prefetch: manifest,
  generatedAt: DateTime.utc(2026),
);

class StartupAudioPlayer extends FakeAudioTrackPlayer implements AudioBackendReadiness {
  StartupAudioPlayer(super.name);

  @override
  bool get backendReady => loaded != null;

  @override
  int get decodedBytes => 4;
}

class StartupFixture {
  StartupFixture({
    this.onlyOwn = true,
    this.libraryEnabled = false,
    this.starred = false,
    this.cardOverrides = const {},
    MemoryVault? vault,
  }) : vault = vault ?? MemoryVault();

  final bool onlyOwn;
  final bool libraryEnabled;
  final bool starred;
  bool libraryHasCard = true;
  final Map<String, LearnCard> cardOverrides;
  final MemoryVault vault;
  final clock = FakeClock();
  final players = <StartupAudioPlayer>[];
  late final scheduler = ManualScheduler(clock);
  late final backlog = libraryEnabled ? StartupOutbox() : MemoryFeedbackQueueStore();
  late final cached = page('cached-session', ['pip', 'grep', 'cached-unseen'], overrides: cardOverrides);
  late final live = page('live-session', ['node', 'pip', 'git'], overrides: cardOverrides);
  var currentPolicy = Completer<Object>();
  var currentState = Completer<PrivacyState>();
  PrivacyState? committedPrivacy;
  Completer<DioExceptionType?>? privacyResponse;
  final livePage = Completer<FeedPage>();
  final guestPage = Completer<AnonymousCommunityFeed>();
  final requests = <(String, String?)>[];
  final uploads = <FeedbackBatch>[];
  final feedModes = <bool>[];
  final feedLanguages = <String?>[];
  final favorites = <FavoriteCommand>[];
  final controls = <CardControlCommand>[];
  final privacyUpdates = <PrivacyUpdate>[];
  int frames = 0;
  Duration? firstFrame;
  late ProviderContainer container;

  MemoswishApi api(String url, {String? accessToken, ConnectionMode mode = ConnectionMode.selfHosted}) {
    final client = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) async {
            final path = request.uri.path;
            requests.add((path, request.headers['Authorization'] as String?));
            if (path == '/v1/auth/sessions/current' && request.method == 'DELETE') {
              handler.resolve(Response<String>(requestOptions: request, statusCode: 204));
              return;
            }
            final body = switch (path) {
              '/v1/server-info' => loadFixture('server-info.json'),
              '/v1/privacy/policy' => await currentPolicy.future,
              '/v1/privacy/state' =>
                request.method == 'POST'
                    ? await updatePrivacy(request.data as Map<String, dynamic>)
                    : (await currentState.future).toJson(),
              '/v1/account/memberships' => [],
              '/v1/auth/sessions/workspace' => selectWorkspace(request.data as Map<String, dynamic>),
              '/v1/me/feed-preferences' => {'only_own_knowledge': onlyOwn},
              '/v1/feed' => await loadFeed(request.uri.queryParameters),
              '/v1/library' => LibraryPage(
                items: [
                  if (libraryHasCard)
                    LibraryEntry(
                      card: testCard('pip'),
                      favorite: FavoriteState(cardId: 'pip', starred: starred, revision: 7),
                    ),
                ],
              ).toJson(),
              '/v1/library/pip/favorite' => saveFavorite(request.data as Map<String, dynamic>),
              '/v1/learning/cards/pip/control' => cardControl(request.data),
              '/v1/decks' => [],
              '/v1/community/feed' => (await guestPage.future).toJson(),
              '/v1/feedback' => submit(request.data as Map<String, dynamic>),
              _ => null,
            };
            if (body is NetworkException || body is DioExceptionType) {
              handler.reject(
                DioException(
                  requestOptions: request,
                  type: body is DioExceptionType ? body : DioExceptionType.connectionError,
                ),
              );
            } else {
              handler.resolve(Response<String>(requestOptions: request, data: jsonEncode(body), statusCode: 200));
            }
          },
        ),
      );
    return MemoswishApi(baseUrl: url, accessToken: accessToken, dio: client, mode: mode);
  }

  Future<Map<String, dynamic>> loadFeed(Map<String, dynamic> query) async {
    final mixed = query['include_community'] == 'true';
    feedModes.add(mixed);
    feedLanguages.add(query['preferred_community_language'] as String?);
    final feed = query['cursor'] == null ? await livePage.future : page('live-session', []);
    if (!mixed) return feed.toJson();
    return MixedFeedPage(
      sessionId: feed.sessionId,
      items: feed.items.map(MixedLearningItem.new).toList(),
      nextCursor: feed.nextCursor,
      prefetch: feed.prefetch,
      generatedAt: feed.generatedAt,
    ).toJson();
  }

  Future<Object> updatePrivacy(Map<String, dynamic> json) async {
    final update = PrivacyUpdate.fromJson(json);
    privacyUpdates.add(update);
    final result = committedPrivacy = PrivacyState(
      revision: update.expectedRevision + 1,
      accountRecords: [
        record('notice', 'n1', decision: update.decision),
        record('terms', 't1'),
        record('age', 'n1', value: 'region-a'),
      ],
    );
    final error = await privacyResponse?.future;
    return error ?? result.toJson();
  }

  Map<String, dynamic> selectWorkspace(Map<String, dynamic> json) {
    final tenant = json['tenant_id'] as String;
    return credential('workspace-$tenant', tenant: tenant).toJson();
  }

  Map<String, dynamic> saveFavorite(Map<String, dynamic> json) {
    final command = FavoriteCommand.fromJson(json);
    favorites.add(command);
    return FavoriteState(cardId: 'pip', starred: command.desiredState, revision: command.expectedRevision + 1).toJson();
  }

  Map<String, dynamic> cardControl(Object? body) {
    if (body == null) return const LearnerCardControl(cardId: 'pip', revision: 1, suspended: false).toJson();
    final command = CardControlCommand.fromJson(body as Map<String, dynamic>);
    controls.add(command);
    return LearnerCardControl(cardId: 'pip', revision: 2, suspended: command.action == 'suspend').toJson();
  }

  Map<String, dynamic> submit(Map<String, dynamic> json) {
    final batch = FeedbackBatch.fromJson(json);
    uploads.add(batch);
    return FeedbackAck(accepted: batch.events.length, duplicates: 0).toJson();
  }

  Future<void> mount(
    WidgetTester tester, {
    bool withCache = true,
    bool guest = false,
    bool restart = false,
    String? shortCredential,
    Future<void> Function(ProviderContainer)? beforeMount,
  }) async {
    final dir = Directory.systemTemp.createTempSync('startup-sequence-');
    addTearDown(() => dir.deleteSync(recursive: true));
    if (!restart) SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    if (restart) await prefs.reload();
    final saved = opaque(clock, workspace: true);
    final original = libraryEnabled
        ? Session(
            mode: saved.mode,
            baseUrl: saved.baseUrl,
            serverInfo: ServerInfo.fromJson({
              ...saved.serverInfo.toJson(),
              'features': [...saved.serverInfo.features, 'personal-library-v1'],
            }),
            accountCredentials: saved.accountCredentials,
            workspaceCredentials: saved.workspaceCredentials,
          )
        : saved;
    final session = switch (shortCredential) {
      'account' => original.withCredentials(
        workspace: SessionCredential(
          original.workspaceCredentials!.response,
          clock.nowUtc().add(const Duration(hours: 1)),
        ),
      ),
      'workspace' => original.withCredentials(
        root: SessionCredential(original.accountCredentials!.response, clock.nowUtc().add(const Duration(hours: 1))),
      ),
      _ => original,
    };
    final store = SecureSessionStore(prefs, vault);
    await store.initialize();
    if (!restart && !guest) await store.saveSession(session);
    if (!restart) await store.saveSettings(const AppSettings(locale: 'en'));
    if (!restart && withCache && !guest) {
      await store.saveCachedFeedPage(cached, scope: AccountScope.fromSession(session), acquiredAt: clock.nowUtc());
    }
    container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        appearanceStoreProvider.overrideWithValue(AppearanceStore(prefs, () async => dir)),
        appearanceInitializationProvider.overrideWith((ref) async {}),
        sessionStoreProvider.overrideWithValue(store),
        feedbackQueueStoreProvider.overrideWithValue(backlog),
        assetRepositoryProvider.overrideWithValue(FakeAssetRepository()),
        audioBackendFactoryProvider.overrideWithValue((name) {
          final player = StartupAudioPlayer(name);
          players.add(player);
          return player;
        }),
        audioSessionProvider.overrideWithValue(SilentAudioSession()),
        audioPayloadInspectorProvider.overrideWithValue((_) async => 4),
        clockProvider.overrideWithValue(clock),
        schedulerProvider.overrideWithValue(scheduler),
        publicServerUrlProvider.overrideWithValue(origin),
        apiFactoryProvider.overrideWithValue(api),
      ],
    );
    addTearDown(container.dispose);
    await beforeMount?.call(container);
    final started = Stopwatch()..start();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MemoswishApp(
          onFirstMeaningfulFrame: () {
            frames++;
            firstFrame = started.elapsed;
          },
        ),
      ),
    );
    await tick(tester);
  }

  Future<void> tick(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(find.byKey(const ValueKey('local-learning-screen'), skipOffstage: false), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    }
  }

  FeedViewState get state => container.read(feedControllerProvider);
  String get currentId => state.items[state.currentIndex - state.baseOffset].card.id;

  void expectLocalOnly() {
    expect(
      requests,
      everyElement(
        predicate<(String, String?)>(
          (request) =>
              request == ('/v1/server-info', null) ||
              const ['/v1/privacy/policy', '/v1/privacy/state'].contains(request.$1),
        ),
      ),
    );
    expect(uploads, isEmpty);
  }

  Future<void> step(WidgetTester tester) async {
    clock.advance(const Duration(seconds: 1));
    await tester.tap(find.byTooltip(en.cardMoreActions));
    await tester.pumpAndSettle();
    await tester.tap(find.text(en.nextCard));
    await tester.pumpAndSettle();
    await tick(tester);
  }
}

class StartupOutbox extends MemoryFeedbackQueueStore with FavoriteMemory {}

Future<void> settleSessionTransition(WidgetTester tester, Future<void> operation) async {
  var done = false;
  final completion = operation.whenComplete(() => done = true);
  for (var i = 0; i < 100 && !done; i++) {
    await tester.pump(const Duration(milliseconds: 16));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  }
  expect(done, isTrue, reason: 'Expected the session transition to finish');
  await completion;
}

void main() {
  testWidgets('a retained page begins dwell only when Study is visible and settled', (tester) async {
    final fixture = StartupFixture();
    await fixture.mount(tester);
    final controller = fixture.container.read(feedControllerProvider.notifier);
    final pages = tester.widget<PageView>(find.byType(PageView)).controller!;
    expect(controller.tracker.currentCardId, 'pip');

    await tester.tap(find.widgetWithText(NavigationDestination, en.navProfile));
    await tester.pumpAndSettle();
    pages.jumpToPage(1);
    await tester.pumpAndSettle();
    expect(fixture.currentId, 'grep');
    expect(controller.tracker.isActive, isFalse);
    expect(await fixture.backlog.load(), isEmpty);
    fixture.clock.advance(const Duration(seconds: 3));

    final shownAt = fixture.clock.nowUtc();
    await tester.tap(find.widgetWithText(NavigationDestination, en.navStudy));
    await tester.pumpAndSettle();
    expect(controller.tracker.currentCardId, 'grep');
    expect(controller.tracker.currentDwellMs(), 0);
    await fixture.step(tester);
    final queued = (await fixture.backlog.load()).single;
    expect(queued.sessionId, 'cached-session');
    expect(queued.event.cardId, 'grep');
    expect(queued.event.shownAt, shownAt);
    expect(queued.event.dwellTimeMs, 1000);
  });

  testWidgets('cached card keeps its reading back during startup handoff and drops its saved mark once online', (
    tester,
  ) async {
    final fixture = StartupFixture();
    await fixture.mount(tester);
    final header = find.byKey(const ValueKey('deck-filter-button'));
    final status = find.byKey(const ValueKey('study-status'));
    final details = '${en.startupSavedCard} · ${en.cachedAt(fixture.clock.nowUtc())}';
    final back = find.text('back pip').hitTestable();
    final flip = find.byTooltip(en.flip).hitTestable();

    expect(header, findsOneWidget);
    expect(find.byTooltip(details), findsOneWidget);
    await tester.tap(flip);
    await tester.pumpAndSettle();
    expect(back, findsOneWidget);
    expect(header, findsNothing);
    expect(status, findsNothing);

    await tester.tap(find.byTooltip(en.cardMoreActions));
    await tester.pumpAndSettle();
    expect(find.text(details).hitTestable(), findsOneWidget);
    expect(find.text(en.showStudyTopBar), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(status, findsNothing);

    fixture.currentPolicy.complete(policy.toJson());
    fixture.currentState.complete(eligible());
    fixture.livePage.complete(fixture.live);
    await fixture.tick(tester);
    expect(fixture.currentId, 'pip');
    expect(back, findsOneWidget);
    expect(header, findsNothing);
    expect(status, findsNothing);

    await tester.tap(flip);
    await tester.pumpAndSettle();
    expect(find.text('front pip').hitTestable(), findsOneWidget);
    expect(header.hitTestable(), findsOneWidget);
    // 已经连上，存在手机上的那张和刚取来的没有区别，不再标出。
    expect(find.byTooltip(details), findsNothing);
    expect(status, findsNothing);

    await tester.tap(flip);
    await tester.pumpAndSettle();
    await fixture.step(tester);
    expect(fixture.currentId, 'node');
    expect(header.hitTestable(), findsOneWidget);
    expect(status, findsNothing);
  });

  testWidgets('cached online sequence keeps the visible card and its original exposure identity', (tester) async {
    final fixture = StartupFixture();
    await fixture.mount(tester);
    expect(fixture.frames, 1);
    expect(fixture.firstFrame, isNotNull);
    expect(find.byType(MainNavigation), findsOneWidget);
    expect(fixture.currentId, 'pip');
    expect(find.byType(LearnCardView), findsOneWidget);
    fixture.expectLocalOnly();

    fixture.currentPolicy.complete(policy.toJson());
    await fixture.tick(tester);
    expect(fixture.currentId, 'pip');
    fixture.expectLocalOnly();
    expect(fixture.requests, contains(('/v1/privacy/policy', null)));
    expect(fixture.requests, contains(('/v1/privacy/state', 'Bearer access-workspace-a')));

    await fixture.step(tester);
    expect(fixture.currentId, 'grep');
    final queued = (await fixture.backlog.load()).single;
    expect(queued.sessionId, 'cached-session');
    expect(queued.event.deliveryId, 'delivery-pip');
    expect(queued.event.slot, 0);
    fixture.expectLocalOnly();

    fixture.currentState.complete(eligible());
    await fixture.tick(tester);
    final cardKey = tester
        .widget<LearnCardView>(find.byWidgetPredicate((widget) => widget is LearnCardView && widget.isActive))
        .key;
    final viewport = find.byKey(const ValueKey('tiktok-viewport'));
    final before = tester.getRect(viewport);
    final controller = fixture.container.read(feedControllerProvider.notifier);
    controller.onSwipeStarted();
    expect(fixture.state.lifecycle, isA<FeedSettling>());
    fixture.livePage.complete(page('live-session', ['node', 'pip', 'git', 'grep']));
    await fixture.tick(tester);
    expect(fixture.state.items.map((item) => item.card.id), ['pip', 'grep', 'cached-unseen']);
    controller.onSwipeSettled(fixture.state.currentIndex, 0);
    await fixture.tick(tester);
    expect(fixture.currentId, 'grep');
    expect(fixture.state.items.map((item) => item.card.id), ['pip', 'grep', 'node', 'git']);
    expect(find.byKey(cardKey!), findsOneWidget);
    expect(tester.getRect(viewport), before);

    await fixture.step(tester);
    expect(fixture.currentId, 'node');
    final cachedFlush = fixture.container.read(feedbackUploaderProvider).flush(force: true);
    await fixture.tick(tester);
    await cachedFlush;
    expect(fixture.uploads.single.sessionId, 'cached-session');
    expect(fixture.uploads.single.events.map((event) => event.deliveryId), ['delivery-pip', 'delivery-grep']);

    await fixture.step(tester);
    expect(fixture.currentId, 'git');
    final liveFlush = fixture.container.read(feedbackUploaderProvider).flush(force: true);
    await fixture.tick(tester);
    await liveFlush;
    expect(fixture.uploads.last.sessionId, 'live-session');
    expect(fixture.uploads.last.events.single.deliveryId, 'delivery-node');
    expect(fixture.uploads.last.events.single.slot, 0);

    final checked = fixture.requests.where((request) => request.$1 == '/v1/privacy/policy').length;
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await fixture.tick(tester);
    expect(fixture.currentId, 'git');
    expect(fixture.requests.where((request) => request.$1 == '/v1/privacy/policy'), hasLength(checked));
  });

  for (final due in [0, 1]) {
    testWidgets('a cached card is reviewed only if it may still be waiting, with due=$due', (tester) async {
      final fixture = StartupFixture();
      await fixture.mount(tester);
      expect(fixture.currentId, 'pip');
      fixture.currentPolicy.complete(policy.toJson());
      fixture.currentState.complete(eligible());
      fixture.livePage.complete(
        FeedPage.fromJson({
          ...page('live-session', ['node', 'git']).toJson(),
          'progress': {'due': due, 'new': 0, 'practice': 1},
        }),
      );
      await fixture.tick(tester);
      expect(fixture.currentId, 'pip');
      await fixture.step(tester);
      expect(fixture.currentId, 'node');
      await fixture.step(tester);
      expect(fixture.currentId, 'git');
      final flush = fixture.container.read(feedbackUploaderProvider).flush(force: true);
      await fixture.tick(tester);
      await flush;
      final uploaded = fixture.uploads.expand((batch) => batch.events).map((event) => event.deliveryId);
      expect(uploaded, [if (due > 0) 'delivery-pip', 'delivery-node']);
    });
  }

  testWidgets('cached offline start keeps the shell and holds all uploads', (tester) async {
    final fixture = StartupFixture();
    await fixture.mount(tester);
    final viewport = find.byKey(const ValueKey('tiktok-viewport'));
    final before = tester.getRect(viewport);
    fixture.currentPolicy.complete(const NetworkException('Offline'));
    await fixture.tick(tester);
    expect(find.byKey(const ValueKey('study-status')), findsOneWidget);
    expect(find.textContaining(en.offlineModeBadge), findsOneWidget);
    expect(fixture.currentId, 'pip');
    expect(tester.getRect(viewport), before);
    await fixture.step(tester);
    final api = fixture.container.read(apiProvider)!;
    final event = (await fixture.backlog.load()).single;
    await expectLater(
      api.submitFeedback(
        FeedbackBatch(
          sessionId: event.sessionId,
          clientId: 'test',
          sentAt: fixture.clock.nowUtc(),
          events: [event.event],
        ),
      ),
      throwsA(isA<RequestException>()),
    );
    await expectLater(api.decks(), throwsA(isA<RequestException>()));
    expect((await fixture.container.read(feedbackUploaderProvider).flush()).sent, 0);
    expect((await fixture.backlog.load()).single.sessionId, 'cached-session');
    fixture.expectLocalOnly();
  });

  testWidgets('edited live delivery replaces the retained card only after departure', (tester) async {
    final fixture = StartupFixture();
    await fixture.mount(tester);
    final active = find.byWidgetPredicate((widget) => widget is LearnCardView && widget.isActive);
    final cached = tester.widget<LearnCardView>(active);
    fixture.currentPolicy.complete(policy.toJson());
    fixture.currentState.complete(eligible());
    fixture.livePage.complete(
      page(
        'live-session',
        ['node', 'pip'],
        overrides: {
          'pip': LearnCard.fromJson({
            ...testCard('pip').toJson(),
            'front': const CardFace(title: 'edited prompt').toJson(),
            'back': const CardFace(title: 'edited answer').toJson(),
          }),
        },
      ),
    );
    await fixture.tick(tester);
    final stillVisible = tester.widget<LearnCardView>(active);
    expect(stillVisible.key, cached.key);
    expect(stillVisible.item.card.front.title, 'front pip');
    expect(stillVisible.item.card.back.title, 'back pip');

    await fixture.step(tester);
    expect(fixture.currentId, 'node');
    final flush = fixture.container.read(feedbackUploaderProvider).flush(force: true);
    await fixture.tick(tester);
    await flush;
    expect(fixture.uploads.single.sessionId, 'cached-session');
    expect(fixture.uploads.single.events.single.deliveryId, 'delivery-pip');
    expect(fixture.uploads.single.events.single.slot, 0);

    await tester.tap(find.byTooltip(en.cardMoreActions));
    await tester.pumpAndSettle();
    await tester.tap(find.text(en.previousCard));
    await tester.pumpAndSettle();
    final revisited = tester.widget<LearnCardView>(active);
    expect(revisited.key, cached.key);
    expect(revisited.item.card.front.title, 'edited prompt');
    expect(revisited.item.card.back.title, 'edited answer');
    expect(revisited.item.slot, 1);
  });

  testWidgets('departing to the end card releases a deferred edit of the last retained card', (tester) async {
    final fixture = StartupFixture();
    await fixture.mount(tester);
    fixture.currentPolicy.complete(policy.toJson());
    fixture.currentState.complete(eligible());
    fixture.livePage.complete(
      page(
        'live-session',
        ['pip'],
        overrides: {
          'pip': LearnCard.fromJson({
            ...testCard('pip').toJson(),
            'front': const CardFace(title: 'edited prompt').toJson(),
          }),
        },
      ),
    );
    await fixture.tick(tester);
    expect(find.text('front pip').hitTestable(), findsOneWidget);
    expect(find.text('edited prompt'), findsNothing);

    await fixture.step(tester);
    expect(fixture.state.lifecycle, isA<FeedEnd>());
    await tester.tap(find.widgetWithText(TextButton, en.previousCard));
    await tester.pumpAndSettle();
    expect(find.text('edited prompt').hitTestable(), findsOneWidget);
  });

  testWidgets('policy confirmation hydrates a previously starred retained card in place', (tester) async {
    final fixture = StartupFixture(libraryEnabled: true, starred: true);
    await fixture.mount(tester);
    final active = find.byWidgetPredicate((widget) => widget is LearnCardView && widget.isActive);
    final cached = tester.widget<LearnCardView>(active);
    expect(cached.isFavorite, isFalse);

    fixture.currentPolicy.complete(policy.toJson());
    fixture.currentState.complete(eligible());
    await fixture.tick(tester);
    final confirmed = tester.widget<LearnCardView>(active);
    expect(confirmed.key, cached.key);
    expect(confirmed.isFavorite, isTrue);

    fixture.livePage.complete(fixture.live);
    await fixture.tick(tester);
    final live = tester.widget<LearnCardView>(active);
    expect(live.key, cached.key);
    expect(live.isFavorite, isTrue);
    live.onDoubleTap();
    await fixture.tick(tester);
    expect(fixture.favorites.single.desiredState, isFalse);
  });

  testWidgets('an identical live delivery hydrates the retained card again in place', (tester) async {
    final fixture = StartupFixture(libraryEnabled: true, starred: true)..libraryHasCard = false;
    await fixture.mount(tester);
    final active = find.byWidgetPredicate((widget) => widget is LearnCardView && widget.isActive);
    final cached = tester.widget<LearnCardView>(active);
    fixture.currentPolicy.complete(policy.toJson());
    fixture.currentState.complete(eligible());
    await fixture.tick(tester);
    expect(fixture.requests.where((request) => request.$1 == '/v1/library'), hasLength(1));
    expect(tester.widget<LearnCardView>(active).isFavorite, isFalse);

    fixture.libraryHasCard = true;
    fixture.livePage.complete(fixture.live);
    await fixture.tick(tester);
    final upgraded = tester.widget<LearnCardView>(active);
    expect(upgraded.key, cached.key);
    expect(upgraded.isFavorite, isTrue);
  });

  testWidgets('an identical live delivery at a different slot preserves the card face scroll offset', (tester) async {
    final card = LearnCard.fromJson({
      ...testCard('pip').toJson(),
      'front': CardFace.simple(title: 'front pip', text: List.filled(200, 'Read this line.').join('\n')).toJson(),
    });
    final fixture = StartupFixture(cardOverrides: {'pip': card});
    await fixture.mount(tester);
    final active = find.byWidgetPredicate((widget) => widget is LearnCardView && widget.isActive);
    final face = find.descendant(of: active, matching: find.byKey(const ValueKey(false)));
    final scrollable = find.descendant(of: face, matching: find.byType(Scrollable));
    await tester.drag(scrollable, const Offset(0, -180));
    await tester.pumpAndSettle();
    final offset = tester.state<ScrollableState>(scrollable).position.pixels;
    expect(offset, greaterThan(0));
    expect(tester.widget<LearnCardView>(active).item.slot, 0);

    fixture.currentPolicy.complete(policy.toJson());
    fixture.currentState.complete(eligible());
    fixture.livePage.complete(fixture.live);
    await fixture.tick(tester);

    expect(tester.widget<LearnCardView>(active).item.slot, 1);
    expect(tester.state<ScrollableState>(scrollable).position.pixels, offset);
  });

  testWidgets('Replay starts audio when startup is confirmed inside the full reader', (tester) async {
    final fixture = StartupFixture(cardOverrides: {'pip': testCard('pip', tts: testAsset('startup-tts'))});
    await fixture.mount(tester);
    await tester.tap(find.byTooltip(en.cardMoreActions));
    await tester.pumpAndSettle();
    await tester.tap(find.text(en.readFullContent));
    await tester.pumpAndSettle();
    expect(find.byType(ReaderScreen), findsOneWidget);
    expect(fixture.state.lifecycle, isA<FeedPaused>());

    fixture.currentPolicy.complete(policy.toJson());
    fixture.currentState.complete(eligible());
    fixture.livePage.complete(fixture.live);
    await fixture.tick(tester);
    expect(fixture.state.provenance, isA<Live<FeedPage>>());
    expect(fixture.state.lifecycle, isA<FeedPaused>());
    expect(fixture.players.expand((player) => player.calls), isNot(contains('play')));

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(ReaderScreen), findsNothing);
    expect(fixture.players.any((player) => player.isPlaying), isFalse);
    await tester.tap(find.byTooltip(en.cardMoreActions));
    await tester.pumpAndSettle();
    await tester.tap(find.text(en.replay));
    await tester.pumpAndSettle();
    expect(fixture.players.any((player) => player.isPlaying), isTrue);
  });

  for (final emptyFirstPage in [false, true]) {
    testWidgets('exhausted retained feed offers the shared end card reshuffle (empty first page: $emptyFirstPage)', (
      tester,
    ) async {
      final fixture = StartupFixture();
      await fixture.mount(tester);
      final reshuffle = find.byKey(const ValueKey('reshuffle-feed-button')).hitTestable();
      fixture.currentPolicy.complete(policy.toJson());
      fixture.currentState.complete(eligible());
      await fixture.tick(tester);
      expect(reshuffle, findsNothing);

      fixture.livePage.complete(page('live-session', emptyFirstPage ? [] : ['pip']));
      await fixture.tick(tester);
      expect(fixture.feedModes, hasLength(emptyFirstPage ? 1 : 2));
      expect(fixture.currentId, 'pip');
      expect(fixture.container.read(feedControllerProvider.notifier).currentSnapshotDate, isNotNull);
      await fixture.step(tester);
      expect(fixture.state.lifecycle, isA<FeedEnd>());
      expect(reshuffle, findsOneWidget);
      expect(tester.widget<FilledButton>(reshuffle).onPressed, isNotNull);
    });
  }

  testWidgets('online with no cache uses the static Study skeleton then the live card', (tester) async {
    final fixture = StartupFixture();
    await fixture.mount(tester, withCache: false);
    expect(find.byType(MainNavigation), findsOneWidget);
    expect(find.byType(StudyLoadingCard), findsOneWidget);
    expect(find.byType(LearnCardView), findsNothing);
    fixture.currentPolicy.complete(policy.toJson());
    await fixture.tick(tester);
    expect(find.byType(PrivacyScreen), findsNothing);
    fixture.currentState.complete(eligible());
    await fixture.tick(tester);
    expect(find.byType(StudyLoadingCard), findsOneWidget);
    fixture.livePage.complete(fixture.live);
    await fixture.tick(tester);
    expect(fixture.currentId, 'node');
    expect(find.byType(StudyLoadingCard), findsNothing);
  });

  testWidgets('offline with no cache retains navigation and shows inline retry', (tester) async {
    final fixture = StartupFixture();
    await fixture.mount(tester, withCache: false);
    fixture.currentPolicy.complete(const NetworkException('Offline'));
    await fixture.tick(tester);
    expect(find.byType(MainNavigation), findsOneWidget);
    expect(find.text(en.localLearningEmpty), findsOneWidget);
    expect(find.widgetWithText(FilledButton, en.retry), findsOneWidget);
    fixture.expectLocalOnly();
  });

  testWidgets('a changed policy blocks only once policy and account state establish the decision', (tester) async {
    final fixture = StartupFixture();
    await fixture.mount(tester);
    fixture.currentPolicy.complete({...policy.toJson(), 'notice_version': 'n2'});
    await fixture.tick(tester);
    expect(fixture.currentId, 'pip');
    expect(find.byType(PrivacyScreen), findsNothing);
    fixture.currentState.complete(eligible());
    await fixture.tick(tester);
    expect(find.byType(PrivacyScreen), findsOneWidget);
    expect(find.byType(LearnCardView), findsNothing);
    expect(find.byKey(const ValueKey('privacy-notice')), findsOneWidget);
    fixture.expectLocalOnly();
  });

  testWidgets('a committed withdrawal with a receive timeout blocks cached Study across offline restart', (
    tester,
  ) async {
    final online = StartupFixture();
    await online.mount(tester);
    online.currentPolicy.complete(policy.toJson());
    await online.tick(tester);
    online.currentState.complete(eligible());
    online.livePage.complete(online.live);
    await online.tick(tester);
    final store = online.container.read(sessionStoreProvider);
    final scope = AccountScope.fromSession(online.container.read(sessionProvider)!);

    expect(online.container.read(studyAccessProvider), StudyAccess.confirmed);
    final response = online.privacyResponse = Completer<DioExceptionType?>();
    final withdrawing = online.container.read(privacyControllerProvider.notifier).submit('notice', 'n1', false);
    await online.tick(tester);
    expect(online.committedPrivacy!.accountRecords.first.decision, isFalse);
    expect(store.cachedStudyDenied(scope), isTrue);
    expect(find.byType(LearnCardView), findsNothing);
    response.complete(DioExceptionType.receiveTimeout);
    await online.tick(tester);
    await withdrawing;
    await online.tick(tester);
    expect(online.privacyUpdates.single.kind, 'notice');
    expect(online.privacyUpdates.single.decision, isFalse);
    expect(store.cachedStudyDenied(scope), isTrue);
    expect(online.container.read(studyAccessProvider), StudyAccess.offline);
    expect(find.byType(LearnCardView), findsNothing);
    expect(store.loadCachedFeedPage(scope: scope), isNotNull);
    await tester.pumpWidget(const SizedBox.shrink());

    final offline = StartupFixture(vault: online.vault);
    await offline.mount(tester, restart: true);
    expect(offline.container.read(sessionProvider), isNotNull);
    expect(find.byType(LearnCardView), findsNothing);
    offline.currentPolicy.complete(const NetworkException('Offline'));
    await offline.tick(tester);
    expect(find.byType(LearnCardView), findsNothing);
    offline.expectLocalOnly();

    offline.currentPolicy = Completer<Object>()..complete(policy.toJson());
    offline.currentState = Completer<PrivacyState>()..complete(eligible());
    offline.livePage.complete(offline.live);
    await tester.tap(find.widgetWithText(FilledButton, en.retry));
    await offline.tick(tester);
    expect(find.byType(LearnCardView), findsOneWidget);
    expect(offline.container.read(sessionStoreProvider).cachedStudyDenied(scope), isFalse);
  });

  testWidgets('withdrawal in workspace A holds cached workspace B until re-acceptance there', (tester) async {
    final fixture = StartupFixture();
    await fixture.mount(tester);
    fixture.currentPolicy.complete(policy.toJson());
    fixture.currentState.complete(eligible());
    fixture.livePage.complete(fixture.live);
    await fixture.tick(tester);
    final store = fixture.container.read(sessionStoreProvider);
    final original = fixture.container.read(sessionProvider)!;
    final scopeA = AccountScope.fromSession(original);
    final scopeB = AccountScope(server: scopeA.server, tenantId: 'two', userId: scopeA.userId);
    await store.saveCachedFeedPage(
      page('cached-b', ['workspace-b']),
      scope: scopeB,
      acquiredAt: fixture.clock.nowUtc(),
    );

    final privacy = fixture.container.read(privacyControllerProvider.notifier);
    final withdrawing = privacy.submit('notice', 'n1', false);
    await fixture.tick(tester);
    await withdrawing;
    expect(find.byType(PrivacyScreen), findsOneWidget);
    expect(store.cachedStudyDenied(scopeA), isTrue);
    await tester.pumpWidget(const SizedBox.shrink());

    final workspaceB = StartupFixture(vault: fixture.vault);
    workspaceB.currentPolicy.complete(policy.toJson());
    workspaceB.livePage.complete(workspaceB.live);
    await workspaceB.mount(
      tester,
      restart: true,
      beforeMount: (container) async {
        final sessions = container.read(sessionProvider.notifier);
        await settleSessionTransition(tester, sessions.logout());
        await settleSessionTransition(tester, sessions.connect(opaque(workspaceB.clock)));
        await settleSessionTransition(tester, sessions.selectWorkspace('two'));
      },
    );
    expect(AccountScope.fromSession(workspaceB.container.read(sessionProvider)!), scopeB);
    expect(workspaceB.container.read(studyAccessProvider), StudyAccess.checking);
    expect(find.byType(LearnCardView), findsNothing);
    expect(store.loadCachedFeedPage(scope: scopeB)!.page.items.single.card.id, 'workspace-b');

    workspaceB.currentState.complete(fixture.committedPrivacy!);
    await workspaceB.tick(tester);
    expect(find.byType(PrivacyScreen), findsOneWidget);
    final accepting = workspaceB.container.read(privacyControllerProvider.notifier).submit('notice', 'n1', true);
    await workspaceB.tick(tester);
    await accepting;
    await workspaceB.tick(tester);
    expect(workspaceB.container.read(studyAccessProvider), StudyAccess.confirmed);
    expect(find.byType(LearnCardView), findsOneWidget);
    expect(store.cachedStudyDenied(scopeA), isFalse);
    expect(store.cachedStudyDenied(scopeB), isFalse);
    await tester.pumpWidget(const SizedBox.shrink());

    final reopened = StartupFixture(vault: fixture.vault);
    reopened.currentPolicy.complete(const NetworkException('Offline'));
    await reopened.mount(
      tester,
      restart: true,
      beforeMount: (container) =>
          settleSessionTransition(tester, container.read(sessionProvider.notifier).selectWorkspace('one')),
    );
    expect(reopened.container.read(studyAccessProvider), StudyAccess.offline);
    expect(find.byType(LearnCardView), findsOneWidget);
    expect(reopened.currentId, 'node');
  });

  testWidgets('study asks only for own cards even when the community is visible', (tester) async {
    final fixture = StartupFixture(onlyOwn: false);
    await fixture.mount(tester);
    fixture.expectLocalOnly();
    fixture.currentPolicy.complete(policy.toJson());
    await fixture.tick(tester);
    fixture.expectLocalOnly();

    fixture.currentState.complete(eligible());
    fixture.livePage.complete(fixture.live);
    await fixture.tick(tester);
    final paths = fixture.requests.map((request) => request.$1).toList();
    expect(paths.where((path) => path == '/v1/me/feed-preferences'), hasLength(1));
    expect(paths.indexOf('/v1/me/feed-preferences'), lessThan(paths.indexOf('/v1/feed')));
    expect(fixture.feedModes, isNotEmpty);
    expect(fixture.feedModes, everyElement(isFalse));
    expect(fixture.feedLanguages, everyElement(isNull));
    expect(fixture.currentId, 'pip');
    expect(fixture.state.provenance?.value, isNot(isA<CommunityFeedPage>()));
  });

  testWidgets('saving a cached card queues an intent before its revision can be read', (tester) async {
    final fixture = StartupFixture(libraryEnabled: true);
    await fixture.mount(tester);
    tester.widget<LearnCardView>(find.byType(LearnCardView)).onDoubleTap();
    await fixture.tick(tester);
    final outbox = fixture.backlog as StartupOutbox;
    final queued = (await outbox.pendingFavorites()).single;
    expect(queued.cardId, 'pip');
    expect(queued.desiredState, isTrue);
    expect(queued.resolvedCommand, isNull);
    fixture.expectLocalOnly();

    fixture.currentPolicy.complete(policy.toJson());
    fixture.currentState.complete(eligible());
    await fixture.tick(tester);
    final sent = fixture.favorites.single;
    expect(sent.operationId, queued.operationId);
    expect(sent.expectedRevision, 7);
    expect(sent.desiredState, isTrue);
    expect(await outbox.pendingFavorites(), isEmpty);
    fixture.livePage.complete(fixture.live);
    await fixture.tick(tester);
  });

  for (final duplicate in [false, true]) {
    testWidgets('retained startup card can be hidden after live confirmation (duplicate: $duplicate)', (tester) async {
      final fixture = StartupFixture();
      await fixture.mount(tester);
      final active = find.byWidgetPredicate((widget) => widget is LearnCardView && widget.isActive);
      final cached = tester.widget<LearnCardView>(active);
      cached.onHide!();
      await tester.pumpAndSettle();
      expect(find.text(en.controlsUnavailable), findsOneWidget);
      expect(fixture.controls, isEmpty);

      fixture.currentPolicy.complete(policy.toJson());
      fixture.currentState.complete(eligible());
      await fixture.tick(tester);
      tester.widget<LearnCardView>(active).onHide!();
      await tester.pumpAndSettle();
      expect(find.text(en.suspendCard), findsOneWidget);
      expect(find.text(en.buryCard), findsOneWidget);
      expect(fixture.controls, isEmpty);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();

      fixture.livePage.complete(duplicate ? fixture.live : page('live-session', ['node', 'git']));
      await fixture.tick(tester);
      final retained = tester.widget<LearnCardView>(active);
      expect(retained.key, cached.key);
      expect(retained.item.card.id, 'pip');
      expect(retained.item.slot, duplicate ? 1 : 0);
      expect(fixture.state.items.where((item) => item.card.id == 'pip'), hasLength(1));
      retained.onHide!();
      await tester.pumpAndSettle();
      expect(find.text(en.suspendCard), findsOneWidget);
      expect(find.text(en.buryCard), findsOneWidget);
      await tester.tap(find.text(duplicate ? en.suspendCard : en.buryCard));
      await tester.pumpAndSettle();
      expect(fixture.controls.single.action, duplicate ? 'suspend' : 'bury');
      expect(fixture.controls.single.expectedRevision, 1);
      expect(fixture.state.items.map((item) => item.card.id), isNot(contains('pip')));
    });
  }

  testWidgets('a malformed policy closes the cache reader and leaves inline retry', (tester) async {
    final fixture = StartupFixture();
    await fixture.mount(tester);
    await tester.tap(find.byTooltip(en.cardMoreActions));
    await tester.pumpAndSettle();
    await tester.tap(find.text(en.readFullContent));
    await tester.pumpAndSettle();
    expect(find.byType(ReaderScreen), findsOneWidget);
    fixture.currentPolicy.complete(['invalid']);
    await tester.pumpAndSettle();
    expect(find.byType(ReaderScreen), findsNothing);
    expect(find.byType(LearnCardView), findsNothing);
    expect(find.byType(PrivacyScreen), findsNothing);
    expect(find.byType(MainNavigation), findsOneWidget);
    fixture.expectLocalOnly();
  });

  for (final credential in ['account', 'workspace']) {
    testWidgets('pending policy cannot keep a cache reader after $credential expiry', (tester) async {
      final fixture = StartupFixture();
      await fixture.mount(tester, shortCredential: credential);
      await tester.tap(find.byTooltip(en.cardMoreActions));
      await tester.pumpAndSettle();
      await tester.tap(find.text(en.readFullContent));
      await tester.pumpAndSettle();
      expect(find.byType(ReaderScreen), findsOneWidget);
      fixture.scheduler.advance(const Duration(minutes: 1));
      await tester.pump();
      expect(find.byKey(const ValueKey('reader-scroll'), skipOffstage: false), findsNothing);
      await tester.pumpAndSettle();
      expect(find.byType(ReaderScreen), findsNothing);
      expect(find.byType(LearnCardView), findsNothing);
      fixture.expectLocalOnly();
    });
  }

  testWidgets('signed-out guest gets the Community shell without private startup work', (tester) async {
    final fixture = StartupFixture();
    await fixture.mount(tester, guest: true);
    expect(fixture.frames, 1);
    expect(find.byType(GuestFeed), findsOneWidget);
    expect(find.byType(MainNavigation), findsOneWidget);
    expect(find.byType(StudyLoadingCard), findsOneWidget);
    expect(fixture.container.read(feedbackUploaderProvider.exists), isFalse);
    expect(fixture.requests, [('/v1/community/feed', null), ('/v1/server-info', null)]);
  });
}
