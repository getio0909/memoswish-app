import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/domain/ports/audio_session.dart';
import 'package:memoswish/presentation/audio/server_pronunciation.dart';
import 'package:memoswish/presentation/community/community_providers.dart';
import 'package:memoswish/presentation/community/preview_card.dart';
import 'package:memoswish/presentation/feed/widgets/card_action_bar.dart';
import 'package:memoswish/presentation/feed/widgets/card_view.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/providers.dart';

import '../support/fakes.dart';

const _channel = MethodChannel('com.memoswish.app/community-speech');
const _accessibility = MethodChannel('com.memoswish.app/pronunciation-accessibility');
const _android = TargetPlatformVariant({TargetPlatform.android});
const _ios = TargetPlatformVariant({TargetPlatform.iOS});

CommunityPreview taggedPreview() {
  return AnonymousCommunityFeed.fromJson(loadFixture('anonymous-community-feed.json')).items.first;
}

extension on MethodCall {
  Map<Object?, Object?> get argumentsAsMap => arguments as Map<Object?, Object?>;
}

const _recording = AssetRef(
  key: 'recording.mp3',
  url: '/v1/community/decks/deck/versions/1/pronunciation/recording.mp3',
  mime: 'audio/mpeg',
  bytes: 104,
  sha256: 'recording-digest',
);

class _OfflineAssets extends FakeAssetRepository {
  _OfflineAssets({super.cached});

  @override
  Future<String> fetch(AssetRef asset) => Future.error(StateError('No network'));
}

final _item = FeedItem(
  slot: 1,
  reason: FeedReason.new_,
  card: LearnCard(
    id: 'test-card',
    deckId: 'test-deck',
    language: 'en',
    front: const CardFace(
      title: 'represent',
      titleLang: 'en-US',
      subtitle: '/ˌreprɪˈzent/',
      blocks: [
        TextBlock(text: 'to act for'),
        TextBlock(text: 'unknown language', lang: 'und'),
      ],
    ),
    back: const CardFace(
      title: '代表',
      blocks: [
        TextBlock(text: '代表我的团队。'),
        QuoteBlock(text: 'I **represent** my team.', source: 'Class notes', lang: 'en-GB'),
        TextBlock(text: 'She represents the class.', lang: 'en-US'),
      ],
    ),
    createdAt: DateTime.utc(2026),
    updatedAt: DateTime.utc(2026),
  ),
);

void main() {
  late MemorySessionStore store;
  late List<MethodCall> calls;
  late List<Completer<void>> pending;
  List<Object?> spoken() =>
      calls.where((call) => call.method == 'speak').map((call) => call.argumentsAsMap['text']).toList();

  setUp(() {
    store = MemorySessionStore();
    calls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      _accessibility,
      (_) async => null,
    );
    pending = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(_channel, (call) async {
      calls.add(call);
      if (call.method == 'speak') {
        final playback = Completer<void>();
        pending.add(playback);
        await playback.future;
      } else if (call.method == 'stop') {
        for (final playback in pending.where((playback) => !playback.isCompleted)) {
          playback.complete();
        }
      }
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(_channel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(_accessibility, null);
  });

  Widget host(
    Widget child, {
    Locale locale = const Locale('en'),
    bool talkBack = false,
    FakeAssetRepository? assets,
    List<FakeAudioTrackPlayer>? players,
    ServerPronunciationLookup? serverSpeech,
  }) => ProviderScope(
    overrides: [
      sessionStoreProvider.overrideWithValue(store),
      if (serverSpeech != null) serverPronunciationProvider.overrideWithValue(serverSpeech),
      if (assets != null) guestAssetRepositoryProvider.overrideWithValue(assets),
      if (players != null) audioSessionProvider.overrideWithValue(SilentAudioSession()),
      if (players != null)
        audioBackendFactoryProvider.overrideWithValue((name) {
          final player = FakeAudioTrackPlayer(name);
          players.add(player);
          return player;
        }),
    ],
    child: MaterialApp(
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(accessibleNavigation: talkBack, disableAnimations: true),
        child: child!,
      ),
      home: Scaffold(body: child),
    ),
  );

  Widget study({
    FeedItem? item,
    int? visit = 1,
    bool active = true,
    Future<void> Function(Future<void> Function())? studyAudio,
  }) => LearnCardView(
    item: item ?? _item,
    isActive: true,
    isFavorite: false,
    muted: false,
    buffering: false,
    pronunciationVisit: visit,
    pronunciationActive: active,
    studyAudio: studyAudio,
    onDoubleTap: () {},
    onFlip: (_) {},
    onLongPress: null,
    onToggleMute: () {},
    onReplay: () {},
  );

  final recordedItem = FeedItem(
    slot: _item.slot,
    reason: _item.reason,
    card: LearnCard.fromJson(
      _item.card.toJson()
        ..['front'] = const CardFace(
          title: 'represent',
          titleLang: 'en-US',
          titlePronunciationAudio: _recording,
        ).toJson(),
    ),
  );

  for (final back in [false, true]) {
    testWidgets('plays cached title recording first on the ${back ? 'back' : 'front'}', variant: _android, (
      tester,
    ) async {
      final players = <FakeAudioTrackPlayer>[];
      final assets = _OfflineAssets(cached: {_recording.sha256});
      var studyCalls = 0;
      await tester.pumpWidget(
        host(
          study(
            item: recordedItem,
            studyAudio: (play) async {
              studyCalls++;
              await play();
            },
          ),
          assets: assets,
          players: players,
        ),
      );
      final speaker = find.byTooltip('Speak: represent');
      if (back) {
        await tester.tap(find.byTooltip('Flip'));
        await tester.pumpAndSettle();
        expect(find.descendant(of: find.byKey(const ValueKey('study-back-header')), matching: speaker), findsOneWidget);
      }
      await tester.tap(speaker);
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(players.single.isPlaying, isTrue);
      expect(players.single.loaded?.localPath, '/cache/${_recording.sha256}');
      expect(assets.fetchCounts, isEmpty);
      expect(spoken(), isEmpty);
      expect(studyCalls, 1);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      await tester.pump();
      await tester.idle();
      expect(players.single.calls, contains('dispose'));
    });
  }

  testWidgets('an unavailable recording and local voice reveal the install prompt', variant: _android, (tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(_channel, (call) async {
      calls.add(call);
      if (call.method == 'speak') throw PlatformException(code: 'missingVoice');
      return null;
    });
    await tester.pumpWidget(
      host(
        study(item: recordedItem),
        assets: _OfflineAssets(),
        players: [],
      ),
    );
    await tester.tap(find.byTooltip('Speak: represent'));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(spoken(), ['represent']);
    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.byType(SnackBarAction), findsOneWidget);
  });

  testWidgets('a phone without a TTS service plays server audio in listen mode', variant: _android, (tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(_channel, (call) async {
      calls.add(call);
      if (call.method == 'speak') throw PlatformException(code: 'noService');
      return null;
    });
    store.settings = const AppSettings(listenMode: true);
    final players = <FakeAudioTrackPlayer>[];
    final assets = FakeAssetRepository(cached: {_recording.sha256});
    var requests = 0;
    await tester.pumpWidget(
      host(
        study(),
        players: players,
        serverSpeech: (path, cancelled) async {
          requests++;
          expect(spoken(), ['represent']);
          expect(path, startsWith('/v1/cards/test-card/pronunciation/1/'));
          expect(cancelled(), isFalse);
          return (asset: _recording, repository: assets, offerConsent: false, quiet: false);
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(requests, 1);
    expect(players.single.isPlaying, isTrue);
    expect(find.byType(SnackBar), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('a phone without a TTS service links to consent instead of Android settings', variant: _android, (
    tester,
  ) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(_channel, (call) async {
      calls.add(call);
      if (call.method == 'speak') throw PlatformException(code: 'noService');
      return null;
    });
    await tester.pumpWidget(
      host(study(), serverSpeech: (_, _) async => (asset: null, repository: null, offerConsent: true, quiet: false)),
    );
    await tester.tap(find.byTooltip('Speak: represent'));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.text('This phone has no text-to-speech service installed.'), findsOneWidget);
    expect(find.text('Enable server speech'), findsOneWidget);
    expect(find.text('Text-to-speech settings'), findsNothing);
    expect(calls.map((call) => call.method), ['speak']);
  });

  testWidgets('working local speech skips server speech and a character cap stays quiet', variant: _android, (
    tester,
  ) async {
    var missing = false;
    var requests = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(_channel, (call) async {
      if (call.method == 'speak' && missing) throw PlatformException(code: 'missingVoice');
      return null;
    });
    await tester.pumpWidget(
      host(
        study(),
        serverSpeech: (_, _) async {
          requests++;
          return (asset: null, repository: null, offerConsent: false, quiet: true);
        },
      ),
    );
    await tester.tap(find.byTooltip('Speak: represent'));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(requests, 0);
    missing = true;
    await tester.tap(find.byTooltip('Speak: represent'));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(requests, 1);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('listen mode prefers recordings and stops when TalkBack starts', variant: _android, (tester) async {
    final players = <FakeAudioTrackPlayer>[];
    final assets = FakeAssetRepository();
    await store.saveSettings(const AppSettings(listenMode: true));
    await tester.pumpWidget(
      host(
        study(item: recordedItem),
        assets: assets,
        players: players,
      ),
    );
    await tester.pumpAndSettle();
    expect(players.single.isPlaying, isTrue);
    expect(assets.fetchCounts[_recording.sha256], 1);
    expect(spoken(), isEmpty);
    await tester.pumpWidget(
      host(
        study(item: recordedItem),
        assets: assets,
        players: players,
        talkBack: true,
      ),
    );
    await tester.pumpAndSettle();
    await tester.pump();
    await tester.idle();
    expect(players.single.calls, contains('dispose'));
    await tester.tap(find.byTooltip('Speak: represent'));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(players.last.isPlaying, isTrue);
    expect(assets.fetchCounts[_recording.sha256], 1);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });

  testWidgets('mute prevents automatic and manual recording playback', variant: _android, (tester) async {
    final players = <FakeAudioTrackPlayer>[];
    final assets = FakeAssetRepository();
    await store.saveSettings(const AppSettings(listenMode: true, muted: true));
    await tester.pumpWidget(
      host(
        study(item: recordedItem),
        assets: assets,
        players: players,
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.volume_up_outlined)).onPressed, isNull);
    expect(players, isEmpty);
    expect(assets.fetchCounts, isEmpty);
    expect(spoken(), isEmpty);
  });

  for (final locale in const [Locale('en'), Locale('zh')]) {
    testWidgets('speaks only the tagged word and tapped example in ${locale.languageCode}', variant: _android, (
      tester,
    ) async {
      await tester.pumpWidget(host(study(), locale: locale));
      final front = locale.languageCode == 'zh' ? '朗读：represent' : 'Speak: represent';
      final example = locale.languageCode == 'zh' ? '朗读：I represent my team.' : 'Speak: I represent my team.';
      expect(find.text('/ˌreprɪˈzent/'), findsOneWidget);
      expect(find.byIcon(Icons.volume_up_outlined), findsOneWidget);
      expect(tester.getSize(find.byTooltip(front)), const Size(48, 48));
      expect(spoken(), isEmpty);
      await tester.tap(find.byTooltip(front));
      await tester.pump(const Duration(milliseconds: 350));
      expect(spoken(), ['represent']);
      expect(calls.first.argumentsAsMap['language'], 'en-US');

      await tester.tap(find.text('represent'));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.volume_up_outlined), findsNWidgets(3));
      final header = find.byKey(const ValueKey('study-back-header'));
      expect(find.descendant(of: header, matching: find.byTooltip(front)), findsOneWidget);
      expect(find.text('代表'), findsOneWidget);
      await tester.tap(find.byTooltip(example));
      await tester.pump(const Duration(milliseconds: 350));
      expect(spoken(), ['represent', 'I represent my team.']);
      expect(calls.last.argumentsAsMap['language'], 'en-GB');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  }

  testWidgets('Study back keeps tagged command content reachable and counts each fence once', variant: _android, (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 520);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final item = FeedItem(
      slot: _item.slot,
      reason: _item.reason,
      card: LearnCard.fromJson({
        ..._item.card.toJson(),
        'back': CardFace(
          title: 'Practice commands',
          titleLang: 'en-US',
          blocks: [
            const TextBlock(text: 'Print a label.', lang: 'en-US'),
            const CodeBlock(language: 'sh', source: 'echo first'),
            const TextBlock(
              text: 'Run these commands.\n\n```sh\necho second\n```\n\n```bash\necho third\n```',
              lang: 'en-GB',
            ),
            const QuoteBlock(text: 'Review the output.', lang: 'en-GB'),
            TextBlock(text: List.filled(16, 'Keep these commands for later.').join('\n\n')),
          ],
        ).toJson(),
      }),
    );
    await tester.pumpWidget(host(study(item: item)));
    await tester.tap(find.byTooltip('Flip'));
    await tester.pumpAndSettle();

    final back = find.byKey(const ValueKey('command-examples'));
    final scroll = find.descendant(of: back, matching: find.byType(Scrollable)).first;
    final rail = find.byType(CardActionBar);
    final s = lookupAppLocalizations(const Locale('en'));
    expect(find.text(s.cardBackContextProgress(1, 3)), findsOneWidget);
    // 卡片下面露出后两张的边。
    expect(tester.getRect(rail).top - tester.getRect(back).bottom, closeTo(20, 0.1));
    for (final label in [
      'Speak: Practice commands',
      'Speak: Print a label.',
      RegExp('^Speak: Run these commands'),
      'Speak: Review the output.',
    ]) {
      final speaker = find.byTooltip(label);
      await tester.scrollUntilVisible(speaker, 60, scrollable: scroll);
      await tester.pumpAndSettle();
      expect(find.descendant(of: back, matching: speaker.hitTestable()), findsOneWidget);
      final target = tester.getRect(speaker);
      expect(target.size, const Size(48, 48));
      expect(target.top, greaterThanOrEqualTo(tester.getRect(back).top - 0.1));
      expect(target.bottom, lessThanOrEqualTo(tester.getRect(back).bottom + 0.1));
    }
    await tester.tap(find.byTooltip('Speak: Review the output.'));
    await tester.pump(const Duration(milliseconds: 350));
    expect(spoken(), ['Review the output.']);
    final position = tester.state<ScrollableState>(scroll).position;
    position.jumpTo(position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(find.text(s.cardBackContextProgress(3, 3)), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets(
    'listen mode waits for settlement, speaks once, and speaks the first example on flip',
    variant: _android,
    (tester) async {
      store.settings = const AppSettings(listenMode: true, speechRate: 0.8);
      await tester.pumpWidget(host(study(visit: null)));
      expect(spoken(), isEmpty);
      await tester.pumpWidget(host(study()));
      await tester.pump();
      expect(spoken(), ['represent']);
      expect(calls.single.argumentsAsMap['rate'], 0.8);
      expect(calls.single.argumentsAsMap['automatic'], true);
      await tester.pumpWidget(host(study(active: false, visit: null)));
      await tester.pumpWidget(host(study()));
      await tester.pump();
      expect(spoken(), ['represent']);
      await tester.tap(find.text('represent'));
      await tester.pumpAndSettle();
      expect(spoken(), ['represent', 'I represent my team.']);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );

  testWidgets('mute, TalkBack, background and hidden routes stop or suppress speech', variant: _android, (
    tester,
  ) async {
    store.settings = const AppSettings(listenMode: true, muted: true);
    await tester.pumpWidget(host(study(), talkBack: true));
    final title = find.byTooltip('Speak: represent');
    expect(tester.widget<IconButton>(find.ancestor(of: title, matching: find.byType(IconButton))).onPressed, isNull);
    expect(spoken(), isEmpty);
    final container = ProviderScope.containerOf(tester.element(title));
    await container.read(settingsProvider.notifier).setMuted(false);
    await tester.pump();
    expect(spoken(), isEmpty);
    await tester.pumpWidget(host(study(visit: 2), talkBack: true));
    await tester.pump();
    expect(spoken(), isEmpty);
    await tester.tap(title);
    await tester.pump(const Duration(milliseconds: 350));
    expect(spoken(), ['represent']);
    expect(calls.last.argumentsAsMap['automatic'], false);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(calls.last.method, 'stop');
    await tester.pumpWidget(host(study(visit: 3)));
    await tester.pump();
    expect(spoken(), ['represent']);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(spoken(), ['represent']);

    await tester.tap(title);
    await tester.pump(const Duration(milliseconds: 350));
    final navigator = Navigator.of(tester.element(title));
    unawaited(navigator.push<void>(MaterialPageRoute(builder: (_) => const Scaffold(body: Text('Other route')))));
    await tester.pumpAndSettle();
    expect(calls.last.method, 'stop');
    expect(spoken(), ['represent', 'represent']);
  });

  testWidgets('native TalkBack cancellation releases Study audio before the accessibility rebuild', variant: _android, (
    tester,
  ) async {
    store.settings = const AppSettings(listenMode: true);
    var holdsAudio = false;
    Future<void> studyAudio(Future<void> Function() speak) async {
      holdsAudio = true;
      await speak();
      holdsAudio = false;
    }

    await tester.pumpWidget(host(study(studyAudio: studyAudio)));
    expect(calls.single.argumentsAsMap['automatic'], true);
    expect(holdsAudio, isTrue);

    // 原生监听器结束播放和方法调用，此时 Flutter 尚未收到无障碍状态变更。
    pending.single.complete();
    await tester.idle();
    expect(holdsAudio, isFalse);
    expect(calls.map((call) => call.method), ['speak']);

    await tester.pumpWidget(host(study(studyAudio: studyAudio), talkBack: true));
    await tester.pumpWidget(host(study(studyAudio: studyAudio)));
    expect(spoken(), ['represent']);

    await tester.pumpWidget(host(study(visit: 2, studyAudio: studyAudio)));
    expect(holdsAudio, isTrue);
    await tester.pumpWidget(host(study(visit: 2, studyAudio: studyAudio), talkBack: true));
    expect(calls.last.method, 'stop');
    expect(holdsAudio, isFalse);
  });

  testWidgets('Study preview plays its title recording only on tap on either face', variant: _android, (tester) async {
    final source = taggedPreview();
    final snapshot = source.snapshot;
    final preview = CommunityPreview.fromJson({
      ...source.toJson(),
      'snapshot': {
        ...snapshot.toJson(),
        'cards': [
          for (final (i, item) in snapshot.cards.indexed)
            if (i == source.cardIndex)
              {
                ...item.toJson(),
                'front': [
                  {...const TextBlock(text: 'fold', pronunciationAudio: _recording).toJson(), 'title_lang': 'en-US'},
                  ...item.front.skip(1).map((block) => block.toJson()),
                ],
              }
            else
              item.toJson(),
        ],
      },
    });
    store.settings = const AppSettings(listenMode: true);
    final assets = _OfflineAssets(cached: {_recording.sha256});
    final players = <FakeAudioTrackPlayer>[];
    await tester.pumpWidget(
      host(
        CommunityPreviewCard(
          active: true,
          preview: preview,
          onAction: (_) {},
          studyPrimary: (label: 'Join to learn', dockLabel: 'Join', icon: Icons.add, onPressed: () {}),
        ),
        assets: assets,
        players: players,
      ),
    );
    final speaker = find.byTooltip('Speak: fold');
    await tester.pump(const Duration(milliseconds: 350));
    expect(players, isEmpty);
    await tester.tap(speaker);
    await tester.pump(const Duration(milliseconds: 350));
    expect(players.single.isPlaying, isTrue);
    expect(players.single.loaded?.localPath, '/cache/${_recording.sha256}');

    await tester.tap(find.byTooltip('Flip'));
    await tester.pumpAndSettle();
    expect(players.single.calls, contains('dispose'));
    expect(find.descendant(of: find.byKey(const ValueKey('study-back-header')), matching: speaker), findsOneWidget);
    await tester.tap(speaker);
    await tester.pump(const Duration(milliseconds: 350));
    expect(players.last.isPlaying, isTrue);
    expect(players.last.loaded?.localPath, '/cache/${_recording.sha256}');
    expect(spoken(), isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('Study preview uses the public snapshot for server speech after device TTS fails', variant: _android, (
    tester,
  ) async {
    final preview = taggedPreview();
    final players = <FakeAudioTrackPlayer>[];
    final assets = FakeAssetRepository(cached: {_recording.sha256});
    final paths = <String>[];
    var deviceVoiceMissing = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(_channel, (call) async {
      calls.add(call);
      if (call.method == 'speak' && deviceVoiceMissing) throw PlatformException(code: 'missingVoice');
      return null;
    });
    await tester.pumpWidget(
      host(
        CommunityPreviewCard(
          active: true,
          preview: preview,
          onAction: (_) {},
          studyPrimary: (label: 'Join to learn', dockLabel: 'Join', icon: Icons.add, onPressed: () {}),
        ),
        players: players,
        serverSpeech: (path, _) async {
          paths.add(path);
          return (asset: _recording, repository: assets, offerConsent: false, quiet: false);
        },
      ),
    );

    const prompt = 'How do we find the area?';
    final speaker = find.byTooltip('Speak: $prompt');
    await tester.tap(speaker);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(spoken(), [prompt]);
    expect(paths, isEmpty);

    deviceVoiceMissing = true;
    await tester.tap(find.byTooltip('Flip'));
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byKey(const ValueKey('study-back-header')), matching: speaker), findsOneWidget);
    await tester.tap(speaker);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();

    final deck = Uri.encodeComponent(preview.publicDeckId);
    final prefix =
        '/v1/community/decks/$deck/versions/${preview.publicVersion}/cards/${preview.cardIndex}/pronunciation';
    expect(spoken(), [prompt, prompt]);
    expect(
      paths.single,
      matches(
        '^$prefix/[a-f0-9]{64}'
        r'$',
      ),
    );
    expect(players.single.isPlaying, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('iOS community preview offers explicit read-aloud for tagged text', variant: _ios, (tester) async {
    store.settings = const AppSettings(listenMode: true);
    final preview = taggedPreview();
    await tester.pumpWidget(host(CommunityPreviewCard(preview: preview, active: true, onAction: (_) {})));
    expect(spoken(), isEmpty);
    await tester.tap(find.byTooltip('Speak: How do we find the area?'));
    await tester.pump(const Duration(milliseconds: 350));
    expect(spoken(), ['How do we find the area?']);
    final request = calls.single.argumentsAsMap;
    expect(request['language'], 'en-US');
    expect(request['automatic'], false);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(calls.last.method, 'stop');
    expect(calls.last.argumentsAsMap['id'], request['id']);
  });

  testWidgets('community preview uses explicit tags and opens the voice settings on missing voice', variant: _android, (
    tester,
  ) async {
    final preview = taggedPreview();
    store.settings = const AppSettings(listenMode: true);
    final actions = <CommunityAction>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(_channel, (call) async {
      calls.add(call);
      if (call.method == 'speak') throw PlatformException(code: 'missingVoice');
      return null;
    });
    await tester.pumpWidget(host(CommunityPreviewCard(preview: preview, active: true, onAction: actions.add)));
    expect(spoken(), isEmpty);
    await tester.tap(find.byTooltip('Speak: How do we find the area?'));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(spoken(), ['How do we find the area?']);
    expect(find.text('Install an offline voice for en-US in Android text-to-speech settings.'), findsOneWidget);
    await tester.tap(find.text('Text-to-speech settings'));
    await tester.pump();
    expect(calls.last.method, 'settings');
    expect(actions, isEmpty);
  });
}
