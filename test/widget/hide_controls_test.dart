import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/data/storage/prefs_stores.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/domain/ports/audio_session.dart';
import 'package:memoswish/engine/lifecycle/feed_lifecycle.dart';
import 'package:memoswish/presentation/feed/feed_controller.dart';
import 'package:memoswish/presentation/feed/feed_screen.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/privacy/privacy_controller.dart';
import 'package:memoswish/presentation/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fakes.dart';
import '../support/repository_http.dart';

class HideApi extends MemoswishApi {
  HideApi() : super(baseUrl: 'http://127.0.0.1:8787');
  final commands = <CardControlCommand>[];
  @override
  Future<LearnerCardControl> cardControl(String id) async =>
      LearnerCardControl(cardId: id, revision: 0, suspended: false);
  @override
  Future<LearnerCardControl> setCardControl(String id, CardControlCommand command) async {
    commands.add(command);
    return LearnerCardControl(cardId: id, revision: 1, suspended: true);
  }
}

class CachedFeed extends FakeFeedRepository {
  CachedFeed() : super([testPage(10)]);
  @override
  Future<RepositoryResult<FeedPage>> fetchPage({
    String? sessionId,
    String? cursor,
    String? requestId,
    int? limit,
    String? deckId,
  }) async {
    final page = liveResult(testPage(10));
    return Cached(
      page.value,
      scope: page.scope,
      acquiredAt: page.acquiredAt,
      cause: Failed(const NetworkException('Offline'), StackTrace.current),
    );
  }
}

class PendingHideApi extends HideApi {
  final mutation = Completer<LearnerCardControl>();
  Completer<LearnerCardControl>? read;
  LearnerCardControl? confirmed;
  bool failRead = false;

  @override
  Future<LearnerCardControl> cardControl(String id) async {
    if (failRead) throw const NetworkException('Offline');
    if (read != null) return read!.future;
    return confirmed ?? LearnerCardControl(cardId: id, revision: 0, suspended: false);
  }

  @override
  Future<LearnerCardControl> setCardControl(String id, CardControlCommand command) async {
    commands.add(command);
    return confirmed = await mutation.future;
  }
}

class PendingHideFeed extends FakeFeedRepository {
  PendingHideFeed() : super([testPage(10)]);
  final pending = <Completer<RepositoryResult<FeedPage>>>[];

  @override
  Future<RepositoryResult<FeedPage>> fetchPage({
    String? sessionId,
    String? cursor,
    String? requestId,
    int? limit,
    String? deckId,
  }) {
    requests.add((sessionId: sessionId, cursor: cursor, requestId: requestId, deckId: deckId));
    final response = Completer<RepositoryResult<FeedPage>>();
    pending.add(response);
    return response.future;
  }
}

void main() {
  for (final action in ['suspend', 'bury']) {
    testWidgets('late $action confirmation preserves stop until explicit start', (tester) async {
      final clock = FakeClock();
      final api = PendingHideApi();
      addTearDown(api.close);
      final feed = PendingHideFeed();
      final players = FakePlayerFactory();
      final session = Session(
        mode: ConnectionMode.selfHosted,
        baseUrl: 'http://127.0.0.1:8787',
        serverInfo: ServerInfo.fromJson(loadFixture('server-info.json')),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionStoreProvider.overrideWithValue(MemorySessionStore(session: session)),
            clockProvider.overrideWithValue(clock),
            schedulerProvider.overrideWithValue(ManualScheduler(clock)),
            apiProvider.overrideWithValue(api),
            feedRepositoryProvider.overrideWithValue(feed),
            feedbackRepositoryProvider.overrideWithValue(FakeFeedbackRepository()),
            feedbackQueueStoreProvider.overrideWithValue(MemoryFeedbackQueueStore()),
            assetRepositoryProvider.overrideWithValue(FakeAssetRepository()),
            audioPlayerFactoryProvider.overrideWithValue(() => players.call),
            studyAccessProvider.overrideWithValue(StudyAccess.confirmed),
            audioSessionProvider.overrideWithValue(SilentAudioSession()),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: FeedScreen(),
          ),
        ),
      );
      await tester.pump();
      feed.pending.single.complete(liveResult(testPage(10)));
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(tester.element(find.byType(FeedScreen)));
      final controller = container.read(feedControllerProvider.notifier);
      final cardId = controller.tracker.currentCardId!;
      expect(players.players['tts']!.isPlaying, isTrue);
      final hiding = controller.hideCard(cardId, action, generation: controller.viewportGeneration);
      await tester.pump();
      expect(api.commands.single.action, action);

      // POST 在途时离开信息流，停止边界已经结束曝光并退役播放与预取。
      controller.stop();
      await tester.pump();
      expect(container.read(feedControllerProvider).lifecycle, isA<FeedIdle>());
      expect(controller.tracker.isActive, isFalse);
      expect(players.players.values.every((player) => !player.isPlaying), isTrue);
      final stoppedGeneration = controller.viewportGeneration;
      final emittedAtStop = container.read(feedControllerProvider).emittedFeedback;
      final callsAtStop = {for (final entry in players.players.entries) entry.key: List.of(entry.value.calls)};
      api.mutation.complete(
        LearnerCardControl(
          cardId: cardId,
          revision: 1,
          suspended: action == 'suspend',
          buriedUntil: action == 'bury' ? DateTime.utc(2026, 11, 12) : null,
        ),
      );
      await tester.pump();
      await hiding;
      expect(feed.requests, hasLength(1));
      expect(controller.viewportGeneration, stoppedGeneration);
      expect(container.read(feedControllerProvider).lifecycle, isA<FeedIdle>());
      expect(container.read(feedControllerProvider).items, isEmpty);
      expect(controller.prefetch.items, isEmpty);
      expect(controller.tracker.isActive, isFalse);
      expect(container.read(feedControllerProvider).emittedFeedback, emittedAtStop);
      expect({for (final entry in players.players.entries) entry.key: entry.value.calls}, callsAtStop);
      expect(players.players.values.every((player) => !player.isPlaying), isTrue);

      // 用户显式返回后才允许拉取与播放，旧页面中的隐藏卡仍须排除。
      controller.start();
      await tester.pump();
      expect(feed.requests, hasLength(2));
      feed.pending[1].complete(liveResult(testPage(10)));
      await tester.pumpAndSettle();
      expect(container.read(feedControllerProvider).items.any((item) => item.card.id == cardId), isFalse);
      expect(controller.prefetch.items.any((item) => item.card.id == cardId), isFalse);
      expect(controller.tracker.currentCardId, 'card1');
      expect(players.players['tts']!.isPlaying, isTrue);
      controller.tracker.discard();
      controller.stop();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  }

  for (final action in ['suspend', 'bury']) {
    for (final installBeforeSuccess in [true, false]) {
      testWidgets('$action excludes deck-switch page installed before success=$installBeforeSuccess', (tester) async {
        final clock = FakeClock();
        final api = PendingHideApi();
        addTearDown(api.close);
        final feed = PendingHideFeed();
        final players = FakePlayerFactory();
        final session = Session(
          mode: ConnectionMode.selfHosted,
          baseUrl: 'http://127.0.0.1:8787',
          serverInfo: ServerInfo.fromJson(loadFixture('server-info.json')),
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sessionStoreProvider.overrideWithValue(MemorySessionStore(session: session)),
              clockProvider.overrideWithValue(clock),
              schedulerProvider.overrideWithValue(ManualScheduler(clock)),
              apiProvider.overrideWithValue(api),
              feedRepositoryProvider.overrideWithValue(feed),
              feedbackRepositoryProvider.overrideWithValue(FakeFeedbackRepository()),
              feedbackQueueStoreProvider.overrideWithValue(MemoryFeedbackQueueStore()),
              assetRepositoryProvider.overrideWithValue(FakeAssetRepository()),
              audioPlayerFactoryProvider.overrideWithValue(() => players.call),
              studyAccessProvider.overrideWithValue(StudyAccess.confirmed),
              audioSessionProvider.overrideWithValue(SilentAudioSession()),
            ],
            child: const MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: FeedScreen(),
            ),
          ),
        );
        await tester.pump();
        feed.pending[0].complete(liveResult(testPage(10)));
        await tester.pumpAndSettle();
        final container = ProviderScope.containerOf(tester.element(find.byType(FeedScreen)));
        final controller = container.read(feedControllerProvider.notifier);
        final cardId = controller.tracker.currentCardId!;
        final hiding = controller.hideCard(cardId, action, generation: controller.viewportGeneration);
        await tester.pump();
        expect(api.commands.single.action, action);
        controller.selectDeck('deck');
        await tester.pump();
        if (installBeforeSuccess) {
          feed.pending[1].complete(liveResult(testPage(10)));
          await tester.pumpAndSettle();
          expect(controller.tracker.currentCardId, cardId);
          expect(players.players['tts']!.isPlaying, isTrue);
        }
        final emittedBeforeSuccess = container.read(feedControllerProvider).emittedFeedback;
        final stopsBeforeSuccess = players.players['tts']!.calls.where((call) => call == 'stop').length;
        api.mutation.complete(
          LearnerCardControl(
            cardId: cardId,
            revision: 1,
            suspended: action == 'suspend',
            buriedUntil: action == 'bury' ? DateTime.utc(2026, 11, 12) : null,
          ),
        );
        await tester.pump();
        await hiding;
        expect(container.read(feedControllerProvider).items.any((item) => item.card.id == cardId), isFalse);
        expect(controller.tracker.isActive, isFalse);
        expect(players.players.values.every((player) => !player.isPlaying), isTrue);
        if (installBeforeSuccess) {
          expect(players.players['tts']!.calls.where((call) => call == 'stop').length, greaterThan(stopsBeforeSuccess));
        }
        expect(container.read(feedControllerProvider).emittedFeedback, emittedBeforeSuccess);
        if (!installBeforeSuccess) {
          feed.pending[1].complete(liveResult(testPage(10)));
          await tester.pump();
          expect(controller.tracker.isActive, isFalse);
          expect(container.read(feedControllerProvider).items, isEmpty);
        }
        // 新世代首屏即使携带旧卡，也必须在入池和曝光前应用排除。
        expect(feed.pending.length, 3);
        feed.pending[2].complete(liveResult(testPage(10)));
        await tester.pumpAndSettle();
        expect(container.read(feedControllerProvider).selectedDeckId, 'deck');
        expect(container.read(feedControllerProvider).items.any((item) => item.card.id == cardId), isFalse);
        expect(controller.tracker.currentCardId, 'card1');
        expect(controller.prefetch.items.any((item) => item.card.id == cardId), isFalse);
        // 续页的控制读取失败时保留排除，旧投递也不能绕过入池过滤。
        controller.onSwipeStarted();
        controller.onSwipeSettled(6, 1);
        await tester.pump();
        expect(feed.pending.length, 4);
        api.failRead = true;
        final continuation = testPage(10, firstSlot: 10).toJson();
        (continuation['items'] as List<Map<String, dynamic>>).first['card'] = testPage(1).items.single.card.toJson();
        final manifest = continuation['prefetch'] as Map<String, dynamic>;
        (manifest['entries'] as List<Map<String, dynamic>>).first['card_id'] = cardId;
        feed.pending[3].complete(liveResult(FeedPage.fromJson(continuation)));
        await tester.pump();
        expect(container.read(feedControllerProvider).items.any((item) => item.card.id == cardId), isFalse);
        expect(controller.prefetch.items.any((item) => item.card.id == cardId), isFalse);
        // 恢复由更新的服务端控制状态确认；埋藏到期使用服务端页面时间。
        api.failRead = false;
        if (action == 'suspend') {
          api.confirmed = LearnerCardControl(cardId: cardId, revision: 2, suspended: false);
        }
        controller.retry();
        await tester.pump();
        final eligiblePage = testPage(10).toJson();
        eligiblePage['generated_at'] = '2026-11-12T00:00:00Z';
        // 控制读在途时再次切卡组，旧世代也不能安装页面或恢复播放。
        final confirming = api.read = Completer<LearnerCardControl>();
        feed.pending[4].complete(liveResult(FeedPage.fromJson(eligiblePage)));
        await tester.pump();
        controller.selectDeck(null);
        confirming.complete(api.confirmed!);
        api.read = null;
        await tester.pump();
        expect(container.read(feedControllerProvider).selectedDeckId, isNull);
        expect(container.read(feedControllerProvider).items, isEmpty);
        expect(controller.tracker.isActive, isFalse);
        feed.pending[5].complete(liveResult(FeedPage.fromJson(eligiblePage)));
        await tester.pumpAndSettle();
        expect(controller.tracker.currentCardId, cardId);
        expect(container.read(feedControllerProvider).items.first.card.id, cardId);
        controller.tracker.discard();
        controller.stop();
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      });
    }
  }

  for (final action in ['suspend', 'bury']) {
    testWidgets('confirmed $action cannot redisplay cached card after failed production reload', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await tester.runAsync(SharedPreferences.getInstance);
      final store = PrefsSessionStore(prefs!);
      final clock = FakeClock();
      final session = Session(
        mode: ConnectionMode.selfHosted,
        baseUrl: 'http://127.0.0.1:8787',
        serverInfo: ServerInfo.fromJson(loadFixture('server-info.json')),
      );
      await tester.runAsync(() => store.saveSession(session));
      final page = testPage(10);
      final http = RepositoryHttp();
      var feedRequests = 0;
      var mutations = 0;
      http.onRequest = (request) {
        http.failure = null;
        if (request.uri.path == '/v1/feed') {
          http.body = page.toJson();
          if (++feedRequests > 1) http.failure = DioExceptionType.connectionError;
        } else if (request.uri.path.endsWith('/control')) {
          if (request.method == 'POST') mutations++;
          http.body = {
            'card_id': page.items.first.card.id,
            'revision': mutations,
            'suspended': mutations > 0 && action == 'suspend',
            if (mutations > 0 && action == 'bury') 'buried_until': '2026-11-12T00:00:00Z',
          };
        }
      };
      final api = MemoswishApi(baseUrl: session.baseUrl, dio: Dio()..httpClientAdapter = http);
      addTearDown(api.close);
      final players = FakePlayerFactory();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionStoreProvider.overrideWithValue(store),
            clockProvider.overrideWithValue(clock),
            schedulerProvider.overrideWithValue(ManualScheduler(clock)),
            apiProvider.overrideWithValue(api),
            feedbackRepositoryProvider.overrideWithValue(FakeFeedbackRepository()),
            feedbackQueueStoreProvider.overrideWithValue(MemoryFeedbackQueueStore()),
            assetRepositoryProvider.overrideWithValue(FakeAssetRepository()),
            audioPlayerFactoryProvider.overrideWithValue(() => players.call),
            studyAccessProvider.overrideWithValue(StudyAccess.confirmed),
            audioSessionProvider.overrideWithValue(SilentAudioSession()),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: FeedScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(tester.element(find.byType(FeedScreen)));
      final controller = container.read(feedControllerProvider.notifier);
      final cardId = controller.tracker.currentCardId!;
      final snapshots = container.read(feedSnapshotStoreProvider);
      expect(snapshots.loadCachedFeedPage()!.page.items.any((item) => item.card.id == cardId), isTrue);
      final hiding = controller.hideCard(cardId, action, generation: controller.viewportGeneration);
      await tester.pumpAndSettle();
      await hiding;
      await tester.pumpAndSettle();
      expect(mutations, 1);
      expect(feedRequests, greaterThan(1));
      expect(container.read(feedControllerProvider).items, isEmpty);
      expect(controller.tracker.isActive, isFalse);
      expect(snapshots.loadCachedFeedPage(), isNull);
      expect(container.read(feedControllerProvider).emittedFeedback, 0);
      controller.stop();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  }

  for (final offline in [false, true]) {
    testWidgets('Hide retires unsubmitted exposure and preserves prior feedback offline=$offline', (tester) async {
      final clock = FakeClock();
      final api = HideApi();
      addTearDown(api.close);
      final feedback = FakeFeedbackRepository()..failuresRemaining = 10;
      final session = Session(
        mode: ConnectionMode.selfHosted,
        baseUrl: 'http://127.0.0.1:8787',
        serverInfo: ServerInfo.fromJson(loadFixture('server-info.json')),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionStoreProvider.overrideWithValue(MemorySessionStore(session: session)),
            clockProvider.overrideWithValue(clock),
            schedulerProvider.overrideWithValue(ManualScheduler(clock)),
            apiProvider.overrideWithValue(api),
            feedRepositoryProvider.overrideWithValue(offline ? CachedFeed() : FakeFeedRepository([testPage(10)])),
            feedbackRepositoryProvider.overrideWithValue(feedback),
            feedbackQueueStoreProvider.overrideWithValue(MemoryFeedbackQueueStore()),
            assetRepositoryProvider.overrideWithValue(FakeAssetRepository()),
            audioPlayerFactoryProvider.overrideWithValue(() => FakePlayerFactory().call),
            studyAccessProvider.overrideWithValue(StudyAccess.confirmed),
            audioSessionProvider.overrideWithValue(SilentAudioSession()),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: FeedScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(tester.element(find.byType(FeedScreen)));
      final controller = container.read(feedControllerProvider.notifier);
      clock.advance(const Duration(seconds: 1));
      tester.widget<PageView>(find.byType(PageView)).controller!.jumpToPage(1);
      await tester.pumpAndSettle();
      expect(container.read(feedControllerProvider).emittedFeedback, 1);
      final pending = container.read(feedbackUploaderProvider).pendingCount;
      final card = controller.tracker.currentCardId!;
      if (offline) {
        await expectLater(
          controller.hideCard(card, 'suspend', generation: controller.viewportGeneration),
          throwsA(isA<NetworkException>()),
        );
        expect(api.commands, isEmpty);
        expect(controller.tracker.currentCardId, card);
      } else {
        await controller.hideCard(card, 'suspend', generation: controller.viewportGeneration);
        await tester.pumpAndSettle();
        expect(api.commands.single.action, 'suspend');
        expect(api.commands.single.expectedRevision, 0);
        expect(controller.tracker.isActive, false);
      }
      expect(container.read(feedControllerProvider).emittedFeedback, 1);
      expect(container.read(feedbackUploaderProvider).pendingCount, pending);
      controller.tracker.discard();
      controller.stop();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  }
}
