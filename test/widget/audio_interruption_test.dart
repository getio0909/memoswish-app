import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/domain/ports/audio_session.dart';
import 'package:memoswish/engine/lifecycle/feed_lifecycle.dart';
import 'package:memoswish/presentation/ai/ai_providers.dart';
import 'package:memoswish/presentation/feed/feed_controller.dart';
import 'package:memoswish/presentation/feed/feed_screen.dart';
import 'package:memoswish/presentation/feed/reader_screen.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/l10n/localization.dart';
import 'package:memoswish/presentation/privacy/privacy_controller.dart';
import 'package:memoswish/presentation/providers.dart';

import '../support/audio_session.dart';
import '../support/fakes.dart';

class _Session extends TestAudioSession {}

class _FailingAssets extends FakeAssetRepository {
  bool fail = true;
  @override
  Future<String> fetch(AssetRef asset) => fail ? Future.error(StateError('Asset unavailable')) : super.fetch(asset);
}

void main() {
  testWidgets('explicit retry after playback failure reloads the current card without another exposure', (
    tester,
  ) async {
    final clock = FakeClock();
    final players = FakePlayerFactory();
    final assets = _FailingAssets();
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
          feedRepositoryProvider.overrideWithValue(FakeFeedRepository([testPage(10)])),
          feedbackRepositoryProvider.overrideWithValue(FakeFeedbackRepository()),
          feedbackQueueStoreProvider.overrideWithValue(MemoryFeedbackQueueStore()),
          assetRepositoryProvider.overrideWithValue(assets),
          offlineStudyProvider.overrideWithValue(null),
          audioPlayerFactoryProvider.overrideWithValue(() => players.call),
          studyAccessProvider.overrideWithValue(StudyAccess.confirmed),
          audioSessionProvider.overrideWithValue(SilentAudioSession()),
        ],
        child: Consumer(
          builder: (context, ref, _) => MaterialApp(
            locale: resolveAppLocale(ref.watch(settingsProvider).locale),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: const FeedScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(tester.element(find.byType(FeedScreen)));
    final controller = container.read(feedControllerProvider.notifier);
    expect(container.read(feedControllerProvider).audioInterrupted, true);
    expect(container.read(feedControllerProvider).error, isNull);
    await container.read(settingsProvider.notifier).setLocale('en');
    await tester.pumpAndSettle();
    expect(find.text('Sound is paused.'), findsOneWidget);
    expect(find.text('Resume sound'), findsOneWidget);
    await tester.tap(find.byTooltip('More actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'Read full content'));
    await tester.pumpAndSettle();
    expect(find.byType(ReaderScreen), findsOneWidget);
    expect(container.read(feedControllerProvider).audioInterrupted, true);
    expect(container.read(feedControllerProvider).emittedFeedback, 0);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(container.read(feedControllerProvider).lifecycle, isA<FeedPaused>());
    assets.fail = false;
    controller.resumeAudio();
    await tester.pumpAndSettle();
    expect(container.read(feedControllerProvider).error, isNull);
    expect(container.read(feedControllerProvider).audioInterrupted, false);
    expect(container.read(feedControllerProvider).lifecycle, isA<FeedPlaying>());
    expect(players.players['tts']!.isPlaying, isTrue);
    expect(container.read(feedControllerProvider).emittedFeedback, 0);
    expect(controller.tracker.currentCardId, 'card0');
    controller.stop();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
  testWidgets('loading interruption composes with background and excludes hidden dwell and loop completion', (
    tester,
  ) async {
    final clock = FakeClock();
    final players = FakePlayerFactory();
    final assets = FakeAssetRepository(autoComplete: false);
    final audio = _Session();
    final feedback = FakeFeedbackRepository();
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
          feedRepositoryProvider.overrideWithValue(FakeFeedRepository([testPage(10)])),
          feedbackRepositoryProvider.overrideWithValue(feedback),
          feedbackQueueStoreProvider.overrideWithValue(MemoryFeedbackQueueStore()),
          assetRepositoryProvider.overrideWithValue(assets),
          offlineStudyProvider.overrideWithValue(null),
          audioPlayerFactoryProvider.overrideWithValue(() => players.call),
          studyAccessProvider.overrideWithValue(StudyAccess.confirmed),
          audioSessionProvider.overrideWithValue(audio),
        ],
        child: const MaterialApp(home: FeedScreen()),
      ),
    );
    await tester.pump();
    await tester.pump();
    final container = ProviderScope.containerOf(tester.element(find.byType(FeedScreen)));
    final controller = container.read(feedControllerProvider.notifier);
    expect(container.read(feedControllerProvider).lifecycle, isA<FeedBuffering>());
    audio.source.add(AudioSessionEvent.interruptionBegan);
    assets.autoComplete = true;
    assets.completeFetch('sha0');
    assets.completeFetch('sha1');
    assets.completeFetch('sha2');
    await tester.pump();
    await tester.pump();
    expect(container.read(feedControllerProvider).lifecycle, isA<FeedPaused>());
    expect(players.players['tts']!.isPlaying, isFalse);
    controller.onAppPaused();
    audio.source.add(AudioSessionEvent.interruptionEnded);
    clock.advance(const Duration(seconds: 20));
    await tester.pump();
    expect(players.players['tts']!.isPlaying, isFalse);
    controller.onAppResumed();
    await tester.pump();
    expect(container.read(feedControllerProvider).lifecycle, isA<FeedPlaying>());
    clock.advance(const Duration(seconds: 1));
    audio.source.add(AudioSessionEvent.interruptionBegan);
    clock.advance(const Duration(seconds: 30));
    players.players['tts']!.complete();
    final pages = tester.widget<PageView>(find.byType(PageView)).controller!;
    pages.jumpToPage(1);
    await tester.pump();
    expect(container.read(feedControllerProvider).currentIndex, 1);
    expect(container.read(feedControllerProvider).lifecycle, isA<FeedPaused>());
    expect(players.players['tts']!.isPlaying, isFalse);
    clock.advance(const Duration(seconds: 5));
    // 声音被打断时卡片仍在眼前，停留照常计时。
    expect(controller.tracker.currentDwellMs(), 5000);
    audio.source.add(AudioSessionEvent.interruptionEnded);
    await tester.pump();
    clock.advance(const Duration(seconds: 2));
    players.players['tts']!.complete();
    await tester.pump();
    expect(controller.tracker.currentDwellMs(), 7000);
    expect(controller.mixer.loopCount, 0);
    pages.jumpToPage(2);
    await tester.pump();
    final events = [
      for (final batch in feedback.batches) ...batch.events,
      for (final item in container.read(feedbackUploaderProvider).pending) item.event,
    ];
    expect(events.map((event) => event.dwellTimeMs), [31000, 7000]);
    expect(events.map((event) => event.loopCount), [0, 0]);
    controller.stop();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
