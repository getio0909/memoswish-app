import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/domain/ports/audio_session.dart';
import 'package:memoswish/engine/lifecycle/feed_lifecycle.dart';
import 'package:memoswish/presentation/ai/ai_providers.dart';
import 'package:memoswish/presentation/feed/feed_controller.dart';
import 'package:memoswish/presentation/feed/feed_screen.dart';
import 'package:memoswish/presentation/privacy/privacy_controller.dart';
import 'package:memoswish/presentation/providers.dart';

import '../support/audio_session.dart';
import '../support/fakes.dart';

/// 每次重新取首页依次返回预设的一轮；续页总是空的。
class _Rounds extends FakeFeedRepository {
  _Rounds(super.pages);
  int rounds = 0;
  bool offline = false;

  /// 断网时仓库返回失败结果，而不是抛出错误。
  bool failsQuietly = false;
  final List<Deck> listed = [];
  Completer<void>? decksHeld;

  @override
  Future<RepositoryResult<List<Deck>>> fetchDecks() async {
    await decksHeld?.future;
    return liveResult([...listed]);
  }

  @override
  Future<RepositoryResult<FeedPage>> fetchPage({
    String? sessionId,
    String? cursor,
    String? requestId,
    int? limit,
    String? deckId,
  }) async {
    if (offline) {
      if (failsQuietly) return const Failed(NetworkException('offline'), StackTrace.empty);
      throw const NetworkException('offline');
    }
    if (cursor == null) return liveResult(pages[rounds++]);
    return liveResult(_page(const [], session: sessionId!));
  }
}

/// 声音被占用、没有声音可放、长时间离开时，学习都应照常记录。
class _Study {
  _Study(List<FeedPage> pages) : repository = _Rounds(pages);

  final clock = FakeClock();
  final audio = TestAudioSession();
  final feedback = FakeFeedbackRepository();
  final _Rounds repository;
  late ProviderContainer container;

  FeedController get controller => container.read(feedControllerProvider.notifier);
  FeedViewState get state => container.read(feedControllerProvider);

  Future<void> open(WidgetTester tester) async {
    addTearDown(audio.close);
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
          serverAiConsentProvider.overrideWith((ref) async => false),
          schedulerProvider.overrideWithValue(ManualScheduler(clock)),
          feedRepositoryProvider.overrideWithValue(repository),
          feedbackRepositoryProvider.overrideWithValue(feedback),
          feedbackQueueStoreProvider.overrideWithValue(MemoryFeedbackQueueStore()),
          assetRepositoryProvider.overrideWithValue(FakeAssetRepository()),
          offlineStudyProvider.overrideWithValue(null),
          audioPlayerFactoryProvider.overrideWithValue(() => FakePlayerFactory().call),
          studyAccessProvider.overrideWithValue(StudyAccess.confirmed),
          audioSessionProvider.overrideWithValue(audio),
        ],
        child: const MaterialApp(home: FeedScreen()),
      ),
    );
    await _settle(tester);
    container = ProviderScope.containerOf(tester.element(find.byType(FeedScreen)));
  }

  Future<void> _settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  Future<void> answer(WidgetTester tester) async {
    clock.advance(const Duration(seconds: 2));
    controller.onFlipped(state.currentIndex, toBack: true);
    clock.advance(const Duration(seconds: 2));
    tester.widget<PageView>(find.byType(PageView)).controller!.jumpToPage(state.currentIndex + 1 - state.baseOffset);
    await _settle(tester);
  }

  List<ImplicitFeedback> get answers => [
    for (final batch in feedback.batches) ...batch.events,
    for (final item in container.read(feedbackUploaderProvider).pending) item.event,
  ];

  Future<void> close(WidgetTester tester) async {
    controller.stop();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  }
}

FeedPage _page(List<LearnCard> cards, {String session = 'sess_test'}) => FeedPage(
  sessionId: session,
  items: [for (final (slot, card) in cards.indexed) FeedItem(slot: slot, reason: FeedReason.new_, card: card)],
  nextCursor: 'end',
  prefetch: PrefetchManifest(
    windowBefore: 3,
    windowAfter: 5,
    entries: [
      for (final (slot, card) in cards.indexed)
        PrefetchEntry(slot: slot, cardId: card.id, priority: slot, assets: card.assets),
    ],
  ),
  generatedAt: DateTime.utc(2026),
);

LearnCard _spoken(String id) => testCard(id, tts: testAsset('sha-$id'));

void main() {
  for (final event in [AudioSessionEvent.noisy, AudioSessionEvent.permanentLoss, AudioSessionEvent.interruptionBegan]) {
    testWidgets('answers are kept while the sound stays interrupted: ${event.name}', (tester) async {
      final study = _Study([
        _page([for (var i = 0; i < 5; i++) _spoken('card$i')]),
      ]);
      await study.open(tester);
      await study.answer(tester);
      study.audio.source.add(event);
      await tester.pump();
      expect(study.state.lifecycle, isA<FeedPaused>());
      await study.answer(tester);
      await study.answer(tester);
      await study.answer(tester);
      expect(study.answers.map((answer) => answer.cardId), ['card0', 'card1', 'card2', 'card3']);
      expect(study.answers.map((answer) => answer.dwellTimeMs), everyElement(4000));
      expect(study.answers.map((answer) => answer.flipped), everyElement(isTrue));
      await study.close(tester);
    });
  }

  testWidgets('answers are kept when the system refuses to give the app any sound', (tester) async {
    final study = _Study([
      _page([for (var i = 0; i < 3; i++) _spoken('card$i')]),
    ]);
    study.audio.granted = false;
    await study.open(tester);
    await study.answer(tester);
    await study.answer(tester);
    expect(study.answers.map((answer) => answer.cardId), ['card0', 'card1']);
    await study.close(tester);
  });

  testWidgets('cards without sound leave other apps playing and take the sound only when it is needed', (tester) async {
    final study = _Study([
      _page([testCard('text0'), testCard('text1'), _spoken('spoken'), testCard('text2'), testCard('text3')]),
    ]);
    await study.open(tester);
    expect(study.state.lifecycle, isA<FeedPlaying>());
    await study.answer(tester);
    expect(study.audio.activations, 0);
    await study.answer(tester);
    expect(study.state.currentIndex, 2);
    expect(study.audio.activations, 1);
    expect(study.state.lifecycle, isA<FeedPlaying>());
    expect(study.state.undo, isNotNull, reason: 'taking the sound must not upload the answer that can still be undone');
    final released = study.audio.deactivations;
    await study.answer(tester);
    expect(study.audio.deactivations, released + 1);
    // 拔下耳机的提示不影响没有声音的卡片。
    expect(study.state.lifecycle, isA<FeedPlaying>());
    expect(study.audio.activations, 1);
    await study.close(tester);
  });

  testWidgets('muting everything never takes the sound from other apps', (tester) async {
    final study = _Study([
      _page([for (var i = 0; i < 4; i++) _spoken('card$i')]),
    ]);
    await study.open(tester);
    expect(study.audio.activations, 1);
    await study.container.read(settingsProvider.notifier).setMuted(true);
    await study._settle(tester);
    await study.answer(tester);
    await study.answer(tester);
    expect(study.audio.activations, 1);
    expect(study.answers, hasLength(2));
    await study.container.read(settingsProvider.notifier).setMuted(false);
    await study._settle(tester);
    expect(study.audio.activations, 2);
    expect(study.state.lifecycle, isA<FeedPlaying>());
    await study.close(tester);
  });

  testWidgets('a deck made after the list was read shows its name and never its id', (tester) async {
    final study = _Study([
      _page([testCard('old')]),
      _page([testCard('new')], session: 'sess_next'),
    ]);
    await study.open(tester);
    study.repository
      ..listed.add(Deck.fromJson({...loadFixture('deck.json'), 'id': 'deck-fresh', 'title': 'Fruit'}))
      ..decksHeld = Completer<void>();
    study.controller.selectDeck('deck-fresh');
    await study._settle(tester);
    expect(find.textContaining('deck-fresh'), findsNothing);
    study.repository.decksHeld!.complete();
    await study._settle(tester);
    expect(find.text('Fruit'), findsOneWidget);
    expect(find.textContaining('deck-fresh'), findsNothing);
    await study.close(tester);
  });

  group('coming back after a long absence', () {
    FeedPage first() => _page([for (var i = 0; i < 4; i++) testCard('old$i')]);
    FeedPage second() => _page([testCard('new0'), testCard('new1')], session: 'sess_next');

    testWidgets('replaces cards that may have been finished on another device', (tester) async {
      final study = _Study([first(), second()]);
      await study.open(tester);
      study.controller.onAppPaused();
      study.clock.advance(const Duration(minutes: 40));
      study.controller.onAppResumed();
      await study._settle(tester);
      expect((study.state.entries.first as MixedLearningItem).learning.card.id, 'new0');
      expect(study.state.lifecycle, isA<FeedPlaying>());
      expect(study.answers, isEmpty);
      await study.answer(tester);
      expect(study.answers.single.cardId, 'new0');
      await study.close(tester);
    });

    for (final quiet in [true, false]) {
      testWidgets('fetches the new round on the next return after no connection, reported quietly: $quiet', (
        tester,
      ) async {
        final study = _Study([first(), second()]);
        await study.open(tester);
        study.repository.failsQuietly = quiet;
        study.repository.offline = true;
        study.controller.onAppPaused();
        study.clock.advance(const Duration(minutes: 40));
        study.controller.onAppResumed();
        await study._settle(tester);
        expect((study.state.entries.first as MixedLearningItem).learning.card.id, 'old0');
        study.repository.offline = false;
        study.controller.onAppPaused();
        study.clock.advance(const Duration(minutes: 1));
        study.controller.onAppResumed();
        await study._settle(tester);
        expect((study.state.entries.first as MixedLearningItem).learning.card.id, 'new0');
        await study.close(tester);
      });
    }

    testWidgets('keeps the current cards after a short break or when the answer is already showing', (tester) async {
      final study = _Study([first(), second()]);
      await study.open(tester);
      study.controller.onAppPaused();
      study.clock.advance(const Duration(minutes: 2));
      study.controller.onAppResumed();
      await study._settle(tester);
      expect(study.repository.rounds, 1);
      study.controller.onFlipped(0, toBack: true);
      study.controller.onAppPaused();
      study.clock.advance(const Duration(minutes: 40));
      study.controller.onAppResumed();
      await study._settle(tester);
      expect((study.state.entries.first as MixedLearningItem).learning.card.id, 'old0');
      await study.close(tester);
    });
  });
}
