import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/domain/ports/audio_session.dart';
import 'package:memoswish/engine/feedback/feedback_uploader.dart';
import 'package:memoswish/presentation/feed/feed_controller.dart';
import 'package:memoswish/presentation/feed/feed_screen.dart';
import 'package:memoswish/presentation/feed/widgets/stats_starred_sheet.dart';
import 'package:memoswish/presentation/feed/widgets/tiktok_viewport.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/privacy/privacy_controller.dart';
import 'package:memoswish/presentation/providers.dart';

import '../support/fakes.dart';

final testZh = lookupAppLocalizations(const Locale('zh'));

void main() {
  testWidgets('viewport rebase preserves keyed page state without synthetic settlement', (tester) async {
    final page = PageController(initialPage: 50);
    addTearDown(page.dispose);
    var base = 0;
    late StateSetter update;
    final settled = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) {
            update = setState;
            return TikTokViewport(
              controller: page,
              baseOffset: base,
              currentIndex: 50,
              itemCount: 64 - base,
              onSwipeStarted: () {},
              onSettled: (index, _) => settled.add(index),
              findChildIndexCallback: (key) {
                final index = (key as ValueKey<int>).value - base;
                return index >= 0 && index < 64 - base ? index : null;
              },
              itemBuilder: (_, index) => _StatefulPage(index + base, key: ValueKey(index + base)),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('counter-50')));
    await tester.pumpAndSettle();
    expect(find.text('50/1'), findsOneWidget);
    settled.clear();
    update(() => base = 47);
    await tester.pumpAndSettle();
    expect(page.page, 3);
    expect(find.text('50/1'), findsOneWidget);
    expect(settled, isEmpty);
    await tester.fling(find.byType(PageView), const Offset(0, 600), 2000);
    await tester.pumpAndSettle();
    expect(settled, [49]);
  });
  test('10000 controller swipes bound playback identities and pending favorites', () async {
    final clock = FakeClock();
    final uploader = FeedbackUploader(
      repository: FakeFeedbackRepository(),
      store: MemoryFeedbackQueueStore(),
      clock: clock,
      scheduler: ManualScheduler(clock),
      clientId: 'long-session',
      batchSize: 3,
      maxQueueLength: 3,
    );
    final container = ProviderContainer(
      overrides: [
        sessionStoreProvider.overrideWithValue(MemorySessionStore()),
        clockProvider.overrideWithValue(clock),
        schedulerProvider.overrideWithValue(ManualScheduler(clock)),
        feedRepositoryProvider.overrideWithValue(
          FakeFeedRepository([for (var slot = 0; slot < 10030; slot += 10) testPage(10, firstSlot: slot)]),
        ),
        feedbackUploaderProvider.overrideWithValue(uploader),
        assetRepositoryProvider.overrideWithValue(FakeAssetRepository()),
        audioPlayerFactoryProvider.overrideWithValue(() => FakePlayerFactory().call),
        studyAccessProvider.overrideWithValue(StudyAccess.confirmed),
        audioSessionProvider.overrideWithValue(SilentAudioSession()),
      ],
    );
    final subscription = container.listen(feedControllerProvider, (_, _) {});
    final controller = container.read(feedControllerProvider.notifier);
    controller.start();
    await Future<void>.delayed(Duration.zero);
    for (var index = 1; index <= 10000; index++) {
      controller.onDoubleTap(index - 1);
      controller.onSwipeSettled(index, 1);
      await Future<void>.delayed(Duration.zero);
      final state = container.read(feedControllerProvider);
      expect(state.currentIndex, index);
      expect(state.items.length, lessThanOrEqualTo(64));
      expect(controller.playbackIdentityCount, 1);
      expect(controller.pendingFavorites.length, lessThanOrEqualTo(4));
      expect(uploader.pendingCount, lessThanOrEqualTo(3));
      expect(state.favorites.length, lessThanOrEqualTo(64));
    }
    await container.read(sessionResourcesProvider).retire();
    await uploader.dispose();
    subscription.close();
    container.dispose();
  });

  testWidgets('compaction preserves playback identity and feedback, stale and reverse swipes stay bounded', (
    tester,
  ) async {
    final clock = FakeClock();
    final players = FakePlayerFactory();
    final feedback = FakeFeedbackRepository()..failuresRemaining = 1000;
    final store = MemoryFeedbackQueueStore();
    final session = Session(
      mode: ConnectionMode.selfHosted,
      baseUrl: 'http://127.0.0.1:8787',
      serverInfo: ServerInfo.fromJson(loadFixture('server-info.json')),
    );
    final pages = [for (var slot = 0; slot < 140; slot += 10) testPage(10, firstSlot: slot)];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(MemorySessionStore(session: session)),
          clockProvider.overrideWithValue(clock),
          schedulerProvider.overrideWithValue(ManualScheduler(clock)),
          feedRepositoryProvider.overrideWithValue(FakeFeedRepository(pages)),
          feedbackRepositoryProvider.overrideWithValue(feedback),
          feedbackQueueStoreProvider.overrideWithValue(store),
          assetRepositoryProvider.overrideWithValue(FakeAssetRepository()),
          audioPlayerFactoryProvider.overrideWithValue(() => players.call),
          studyAccessProvider.overrideWithValue(StudyAccess.confirmed),
          audioSessionProvider.overrideWithValue(SilentAudioSession()),
        ],
        child: const MaterialApp(home: FeedScreen()),
      ),
    );
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(tester.element(find.byType(FeedScreen)));
    final controller = container.read(feedControllerProvider.notifier);
    controller.onDoubleTap(0);
    var compactions = 0;
    var previousBase = 0;
    for (var position = 1; position <= 100; position++) {
      clock.advance(const Duration(milliseconds: 100));
      await tester.fling(find.byType(PageView), Offset(0, -tester.getSize(find.byType(PageView)).height * 0.75), 2000);
      await tester.pumpAndSettle();
      final state = container.read(feedControllerProvider);
      expect(state.currentIndex, position);
      expect(state.items.length, lessThanOrEqualTo(64));
      expect(state.emittedFeedback, position);
      expect(players.players['tts']!.calls.where((call) => call == 'play').length, position + 1);
      if (state.baseOffset != previousBase) {
        compactions++;
        previousBase = state.baseOffset;
        final token = controller.mixer.cardToken;
        final dwell = controller.tracker.currentDwellMs();
        controller.onSwipeSettled(state.baseOffset - 1, 1);
        controller.onSwipeSettled(100000, 1);
        controller.onSwipeStarted();
        controller.onSwipeSettled(position, 0);
        await tester.pumpAndSettle();
        expect(controller.mixer.cardToken, token);
        expect(controller.tracker.currentDwellMs(), dwell);
        expect(container.read(feedControllerProvider).emittedFeedback, position);
      }
    }
    expect(compactions, greaterThanOrEqualTo(2));
    expect(controller.pendingFavorites.keys, contains('card0'));
    expect(store.saved.where((queued) => queued.event.doubleTapped).single.event.cardId, 'card0');
    unawaited(showStatsAndStarredSheet(tester.element(find.byType(FeedScreen))));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('starred-card-card0')), findsOneWidget);
    Navigator.of(tester.element(find.byType(StatsAndStarredSheet))).pop();
    await tester.pumpAndSettle();
    final before = container.read(feedControllerProvider);
    tester.widget<PageView>(find.byType(PageView)).controller!.jumpToPage(before.currentIndex - before.baseOffset - 1);
    await tester.pumpAndSettle();
    expect(container.read(feedControllerProvider).currentIndex, before.currentIndex - 1);
    final staleGeneration = controller.viewportGeneration;
    controller.selectDeck('deck');
    await tester.pumpAndSettle();
    controller.onSwipeSettled(1, 1, generation: staleGeneration);
    expect(container.read(feedControllerProvider).currentIndex, 0);
    expect(controller.pendingFavorites.keys, contains('card0'));
    feedback.failuresRemaining = 0;
    await container.read(feedbackUploaderProvider).flush(force: true);
    expect(controller.pendingFavorites, isEmpty);
    expect(find.text(testZh.oldestHistory), findsNothing);
  });
}

class _StatefulPage extends StatefulWidget {
  const _StatefulPage(this.position, {super.key});
  final int position;
  @override
  State<_StatefulPage> createState() => _StatefulPageState();
}

class _StatefulPageState extends State<_StatefulPage> {
  int taps = 0;
  @override
  Widget build(BuildContext context) => Center(
    child: TextButton(
      key: ValueKey('counter-${widget.position}'),
      onPressed: () => setState(() => taps++),
      child: Text('${widget.position}/$taps'),
    ),
  );
}
