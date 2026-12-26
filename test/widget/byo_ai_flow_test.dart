import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/data/ai/byo_ai_client.dart';
import 'package:memoswish/data/ai/byo_ai_service.dart';
import 'package:memoswish/data/demo/demo_feed.dart';
import 'package:memoswish/data/storage/secure_session_store.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/domain/ports/audio_session.dart';
import 'package:memoswish/domain/repositories/content_repository.dart';
import 'package:memoswish/presentation/ai/ai_providers.dart';
import 'package:memoswish/presentation/ai/ai_settings_screen.dart';
import 'package:memoswish/presentation/content/content_providers.dart';
import 'package:memoswish/presentation/feed/feed_screen.dart';
import 'package:memoswish/presentation/feed/widgets/deep_explain_drawer.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/privacy/privacy_controller.dart';
import 'package:memoswish/presentation/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fakes.dart';

class _Vault implements CredentialVault {
  String? value;
  @override
  Future<void> delete() async => value = null;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String value) async => this.value = value;
}

class _Content implements ContentRepository {
  final saved = <CardSave>[];

  @override
  Future<List<Deck>> decks() async => [demoDecks.first];

  @override
  Future<LearnCard> save(CardSave command) async {
    saved.add(command);
    return demoCards.first;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _TaskRepository extends FakeFeedRepository {
  _TaskRepository() : super([]);

  final tasks = <ExplainTask?>[];
  String provider = 'openai:example';

  @override
  Future<RepositoryResult<CardExplanation>> explainCard(
    LearnCard card, {
    String? question,
    String? locale,
    String? requestId,
    ExplainTask? task,
  }) async {
    tasks.add(task);
    return liveResult(
      CardExplanation(
        cardId: card.id,
        summary: 'server examples',
        keyPoints: const [],
        analogy: '',
        followUpQuestions: const [],
        provider: provider,
        generatedAt: DateTime.utc(2026, 12, 24),
      ),
    );
  }
}

void main() {
  late SharedPreferences prefs;
  late FakeClock clock;
  late Session session;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    clock = FakeClock();
    session = Session(
      baseUrl: 'https://learn.example.com',
      mode: ConnectionMode.selfHosted,
      serverInfo: ServerInfo.fromJson({...loadFixture('server-info.json'), 'content_lifecycle': true}),
    );
  });

  Future<void> open(
    WidgetTester tester,
    Locale locale,
    ByoAiService service,
    Widget body, {
    double scale = 1,
    _Content? content,
    FeedPage? studyPage,
    Future<bool> Function()? serverAllowed,
    FeedRepository? feed,
  }) async {
    await tester.binding.setSurfaceSize(const Size(360, 920));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          clockProvider.overrideWithValue(clock),
          sessionStoreProvider.overrideWithValue(MemorySessionStore(session: session)),
          byoAiServiceProvider.overrideWithValue(service),
          if (studyPage != null) ...[
            schedulerProvider.overrideWithValue(ManualScheduler(clock)),
            feedRepositoryProvider.overrideWithValue(FakeFeedRepository([studyPage])),
            feedbackRepositoryProvider.overrideWithValue(FakeFeedbackRepository()),
            feedbackQueueStoreProvider.overrideWithValue(MemoryFeedbackQueueStore()),
            assetRepositoryProvider.overrideWithValue(FakeAssetRepository()),
            audioPlayerFactoryProvider.overrideWithValue(() => FakePlayerFactory().call),
            audioSessionProvider.overrideWithValue(SilentAudioSession()),
            studyAccessProvider.overrideWithValue(StudyAccess.confirmed),
          ],
          if (content != null) contentRepositoryProvider.overrideWithValue(content),
          if (feed != null) feedRepositoryProvider.overrideWithValue(feed),
          if (serverAllowed != null) serverAiConsentProvider.overrideWith((_) => serverAllowed()),
        ],
        child: MaterialApp(
          locale: locale,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: body,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    if (finder.evaluate().isEmpty) await tester.scrollUntilVisible(finder, 150);
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  const key = 'widget-credential-sentinel';
  const rendered = '![remote](https://images.example.com/pixel) [link](https://links.example.com)';

  testWidgets('the study server writes examples only after consent, and never passes rules off as AI', (tester) async {
    const locale = Locale('en');
    final s = lookupAppLocalizations(locale);
    final feed = _TaskRepository();
    final service = ByoAiService(_Vault(), prefs, clock, ByoAiClient((_, _, _) => throw StateError('No provider')));
    var consent = false;
    Future<void> show() => open(
      tester,
      locale,
      service,
      Scaffold(
        body: DeepExplainDrawer(key: UniqueKey(), card: demoCards.first),
      ),
      feed: feed,
      serverAllowed: () async => consent,
    );

    await show();
    expect(find.widgetWithText(OutlinedButton, s.byoAiExamples), findsNothing);
    expect(feed.tasks, isEmpty);

    await tester.pumpWidget(const SizedBox());
    consent = true;
    await show();
    await tap(tester, find.widgetWithText(OutlinedButton, s.byoAiExamples));
    expect(feed.tasks, [null, ExplainTask.moreExamples]);
    expect(find.text('server examples'), findsOneWidget);
    expect(find.text(s.byoAiServerSource), findsOneWidget);
    expect(find.text(s.explainAnalogy), findsNothing);

    feed.provider = 'builtin-heuristic';
    await tap(tester, find.widgetWithText(OutlinedButton, s.byoAiExamples));
    expect(find.text(s.aiTaskUnavailable), findsOneWidget);
    expect(find.text('server examples'), findsNothing);
  });

  testWidgets('Study More opens AI explain and sentence check for the visible back', (tester) async {
    const locale = Locale('en');
    final s = lookupAppLocalizations(locale);
    final requests = <Map<String, Object?>>[];
    final service = ByoAiService(
      _Vault(),
      prefs,
      clock,
      ByoAiClient((_, _, body) async {
        requests.add(body!);
        return {
          'choices': [
            {
              'message': {'content': 'Study AI result'},
            },
          ],
        };
      }),
    );
    await service.save(
      ByoAiEndpoint.parse('https://ai.example.com/v1'),
      newKey: key,
      model: 'example',
      dailyCap: 50,
      enabled: true,
      approved: true,
    );
    await open(tester, locale, service, const FeedScreen(), studyPage: buildDemoFeedPage());
    await tester.tap(find.byTooltip(s.flip).hitTestable());
    await tester.pumpAndSettle();
    final header = find.byKey(const ValueKey('study-back-header'));
    expect(find.descendant(of: header, matching: find.text(demoCards.first.front.title)), findsOneWidget);
    final more = find.byTooltip(s.cardMoreActions).hitTestable();
    await tester.tap(more);
    await tester.pumpAndSettle();
    final menuCheck = find.widgetWithText(ListTile, s.byoAiCheck);
    expect(menuCheck, findsOneWidget);
    await tap(tester, menuCheck);
    final input = find.byKey(const ValueKey('byo-ai-sentence'));
    expect(input, findsOneWidget);
    expect(requests, isEmpty);
    await tester.enterText(input, 'It was serendipity.');
    await tap(tester, find.byKey(const ValueKey('byo-ai-check-submit')));
    expect(requests.single['messages'].toString(), contains('It was serendipity.'));
    expect(find.byKey(const ValueKey('byo-ai-result')), findsOneWidget);
    await tester.tap(find.descendant(of: find.byType(DeepExplainDrawer), matching: find.byType(CloseButton)));
    await tester.pumpAndSettle();
    await tester.tap(more);
    await tester.pumpAndSettle();
    await tap(tester, find.widgetWithText(ListTile, s.byoAiExplain));
    expect(requests, hasLength(2));
    expect(requests.last['messages'].toString(), isNot(contains('It was serendipity.')));
    expect(find.byKey(const ValueKey('byo-ai-result')), findsOneWidget);
  });

  Finder keyInput() =>
      find.descendant(of: find.byKey(const ValueKey('byo-ai-key')), matching: find.bySubtype<EditableText>());

  testWidgets('secure entry masks every character even when the platform allows password echo', (tester) async {
    final dispatcher = tester.binding.platformDispatcher;
    dispatcher.brieflyShowPasswordTestValue = true;
    addTearDown(dispatcher.resetBrieflyShowPassword);
    final service = ByoAiService(_Vault(), prefs, clock, ByoAiClient((_, _, _) async => null));
    await open(tester, const Locale('en'), service, const AiSettingsScreen());
    final input = keyInput();
    await tester.tap(input);
    await tester.pump();
    final state = tester.state<EditableTextState>(input);
    expect(state.widget.focusNode.hasFocus, isTrue);
    expect(tester.testTextInput.setClientArgs, containsPair('obscureText', true));
    expect(tester.testTextInput.setClientArgs, containsPair('enableSuggestions', false));
    expect(tester.testTextInput.setClientArgs, containsPair('enableIMEPersonalizedLearning', false));
    expect(tester.testTextInput.setClientArgs, containsPair('enableInlinePrediction', false));
    expect(tester.testTextInput.setClientArgs, isNot(contains('autofill')));

    for (var length = 1; length <= key.length; length++) {
      final typed = key.substring(0, length);
      tester.testTextInput.updateEditingValue(
        TextEditingValue(
          text: typed,
          selection: TextSelection.collapsed(offset: length),
        ),
      );
      await tester.pump();
      expect(state.widget.controller.text, typed);
      expect(state.renderEditable.text!.toPlainText(), state.widget.obscuringCharacter * length);
    }
  }, variant: const TargetPlatformVariant({TargetPlatform.android, TargetPlatform.iOS}));

  testWidgets('long press opens Paste without Copy or Cut, and pasted text stays masked', (tester) async {
    final dispatcher = tester.binding.platformDispatcher;
    dispatcher.brieflyShowPasswordTestValue = true;
    addTearDown(dispatcher.resetBrieflyShowPassword);
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      return switch (call.method) {
        'Clipboard.hasStrings' => {'value': true},
        'Clipboard.getData' => {'text': key},
        _ => null,
      };
    });
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));

    final service = ByoAiService(_Vault(), prefs, clock, ByoAiClient((_, _, _) async => null));
    await open(tester, const Locale('en'), service, const AiSettingsScreen());
    final input = keyInput();
    final state = tester.state<EditableTextState>(input);

    await tester.longPress(input);
    await tester.pumpAndSettle();
    expect(find.text('Paste'), findsOneWidget);
    await tap(tester, find.text('Paste'));
    expect(state.widget.controller.text, key);
    expect(state.renderEditable.text!.toPlainText(), state.widget.obscuringCharacter * key.length);

    await tap(tester, find.byKey(const ValueKey('byo-ai-base')));
    await tester.longPressAt(tester.getTopLeft(input) + Offset(8, tester.getSize(input).height / 2));
    await tester.pumpAndSettle();
    expect(state.widget.controller.selection.isCollapsed, isFalse);
    expect(find.text('Paste'), findsOneWidget);
    expect(find.text('Copy'), findsNothing);
    expect(find.text('Cut'), findsNothing);
  }, variant: const TargetPlatformVariant({TargetPlatform.android, TargetPlatform.iOS}));

  testWidgets('tapping the focused API key field reopens the dismissed keyboard', (tester) async {
    final service = ByoAiService(_Vault(), prefs, clock, ByoAiClient((_, _, _) async => null));
    await open(tester, const Locale('en'), service, const AiSettingsScreen());
    final input = keyInput();
    await tap(tester, input);
    final state = tester.state<EditableTextState>(input);
    final keyboard = tester.testTextInput;
    expect(keyboard.isVisible, isTrue);

    keyboard.hide();
    await tester.pump(const Duration(seconds: 1));
    expect(keyboard.isVisible, isFalse);
    expect(state.widget.focusNode.hasFocus, isTrue);
    keyboard.log.clear();

    await tap(tester, input);
    expect(keyboard.log.map((call) => call.method), contains('TextInput.show'));
    expect(keyboard.isVisible, isTrue);
  }, variant: const TargetPlatformVariant({TargetPlatform.android, TargetPlatform.iOS}));

  for (final locale in [const Locale('zh'), const Locale('en')]) {
    final s = lookupAppLocalizations(locale);

    testWidgets('setup, model picker, manual fallback and host consent in ${locale.languageCode}', (tester) async {
      final vault = _Vault();
      final calls = <Uri>[];
      var missing = false;
      final service = ByoAiService(
        vault,
        prefs,
        clock,
        ByoAiClient((uri, auth, body) async {
          calls.add(uri);
          expect(auth, key);
          if (body != null) {
            expect(body['model'], 'manual-model');
            return {
              'choices': [
                {
                  'message': {'content': 'OK'},
                },
              ],
            };
          }
          if (missing) throw ByoAiFailure.unavailable;
          return {
            'data': [
              {'id': 'list-model'},
            ],
          };
        }),
      );
      await open(tester, locale, service, const AiSettingsScreen());
      expect(tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value, isFalse);
      final base = find.byKey(const ValueKey('byo-ai-base'));
      final input = keyInput();
      final model = find.byKey(const ValueKey('byo-ai-model'));
      await tester.enterText(base, 'http://localhost:5000/v1');
      await tap(tester, input);
      tester.testTextInput.enterText(key);
      expect(tester.widget<EditableText>(input).obscureText, isTrue);
      final fetch = find.widgetWithText(OutlinedButton, s.byoAiFetchModels);
      await tap(tester, fetch);
      expect(find.textContaining(s.byoAiCleartextWarning), findsOneWidget);
      expect(calls, isEmpty);
      await tap(tester, find.text(s.byoAiAgree));
      await tap(tester, find.text('list-model'));
      expect(tester.widget<TextField>(model).controller!.text, 'list-model');
      expect(calls.single.path, '/v1/models');

      missing = true;
      await tap(tester, fetch);
      expect(find.text(s.byoAiModelsUnavailable), findsOneWidget);
      await tester.enterText(model, 'manual-model');
      await tap(tester, find.text(s.byoAiTest));
      expect(find.text(s.byoAiConnected), findsOneWidget);

      await tap(tester, find.byType(SwitchListTile));
      await tap(tester, find.text(s.byoAiSave));
      expect((await service.settings()).ready, isTrue);
      await tester.enterText(base, 'https://other.example.com/v1');
      await tester.pump();
      expect(tester.widget<OutlinedButton>(fetch).onPressed, isNull);
      await tap(tester, input);
      tester.testTextInput.enterText(key);
      await tap(tester, find.text(s.byoAiTest));
      expect(find.text(s.byoAiConsentTitle), findsOneWidget);
      expect(find.textContaining(s.byoAiCleartextWarning), findsNothing);
      expect(calls, hasLength(3));
      await tap(tester, find.text(s.cancelAction));
      await tap(tester, find.text(s.byoAiWithdraw));
      // 等提示条收起，再点它原来盖住的那一行。
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      expect((await service.settings()).consented, isFalse);
      await tap(tester, find.text(s.byoAiDelete));
      await tap(tester, find.byKey(const ValueKey('byo-ai-delete-confirm')));
      expect(await vault.read(), isNull);
    });

    testWidgets('explain, examples, private copy and sentence check in ${locale.languageCode}', (tester) async {
      final content = _Content();
      final requests = <Map<String, Object?>>[];
      final service = ByoAiService(
        _Vault(),
        prefs,
        clock,
        ByoAiClient((uri, auth, body) async {
          expect(uri.host, 'ai.example.com');
          expect(auth, key);
          requests.add(body!);
          return {
            'choices': [
              {
                'message': {'content': rendered},
              },
            ],
          };
        }),
      );
      await service.save(
        ByoAiEndpoint.parse('https://ai.example.com/v1'),
        newKey: key,
        model: 'example',
        dailyCap: 50,
        enabled: true,
        approved: true,
      );
      await open(
        tester,
        locale,
        service,
        Scaffold(body: DeepExplainDrawer(card: demoCards.first)),
        scale: 2,
        content: content,
        serverAllowed: () async => throw StateError('BYO must not resolve the server path'),
      );
      expect(requests, hasLength(1));
      final messages = requests.first['messages']! as List<Map<String, String>>;
      expect(messages.first['content'], contains(locale.languageCode == 'zh' ? 'Simplified Chinese' : 'English'));
      expect(find.text(s.byoAiPhoneSource), findsOneWidget);
      final result = find.byKey(const ValueKey('byo-ai-result'));
      expect(tester.widget<SelectableText>(result).data, rendered);
      expect(find.byType(Image), findsNothing);
      final examples = find.widgetWithText(OutlinedButton, s.byoAiExamples);
      expect(tester.getSize(examples).height, greaterThanOrEqualTo(48));
      await tap(tester, examples);
      expect(requests, hasLength(2));
      expect(content.saved, isEmpty);
      await tap(tester, find.text(s.byoAiPrivateCopy));
      expect(content.saved, isEmpty);
      await tap(tester, find.text(demoDecks.first.title));
      expect(content.saved.single.publish, isFalse);
      expect(content.saved.single.card.deckId, demoDecks.first.id);
      expect(content.saved.single.provenance?.method, 'provider');
      expect(content.saved.single.provenance?.sourceGenerationClaim, 'byo-ai');
      expect(content.saved.single.card.back.title, s.byoAiDisclosure);
      expect(content.saved.single.card.back.primaryText, isNot(contains('![remote]')));
      expect(content.saved.single.toJson().toString(), isNot(contains(key)));
      await tap(tester, find.widgetWithText(OutlinedButton, s.byoAiCheck));
      await tester.enterText(find.byKey(const ValueKey('byo-ai-sentence')), 'It was serendipity.');
      await tap(tester, find.byKey(const ValueKey('byo-ai-check-submit')));
      expect(requests, hasLength(3));
      expect(requests.last['messages'].toString(), contains('It was serendipity.'));
      expect(content.saved, hasLength(1));
      expect(tester.takeException(), isNull);
    });
  }
}
