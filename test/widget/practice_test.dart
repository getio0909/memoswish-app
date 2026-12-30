import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/data/platform/android_voice_recorder.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/domain/ports/audio_session.dart';
import 'package:memoswish/domain/ports/voice_recorder.dart';
import 'package:memoswish/engine/practice/practice_judge.dart';
import 'package:memoswish/presentation/appearance/appearance_controller.dart';
import 'package:memoswish/presentation/audio/pronunciation.dart';
import 'package:memoswish/presentation/audio/server_pronunciation.dart';
import 'package:memoswish/presentation/feed/feed_controller.dart';
import 'package:memoswish/presentation/feed/feed_screen.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/practice/dictation_page.dart';
import 'package:memoswish/presentation/practice/practice_providers.dart';
import 'package:memoswish/presentation/practice/practice_screen.dart';
import 'package:memoswish/presentation/privacy/privacy_controller.dart';
import 'package:memoswish/presentation/providers.dart';
import 'package:memoswish/presentation/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/appearance.dart';
import '../support/fakes.dart';

class _Judge implements PracticeJudge {
  bool works = true;
  WritingResult? writing;
  SpeechResult? speech;
  List<Stroke> strokes = const [];
  bool closed = false;

  @override
  Future<bool> get ready async => works;
  @override
  bool canRead(String answer) => WritingScript.of(answer) != null;
  @override
  Future<WritingResult?> read(List<Stroke> strokes, List<String> answers) async {
    this.strokes = strokes;
    return works ? writing : null;
  }

  @override
  Future<List<({String text, String shown})>?> reading(String text, String language, {String? hint}) async =>
      works ? [(text: text, shown: 'haʊs')] : null;
  @override
  Future<SpeechResult?> listen(Float32List samples, String text, String language, {String? hint}) async =>
      works ? speech : null;
  @override
  void close() => closed = true;
}

class _Recorder implements VoiceRecorder {
  VoiceFailure? failure;
  bool openedSettings = false;
  int cancelled = 0;
  Completer<Uint8List?>? _recording;
  final _levels = StreamController<double>.broadcast();

  @override
  bool get supported => true;
  @override
  Stream<double> get levels => _levels.stream;
  @override
  Future<Uint8List?> record() {
    if (failure case final failure?) throw VoiceException(failure);
    return (_recording = Completer()).future;
  }

  void hear() => _levels.add(.4);
  @override
  Future<void> finish() async => _recording?.complete(Uint8List(3200));
  @override
  Future<void> cancel() async {
    cancelled++;
    if (_recording?.isCompleted == false) _recording!.complete(null);
  }

  @override
  Future<void> play(Uint8List recording) async {}
  @override
  Future<void> stopPlaying() async {}
  @override
  Future<void> openSettings() async => openedSettings = true;
}

LearnCard _card(String word, String meaning, {String lang = 'en-US', String deck = 'deck', AssetRef? recording}) =>
    LearnCard(
      id: word,
      deckId: deck,
      language: 'zh-CN',
      front: CardFace(title: word, titleLang: lang, titlePronunciationAudio: recording),
      back: CardFace(title: meaning),
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );

List<FeedItem> _items(List<LearnCard> cards) => [
  for (final (slot, card) in cards.indexed) FeedItem(slot: slot, reason: FeedReason.new_, card: card),
];

FeedPage _page(List<LearnCard> cards, {StudyProgress? progress}) => FeedPage(
  sessionId: 'session',
  items: _items(cards),
  nextCursor: 'next',
  prefetch: const PrefetchManifest(windowBefore: 1, windowAfter: 1, entries: []),
  generatedAt: DateTime.utc(2026),
  progress: progress,
);

class _Phone {
  _Phone(this.tester);
  final WidgetTester tester;
  final judge = _Judge();
  final recorder = _Recorder();
  final recordings = FakePlayerFactory();
  final store = MemorySessionStore(
    session: Session(
      mode: ConnectionMode.selfHosted,
      baseUrl: 'https://learn.example',
      serverInfo: ServerInfo.fromJson(loadFixture('server-info.json')),
    ),
  );
  final spoken = <(String, double)>[];
  late FakeFeedRepository feed;

  /// 朗读通道返回的错误；null 表示读出来了。
  String? voiceError;

  /// 向服务端找过的发音。
  final asked = <String>[];
  bool capped = false;

  Future<void> open(
    Widget home, {
    List<FeedPage> pages = const [],
    List<FeedPage> learned = const [],
    AppSettings settings = const AppSettings(),
    double scale = 1,
    Size size = const Size(400, 800),
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const speech = MethodChannel('com.memoswish.app/community-speech');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(speech, (call) async {
      if (call.method != 'speak') return null;
      final arguments = call.arguments as Map<Object?, Object?>;
      spoken.add((arguments['text']! as String, arguments['rate']! as double));
      if (voiceError case final code?) throw PlatformException(code: code);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(speech, null));
    final clock = FakeClock();
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    feed = FakeFeedRepository(pages)..practicePages.addAll(learned);
    store.settings = settings;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          appearanceStoreProvider.overrideWithValue(testAppearanceStore(prefs)),
          sessionStoreProvider.overrideWithValue(store),
          clockProvider.overrideWithValue(clock),
          schedulerProvider.overrideWithValue(ManualScheduler(clock)),
          feedRepositoryProvider.overrideWithValue(feed),
          feedbackRepositoryProvider.overrideWithValue(FakeFeedbackRepository()),
          feedbackQueueStoreProvider.overrideWithValue(MemoryFeedbackQueueStore()),
          assetRepositoryProvider.overrideWithValue(FakeAssetRepository()),
          audioPlayerFactoryProvider.overrideWithValue(() => FakePlayerFactory().call),
          audioBackendFactoryProvider.overrideWithValue(recordings.call),
          studyAccessProvider.overrideWithValue(StudyAccess.confirmed),
          audioSessionProvider.overrideWithValue(SilentAudioSession()),
          offlineStudyProvider.overrideWithValue(null),
          practiceJudgeProvider.overrideWith((ref) {
            ref.onDispose(judge.close);
            return judge;
          }),
          voiceRecorderProvider.overrideWithValue(recorder),
          serverPronunciationProvider.overrideWithValue((path, _) async {
            asked.add(path);
            return (asset: null, repository: null, offerConsent: false, quiet: capped);
          }),
        ],
        child: MaterialApp(
          theme: buildMemoswishTheme(brightness: Brightness.light),
          locale: Locale(settings.locale),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: home,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(String key) async {
    final target = find.byKey(ValueKey(key));
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<void> leave() async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  Future<void> write() async {
    final target = find.byKey(const ValueKey('dictation-board'), skipOffstage: false);
    // 测试字体比真实字体宽得多，小屏上白板可能在下面。
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    final board = tester.getCenter(target);
    final finger = await tester.startGesture(board);
    await finger.moveBy(const Offset(40, 30));
    await finger.moveBy(const Offset(20, -40));
    await finger.up();
    await tester.pumpAndSettle();
  }

  Future<void> say(SpeechResult result) async {
    judge.speech = result;
    final again = find.byKey(const ValueKey('speaking-again'));
    await tester.tap(again.evaluate().isEmpty ? find.byKey(const ValueKey('speaking-record')) : again);
    await tester.pump();
    recorder.hear();
    await tester.pump();
    expect(find.text('Listening'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('speaking-record')));
    await tester.pumpAndSettle();
  }
}

Widget _practice(List<LearnCard> cards, {String? deckId, Deck? deck}) => PracticeScreen(
  source: PracticeSource(deckId: deckId, loaded: _items(cards)),
  deck: deck,
);

final _words = [_card('house', '房子'), _card('bird', '鸟')];
final _deck = Deck(id: 'deck', title: 'Words', language: 'en', cardCount: 2, createdAt: DateTime.utc(2026));

SpeechResult _heard(SpeechVerdict verdict, {String? wrong}) => SpeechResult(verdict, [
  SpokenResult('house', 'haʊs', [const SoundResult('h'), const SoundResult('aʊ'), SoundResult('s', heard: wrong)]),
]);

const _android = TargetPlatformVariant({TargetPlatform.android});

void main() {
  testWidgets('dictation plays the word, reads the writing and shows how it went', (tester) async {
    final phone = _Phone(tester);
    await phone.open(_practice(_words));
    expect(find.text('2 words'), findsNWidgets(2));
    await phone.tap('practice-dictation');
    expect(phone.spoken, [('house', 1.0)]);
    expect(find.text('房子'), findsOneWidget);
    expect(find.text('house'), findsNothing);
    final check = find.byKey(const ValueKey('dictation-check'));
    expect(tester.widget<FilledButton>(check).onPressed, isNull);
    await phone.tap('dictation-slow');
    expect(phone.spoken.last.$2, lessThan(.8));

    await phone.write();
    await phone.tap('board-undo');
    expect(tester.widget<FilledButton>(check).onPressed, isNull);
    await phone.write();
    await phone.write();
    phone.judge.writing = const WritingResult('hause');
    await phone.tap('dictation-check');
    expect(phone.judge.strokes, hasLength(2));
    expect(phone.judge.strokes.first.length, greaterThanOrEqualTo(6));
    expect(find.text('Have another look'), findsOneWidget);
    expect(find.text('It reads “hause”'), findsOneWidget);

    await phone.tap('dictation-again');
    await phone.write();
    phone.judge.writing = const WritingResult('house', answer: 'house');
    await phone.tap('dictation-check');
    expect(find.text('Right'), findsOneWidget);
    // 翻到下一个词的途中不能露出它的答案。
    await tester.tap(find.byKey(const ValueKey('practice-next')));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 40));
      expect(find.text('bird'), findsNothing);
    }
    await tester.pumpAndSettle();
    expect(phone.spoken.last.$1, 'bird');

    // 手机认错时由学习者改判，直接看答案算没写对。
    await phone.write();
    phone.judge.writing = const WritingResult('bind');
    await phone.tap('dictation-check');
    await phone.tap('dictation-mine');
    expect(find.text('Right'), findsOneWidget);
    await phone.tap('practice-next');
    expect(find.text('All 2 right'), findsOneWidget);
    expect(find.byKey(const ValueKey('practice-repeat')), findsNothing);
  }, variant: _android);

  testWidgets('missed words come round again until they are right', (tester) async {
    final phone = _Phone(tester);
    await phone.open(_practice(_words));
    await phone.tap('practice-dictation');
    await phone.tap('dictation-reveal');
    expect(find.text('Answer'), findsOneWidget);
    expect(find.byKey(const ValueKey('dictation-mine')), findsNothing);
    await phone.tap('practice-next');
    await phone.write();
    phone.judge.writing = const WritingResult('bird', answer: 'bird');
    await phone.tap('dictation-check');
    await phone.tap('practice-next');
    expect(find.text('1 of 2 right'), findsOneWidget);
    await phone.tap('practice-repeat');
    expect(phone.spoken.last.$1, 'house');
    expect(find.text('1 / 1'), findsOneWidget);
    await phone.write();
    phone.judge.writing = const WritingResult('house', answer: 'house');
    await phone.tap('dictation-check');
    expect(find.text('Done'), findsOneWidget);
    await phone.tap('practice-next');
    expect(find.text('Right!'), findsOneWidget);
  }, variant: _android);

  testWidgets('a phone without a voice asks from the meaning', (tester) async {
    // 服务端今天的朗读额度用完也一样。
    final phone = _Phone(tester)
      ..voiceError = 'missingVoice'
      ..capped = true;
    await phone.open(_practice([_card('house', '房子'), _card('the', 'the 表示特指')]));
    await phone.tap('practice-dictation');
    expect(find.text('Write the word for this'), findsOneWidget);
    expect(find.text('This phone cannot read English aloud.'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    await phone.tap('dictation-reveal');
    await phone.tap('practice-next');
    // 没有声音，解释又会泄露答案：先看，动笔就盖住。
    expect(find.text('the'), findsOneWidget);
    await phone.write();
    expect(find.text('the'), findsNothing);
  }, variant: _android);

  testWidgets('notes on the card are not read out, and its recordings are still found', (tester) async {
    final phone = _Phone(tester)..voiceError = 'missingVoice';
    await phone.open(_practice([_card('house (n.)', '房子'), _card('learn', '学习')]));
    await phone.tap('practice-speaking');
    await phone.tap('speaking-example');
    expect(phone.spoken.single.$1, 'house');
    expect(phone.asked.single, endsWith('/${PronunciationText.of('house (n.)', 'en-US')!.blockDigest}'));
    expect(find.byKey(const ValueKey('speaking-example')), findsNothing);
    // 上一个词放不出来，不代表下一个也放不出来。
    phone.voiceError = null;
    await phone.tap('practice-next');
    await phone.tap('speaking-example');
    expect(phone.spoken.last.$1, 'learn');
    expect(find.byKey(const ValueKey('speaking-example')), findsOneWidget);
  }, variant: _android);

  testWidgets("a card's own recording can be slowed down too", (tester) async {
    final phone = _Phone(tester);
    const recording = AssetRef(
      key: 'house.mp3',
      url: '/v1/assets/house.mp3',
      mime: 'audio/mpeg',
      bytes: 1024,
      sha256: 'recording-digest',
    );
    await phone.open(_practice([_card('house', '房子', recording: recording)]));
    await phone.tap('practice-dictation');
    expect(phone.recordings.players['pronunciation']!.calls, contains('play'));
    expect(phone.recordings.players['pronunciation']!.calls, isNot(contains('rate:0.6')));
    await phone.tap('dictation-slow');
    // 上一次播放收尾时等的是测试时钟之外的 Future。
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
    await tester.pumpAndSettle();
    expect(phone.recordings.players['pronunciation']!.calls, containsAllInOrder(['rate:0.6', 'play']));
    expect(phone.spoken, isEmpty);
  }, variant: _android);

  testWidgets('sound that is off silences the learner too', (tester) async {
    final phone = _Phone(tester);
    await phone.open(_practice(_words), settings: const AppSettings(muted: true));
    await phone.tap('practice-speaking');
    await phone.say(_heard(SpeechVerdict.good));
    expect(find.byKey(const ValueKey('speaking-mine')), findsNothing);
    await tester.tap(find.text('Turn sound on'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('speaking-mine')), findsOneWidget);
  }, variant: _android);

  testWidgets('choosing another language starts over', (tester) async {
    final phone = _Phone(tester);
    await phone.open(_practice(_words, deckId: 'deck', deck: _deck));
    await phone.tap('practice-dictation');
    for (var i = 0; i < 2; i++) {
      await phone.tap('dictation-reveal');
      await phone.tap('practice-next');
    }
    expect(find.text('0 of 2 right'), findsOneWidget);
    await phone.tap('practice-language');
    await tester.tap(find.text('Español'));
    await tester.pumpAndSettle();
    expect(find.text('0 of 2 right'), findsNothing);
    expect(find.text('2 words'), findsNWidgets(2));
  }, variant: _android);

  testWidgets('sound that is off can be turned on from the page', (tester) async {
    final phone = _Phone(tester);
    await phone.open(_practice(_words), settings: const AppSettings(muted: true));
    await phone.tap('practice-dictation');
    expect(phone.spoken, isEmpty);
    expect(find.text('Write the word for this'), findsOneWidget);
    await tester.tap(find.text('Turn sound on'));
    await tester.pumpAndSettle();
    expect(phone.spoken.single.$1, 'house');
    expect(find.text('Listen, then write it'), findsOneWidget);
  }, variant: _android);

  testWidgets('the keyboard checks what was typed', (tester) async {
    final phone = _Phone(tester);
    await phone.open(_practice(_words));
    await phone.tap('practice-dictation');
    await phone.tap('dictation-keyboard');
    final field = find.byKey(const ValueKey('dictation-field'));
    await tester.enterText(field, 'hause');
    await tester.pump();
    await phone.tap('dictation-check');
    expect(find.text('Have another look'), findsOneWidget);
    await phone.tap('dictation-again');
    await tester.enterText(field, ' House ');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('Right'), findsOneWidget);
    expect(phone.judge.strokes, isEmpty);
    // 选过键盘以后，后面的词也用键盘。
    await phone.tap('practice-next');
    expect(field, findsOneWidget);
  }, variant: _android);

  testWidgets('when the phone cannot judge, the learner does', (tester) async {
    final phone = _Phone(tester)..judge.works = false;
    await phone.open(_practice(_words));
    await phone.tap('practice-dictation');
    await phone.write();
    await phone.tap('dictation-check');
    expect(find.text('Compare it yourself'), findsOneWidget);
    await phone.tap('practice-self-right');
    await phone.write();
    await phone.tap('dictation-check');
    await phone.tap('practice-not-yet');
    expect(find.text('1 of 2 right'), findsOneWidget);
  }, variant: _android);

  testWidgets('speaking marks the sound that was off', (tester) async {
    final phone = _Phone(tester);
    await phone.open(_practice(_words));
    await phone.tap('practice-speaking');
    expect(find.text('/haʊs/'), findsOneWidget);
    expect(phone.spoken, isEmpty);
    await phone.say(_heard(SpeechVerdict.close, wrong: 'z'));
    expect(find.text('Nearly. Look at the marked sounds'), findsOneWidget);
    expect(find.text('like z'), findsOneWidget);
    await phone.say(_heard(SpeechVerdict.different, wrong: 'z'));
    expect(find.text('That sounded like another word'), findsOneWidget);
    expect(find.text('like z'), findsNothing);
    await phone.say(_heard(SpeechVerdict.good));
    expect(find.text('Every sound was right'), findsOneWidget);
    await phone.tap('speaking-example');
    expect(phone.spoken.single.$1, 'house');
    await phone.tap('practice-next');
    await phone.say(const SpeechResult(SpeechVerdict.unheard));
    expect(find.textContaining('I did not catch that'), findsOneWidget);
    await phone.tap('practice-next');
    expect(find.text('1 of 2 right'), findsOneWidget);
  }, variant: _android);

  testWidgets('a tone that was off is spelled out', (tester) async {
    final phone = _Phone(tester);
    await phone.open(_practice([_card('中午', 'noon', lang: 'zh-CN')]), settings: const AppSettings());
    await phone.tap('practice-speaking');
    await phone.say(
      const SpeechResult(SpeechVerdict.close, [
        SpokenResult('中', 'zhōng', [SoundResult('zh'), SoundResult('ōng')], heard: 'zhóng', tone: 1, heardTone: 2),
        SpokenResult('午', 'wǔ', [SoundResult('wǔ')]),
      ]),
    );
    expect(find.text('like zhóng'), findsOneWidget);
    expect(find.text('中  Say tone 1. It sounded like tone 2'), findsOneWidget);
  }, variant: _android);

  testWidgets('a word can be skipped without speaking', (tester) async {
    final phone = _Phone(tester);
    await phone.open(_practice(_words));
    await phone.tap('practice-speaking');
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    await phone.say(_heard(SpeechVerdict.good));
    await phone.tap('practice-next');
    expect(find.text('1 of 2 right'), findsOneWidget);
  }, variant: _android);

  testWidgets('without the microphone the page says what to do', (tester) async {
    final phone = _Phone(tester)..recorder.failure = VoiceFailure.blocked;
    await phone.open(_practice(_words));
    await phone.tap('practice-speaking');
    await phone.tap('speaking-record');
    expect(find.text('Without the microphone the app cannot hear you.'), findsOneWidget);
    await tester.tap(find.text('Open settings'));
    expect(phone.recorder.openedSettings, isTrue);
    phone.recorder.failure = VoiceFailure.unavailable;
    await phone.tap('speaking-record');
    expect(find.textContaining('The microphone is not available'), findsOneWidget);
    // 离开页面、切到后台都停止录音。
    phone.recorder.failure = null;
    await tester.tap(find.byKey(const ValueKey('speaking-record')));
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.pump();
    expect(phone.recorder.cancelled, 1);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('Tap and speak'), findsOneWidget);
  }, variant: _android);

  testWidgets('words of an unmarked deck wait for a language and it is remembered', (tester) async {
    final phone = _Phone(tester)..judge.works = false;
    final card = LearnCard(
      id: 'madrugar',
      deckId: 'deck',
      language: 'en',
      front: const CardFace(title: 'madrugar'),
      back: const CardFace(title: 'to get up early'),
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );
    await phone.open(_practice([card], deckId: 'deck', deck: _deck));
    expect(find.text('No words to practice here'), findsOneWidget);
    await phone.tap('practice-language');
    await tester.tap(find.text('Español'));
    await tester.pumpAndSettle();
    expect(phone.store.settings.practiceLanguages, {'deck': 'es-ES'});
    expect(AppSettings.fromJson(phone.store.settings.toJson()).practiceLanguages, {'deck': 'es-ES'});
    await phone.tap('practice-speaking');
    await tester.tap(find.byKey(const ValueKey('speaking-record')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('speaking-record')));
    await tester.pumpAndSettle();
    expect(find.textContaining('The phone cannot check this one yet'), findsOneWidget);
    await phone.tap('practice-self-right');
    expect(find.text('Right!'), findsOneWidget);
  }, variant: _android);

  testWidgets('learned cards come first and a word is practised once', (tester) async {
    final phone = _Phone(tester);
    final words = [for (var i = 0; i < 12; i++) _card('word${String.fromCharCode(97 + i)}', '词$i')];
    await phone.open(
      _practice([_card('new', '新'), words.first]),
      learned: [
        _page([...words, _card('WORDA', '同一个词')]),
      ],
    );
    expect(phone.feed.practiceRequests, hasLength(1));
    expect(find.text('10 words'), findsNWidgets(2));
    await phone.tap('practice-dictation');
    expect(phone.spoken.single.$1, 'worda');
    for (var i = 0; i < 10; i++) {
      await phone.tap('dictation-reveal');
      await phone.tap('practice-next');
    }
    expect(find.text('0 of 10 right'), findsOneWidget);
    expect(find.text('3 more words'), findsOneWidget);
    await phone.tap('practice-more');
    expect(phone.spoken.last.$1, 'wordk');
    expect(find.text('1 / 3'), findsOneWidget);
  }, variant: _android);

  testWidgets('study offers practice only where there are words, and holds still meanwhile', (tester) async {
    final phone = _Phone(tester);
    await phone.open(const FeedScreen(), pages: [_page(_words)]);
    final state = ProviderScope.containerOf(tester.element(find.byType(FeedScreen)));
    expect(find.byKey(const ValueKey('practise-words')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('practise-words')));
    await tester.pumpAndSettle();
    expect(find.byType(PracticeScreen), findsOneWidget);
    expect(state.read(feedControllerProvider.notifier).covered, isTrue);
    await phone.leave();
    expect(state.read(feedControllerProvider.notifier).covered, isFalse);
    expect(phone.judge.closed, isTrue);

    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Write this word'));
    await tester.pumpAndSettle();
    expect(find.byType(DictationPage), findsOneWidget);
    expect(find.text('1 / 1'), findsOneWidget);
    await phone.leave();
    expect(state.read(feedControllerProvider).emittedFeedback, 0);
  }, variant: _android);

  testWidgets('with nothing left to study the learned words decide whether practice is offered', (tester) async {
    const done = StudyProgress(due: 0, fresh: 0, practice: 9);
    final phone = _Phone(tester);
    await phone.open(
      const FeedScreen(),
      pages: [_page(const [], progress: done)],
      learned: [_page(_words), _page(_words)],
    );
    await phone.tap('study-write-and-say');
    expect(find.byType(PracticeScreen), findsOneWidget);
    expect(find.text('2 words'), findsNWidgets(2));
  }, variant: _android);

  testWidgets('decks without words of another language stay as they were', (tester) async {
    final phone = _Phone(tester);
    await phone.open(
      const FeedScreen(),
      pages: [
        _page([_card('光合作用是什么？', '植物把光变成养分', lang: 'zh-CN')]),
      ],
      settings: const AppSettings(locale: 'zh'),
    );
    expect(find.byKey(const ValueKey('practise-words')), findsNothing);
    await tester.tap(find.text('更多'));
    await tester.pumpAndSettle();
    expect(find.text('手写这个词'), findsNothing);
    expect(find.text('听写和跟读'), findsNothing);
  }, variant: _android);

  testWidgets('every page fits small phones, large text and landscape', (tester) async {
    for (final (size, scale) in const [
      (Size(320, 568), 1.0),
      (Size(320, 640), 2.0),
      (Size(392, 872), .8),
      (Size(800, 360), 1.3),
    ]) {
      for (final locale in ['zh', 'en']) {
        final phone = _Phone(tester);
        await phone.open(
          _practice([_card('straightforward', '直截了当的；容易懂的')], deckId: 'deck', deck: _deck),
          settings: AppSettings(locale: locale),
          scale: scale,
          size: size,
        );
        await phone.tap('practice-dictation');
        await phone.write();
        phone.judge.writing = const WritingResult('straitforward');
        await phone.tap('dictation-check');
        await phone.tap('practice-next');
        await phone.tap('practice-speaking');
        phone.judge.speech = _heard(SpeechVerdict.close, wrong: 'z');
        await phone.tap('speaking-record');
        await phone.recorder.finish();
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('speaking-verdict')), findsOneWidget);
        await phone.tap('practice-next');
        expect(tester.takeException(), isNull, reason: '$size $scale $locale');
        await tester.pumpWidget(const SizedBox());
      }
    }
  }, variant: _android);

  testWidgets('screen readers get the keyboard and spoken results', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      accessibleNavigation: true,
    );
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final semantics = tester.ensureSemantics();
    final phone = _Phone(tester);
    await phone.open(_practice(_words));
    await phone.tap('practice-dictation');
    expect(find.byKey(const ValueKey('dictation-field')), findsOneWidget);
    expect(find.bySemanticsLabel('Play again'), findsOneWidget);
    expect(find.bySemanticsLabel('1 of 2'), findsOneWidget);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await phone.leave();
    await phone.tap('practice-speaking');
    await phone.say(_heard(SpeechVerdict.close, wrong: 'z'));
    expect(find.bySemanticsLabel('house haʊs, s like z'), findsOneWidget);
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    semantics.dispose();
  }, variant: _android);

  test('letters that are missing or different are found in order', () {
    Set<int> kept(String answer, String read) => matchedLetters(answer.split(''), read.split(''));
    expect(kept('house', 'hause'), {0, 2, 3, 4});
    expect(kept('house', ''), isEmpty);
    expect(kept('House', 'house'), {0, 1, 2, 3, 4});
    expect(kept('look after', 'lookafter'), {0, 1, 2, 3, 5, 6, 7, 8, 9});
  });

  testWidgets('the recorder speaks to Android and reports why it cannot listen', (tester) async {
    const channel = MethodChannel('com.memoswish.app/voice');
    final calls = <String>[];
    String? error;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      if (error case final code?) throw PlatformException(code: code);
      return call.method == 'record' ? Uint8List(4) : null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    const recorder = AndroidVoiceRecorder();
    expect(await recorder.record(), hasLength(4));
    for (final (code, failure) in [
      ('denied', VoiceFailure.denied),
      ('blocked', VoiceFailure.blocked),
      ('busy', VoiceFailure.unavailable),
    ]) {
      error = code;
      await expectLater(recorder.record(), throwsA(isA<VoiceException>().having((e) => e.failure, 'failure', failure)));
    }
    await recorder.play(Uint8List(2));
    await recorder.stopPlaying();
    await recorder.finish();
    await recorder.cancel();
    await recorder.openSettings();
    expect(calls.skip(4), ['play', 'stopPlaying', 'finish', 'cancel', 'settings']);
  });
}
