import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/data/ai/byo_ai_service.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/domain/ports/audio_session.dart';
import 'package:memoswish/engine/auth/account_actions.dart';
import 'package:memoswish/presentation/account/access_screen.dart';
import 'package:memoswish/presentation/account/account_screen.dart';
import 'package:memoswish/presentation/account/password_screen.dart';
import 'package:memoswish/presentation/account/workspace_screen.dart';
import 'package:memoswish/presentation/ai/ai_providers.dart';
import 'package:memoswish/presentation/appearance/appearance_controller.dart';
import 'package:memoswish/presentation/connect/connect_controller.dart';
import 'package:memoswish/presentation/connect/connect_screen.dart';
import 'package:memoswish/presentation/content/card_editor.dart';
import 'package:memoswish/presentation/content/content_providers.dart';
import 'package:memoswish/presentation/content/content_screen.dart';
import 'package:memoswish/presentation/diagnostics/diagnostic_control.dart';
import 'package:memoswish/presentation/feed/feed_screen.dart';
import 'package:memoswish/presentation/feed/widgets/deep_explain_drawer.dart';
import 'package:memoswish/presentation/feed/widgets/stats_starred_sheet.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/l10n/interface_language_tile.dart';
import 'package:memoswish/presentation/l10n/localization.dart';
import 'package:memoswish/presentation/layout/main_navigation.dart';
import 'package:memoswish/presentation/layout/screen_list.dart';
import 'package:memoswish/presentation/library/library_screen.dart';
import 'package:memoswish/presentation/privacy/privacy_controller.dart';
import 'package:memoswish/presentation/privacy/privacy_screen.dart';
import 'package:memoswish/presentation/providers.dart';
import 'package:memoswish/presentation/settings/learning_controls_screen.dart';
import 'package:memoswish/presentation/settings/settings_screen.dart';
import 'package:memoswish/presentation/startup_failure.dart';
import 'package:memoswish/presentation/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../content/editor_test.dart' show EditorRepository;
import '../engine/account_actions_test.dart' show FakeAccount, FakeExport;
import '../engine/account_lifecycle_test.dart' show FakeLifecycleAccount;
import '../support/appearance.dart';
import '../support/fakes.dart';
import '../support/library_fakes.dart';
import '../support/session_fakes.dart';
import 'access_screen_test.dart' show AccessApi;
import 'learning_controls_test.dart' show ControlsApi;
import 'password_screen_test.dart' show FormApi;
import 'privacy_test.dart' show PrivacyApi, PrivacyNetwork, eligible;

class _Host extends ConsumerWidget {
  const _Host(this.screen, {this.brightness = Brightness.dark});
  final Widget screen;
  final Brightness brightness;

  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp(
    theme: buildMemoswishTheme(brightness: brightness),
    locale: resolveAppLocale(ref.watch(settingsProvider).locale),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    builder: (context, child) => ColoredBox(
      color: Theme.of(context).colorScheme.surface,
      child: MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(2), disableAnimations: true),
        child: child!,
      ),
    ),
    home: screen,
  );
}

class _Content extends EditorRepository {
  final deck = Deck(id: 'deck', title: 'Private deck 私有卡组', language: 'zh', cardCount: 1200, createdAt: DateTime(2026));
  @override
  Future<List<Deck>> decks({int offset = 0}) async => [deck];
  @override
  Future<List<ContentReport>> reports(String id, {int offset = 0}) async => [
    ContentReport(
      id: 'report',
      cardId: id,
      userId: 'user',
      observedRevision: 1,
      evidenceAvailable: false,
      text: 'Reported issue 待纠正',
      sources: const [],
      createdAt: DateTime(2026),
    ),
  ];
  @override
  Future<List<CardRevision>> revisions(String id, {int before = 4294967296}) async => [
    CardRevision(revision: 1, card: latest),
  ];
  @override
  Future<List<StarterDeck>> starters() async => const [
    StarterDeck(
      id: 'starter',
      title: 'Starter 起步',
      description: 'Full description 完整说明',
      attribution: 'Author',
      rights: 'CC0',
    ),
  ];
  @override
  Future<List<LearnCard>> cards(String deckId, {int offset = 0, String query = ''}) async => [latest];
}

class _FailingAuth implements AuthRepository {
  final gate = Completer<void>();
  int requests = 0;
  @override
  Future<ServerInfo> fetchServerInfo(String baseUrl) async {
    requests++;
    await gate.future;
    throw const NetworkException('Private transport sentinel');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void _landscape(WidgetTester tester) {
  tester.view.physicalSize = const Size(568, 320);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetViewInsets);
}

// 验证长警告的最后一行确实能滚入可视区域，不能只断言文本已构建。
Future<void> _readWarningEnd(WidgetTester tester, String warning) async {
  final text = find.text(warning);
  await Scrollable.ensureVisible(tester.element(text), alignment: 1);
  await tester.pumpAndSettle();
  final scroll = find.ancestor(of: text, matching: find.byType(Scrollable)).first;
  final viewport = tester.getRect(scroll);
  final end = tester.getRect(text).bottom;
  expect(viewport.height, greaterThan(0));
  expect(end, greaterThan(viewport.top));
  expect(end, lessThanOrEqualTo(viewport.bottom + 0.1));
  expect(tester.takeException(), isNull);
}

Future<void> _tapVisible(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  expect(target.hitTestable(), findsOneWidget);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  late SharedPreferences appearancePrefs;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    appearancePrefs = await SharedPreferences.getInstance();
  });
  for (final size in [const Size(320, 568), const Size(568, 320)]) {
    for (final language in ['zh', 'en']) {
      for (final brightness in Brightness.values) {
        for (final screen in [
          'connect',
          'account',
          'workspace',
          'password',
          'access',
          'privacy',
          'settings',
          'diagnostics',
          'controls',
          'library',
          'content',
          'content-create',
          'content-starter',
          'content-import',
          'content-agent',
          'content-deck',
          'content-edit-deck',
          'editor',
          'reports',
          'history',
          'stats',
          'explanation',
          'feed',
        ]) {
          testWidgets(
            '$screen $language $brightness $size: semantics and final controls reachable at 200% reduced motion',
            (tester) async {
              tester.view.physicalSize = size;
              tester.view.devicePixelRatio = 1;
              addTearDown(tester.view.resetPhysicalSize);
              addTearDown(tester.view.resetDevicePixelRatio);
              final semantics = tester.ensureSemantics();
              try {
                final clock = FakeClock();
                final session = screen == 'workspace' || screen == 'access'
                    ? opaque(clock)
                    : Session(
                        mode: ConnectionMode.selfHosted,
                        baseUrl: 'https://learn.example',
                        serverInfo: ServerInfo.fromJson({
                          ...loadFixture('server-info.json'),
                          'features': ['self-hosted', 'personal-library-v1'],
                        }),
                      );
                final network = PrivacyNetwork()..records = eligible();
                final sessions = SessionNetwork()
                  ..members = [const MembershipSummary(tenantId: 't1', name: 'Workspace 工作区', role: 'member')];
                final controls = ControlsApi();
                addTearDown(controls.close);
                final repo = _Content();
                final container = ProviderContainer(
                  overrides: [
                    clockProvider.overrideWithValue(clock),
                    schedulerProvider.overrideWithValue(ManualScheduler(clock)),
                    sharedPreferencesProvider.overrideWithValue(appearancePrefs),
                    appearanceStoreProvider.overrideWithValue(testAppearanceStore(appearancePrefs)),
                    sessionStoreProvider.overrideWithValue(
                      MemorySessionStore(session: screen == 'connect' || screen == 'password' ? null : session),
                    ),
                    accountRepositoryProvider.overrideWithValue(FakeAccount()),
                    contentRepositoryProvider.overrideWithValue(repo),
                    libraryRepositoryProvider.overrideWithValue(LibraryFake()),
                    feedRepositoryProvider.overrideWithValue(FakeFeedRepository([testPage(3)])),
                    byoAiSettingsProvider.overrideWith((ref) async => const ByoAiSettings()),
                    serverAiConsentProvider.overrideWith((ref) async => true),
                    feedbackRepositoryProvider.overrideWithValue(FakeFeedbackRepository()),
                    feedbackQueueStoreProvider.overrideWithValue(MemoryFeedbackQueueStore()),
                    assetRepositoryProvider.overrideWithValue(FakeAssetRepository()),
                    audioPlayerFactoryProvider.overrideWithValue(() => FakePlayerFactory().call),
                    studyAccessProvider.overrideWithValue(StudyAccess.confirmed),
                    audioSessionProvider.overrideWithValue(SilentAudioSession()),
                    apiFactoryProvider.overrideWithValue(
                      (url, {accessToken, mode = ConnectionMode.selfHosted}) => screen == 'workspace'
                          ? SessionApi(sessions, baseUrl: url, accessToken: accessToken, mode: mode)
                          : screen == 'access'
                          ? AccessApi(sessions, [], baseUrl: url, accessToken: accessToken, mode: mode)
                          : PrivacyApi(network, baseUrl: url, accessToken: accessToken, mode: mode),
                    ),
                  ],
                );
                addTearDown(container.dispose);
                await container.read(settingsProvider.notifier).setLocale(language);
                final s = lookupAppLocalizations(Locale(language));
                final (page, target) = switch (screen) {
                  'connect' => (const ConnectScreen(), s.selectDemo),
                  'account' => (const AccountScreen(), s.closeAccount),
                  'workspace' => (const WorkspaceScreen(), s.logoutEverywhere),
                  'password' => (const PasswordScreen(baseUrl: 'https://learn.example'), s.passwordReset),
                  'access' => (AccessScreen(session: session), s.accessNext),
                  'privacy' => (const PrivacyScreen(), s.privacyPurpose('external_tts')),
                  'settings' => (const SettingsScreen(), s.disconnectServer),
                  'diagnostics' => (
                    const Scaffold(body: ScreenList(children: [DiagnosticControl()])),
                    s.diagnosticNotice,
                  ),
                  'controls' => (Scaffold(body: LearningControlsPanel(api: controls)), s.hiddenMore),
                  'library' => (const LibraryScreen(), s.reviewHistory),
                  'content' => (const ContentScreen(), s.contentAdd),
                  'content-create' => (const ContentScreen(), s.contentCreateAction),
                  'content-starter' => (const ContentScreen(), s.contentInstall),
                  'content-import' => (const ContentScreen(), s.contentImportPublish),
                  'content-agent' => (const ContentScreen(), s.contentAgentRecipe),
                  'content-deck' => (const ContentScreen(), s.contentStudy),
                  'content-edit-deck' => (const ContentScreen(), s.saveAction),
                  'editor' => (
                    CardEditorPage(repository: repo, deckId: 'deck', initial: repo.latest, canEdit: true),
                    s.saveAction,
                  ),
                  'reports' => (CardReportsPage(repository: repo, card: repo.latest, canEdit: true), s.contentCorrect),
                  'history' => (CardHistoryPage(repository: repo, card: repo.latest), s.communityVersion(1)),
                  'stats' => (const Scaffold(body: StatsAndStarredSheet()), s.starredLibraryTitle),
                  'explanation' => (Scaffold(body: DeepExplainDrawer(card: repo.latest)), s.explainAsk),
                  _ => (const FeedScreen(), s.settings),
                };
                await tester.pumpWidget(
                  UncontrolledProviderScope(
                    container: container,
                    child: _Host(page, brightness: brightness),
                  ),
                );
                await tester.pumpAndSettle();
                Future<void> open(String label) async {
                  final action = find.text(label);
                  await tester.scrollUntilVisible(
                    action,
                    120,
                    scrollable: find.byType(Scrollable).first,
                    maxScrolls: 80,
                  );
                  await tester.ensureVisible(action);
                  await tester.pumpAndSettle();
                  await tester.tap(action);
                  await tester.pumpAndSettle();
                }

                switch (screen) {
                  case 'content-create' || 'content-starter' || 'content-import' || 'content-agent':
                    await tester.ensureVisible(find.byKey(const ValueKey('add-deck')));
                    await tester.tap(find.byKey(const ValueKey('add-deck')));
                    await tester.pumpAndSettle();
                    final label = switch (screen) {
                      'content-create' => s.contentCreate,
                      'content-starter' => s.contentStarter,
                      'content-import' => s.contentImport,
                      _ => s.contentAgent,
                    };
                    await tester.ensureVisible(find.text(label));
                    await tester.pumpAndSettle();
                    await tester.tap(find.text(label));
                    await tester.pumpAndSettle();
                    if (screen == 'content-agent') {
                      await tester.ensureVisible(find.text(s.contentAgentSteps));
                      await tester.pumpAndSettle();
                      await tester.tap(find.text(s.contentAgentSteps));
                      await tester.pumpAndSettle();
                    }
                  case 'content-deck':
                    await open(repo.deck.title);
                  case 'content-edit-deck':
                    await open(repo.deck.title);
                    await tester.tap(find.byKey(const ValueKey('deck-menu')));
                    await tester.pumpAndSettle();
                    await tester.ensureVisible(find.text(s.contentEditDeck));
                    await tester.tap(find.text(s.contentEditDeck));
                    await tester.pumpAndSettle();
                }
                if (screen == 'reports') {
                  expect(find.textContaining(s.contentEvidenceMissing), findsOneWidget);
                  expect(find.text(s.contentCorrect), findsOneWidget);
                }
                if (screen == 'feed') {
                  await tester.tap(find.widgetWithText(NavigationTab, s.navProfile));
                  await tester.pumpAndSettle();
                }
                final targetFinder = screen == 'explanation'
                    ? find.byTooltip(target)
                    : screen == 'stats'
                    ? find.byWidgetPredicate((w) => w is Text && (w.data?.startsWith('$target (') ?? false))
                    : find.text(target);
                if (screen == 'content-agent') {
                  await Scrollable.ensureVisible(tester.element(targetFinder), alignment: 1);
                } else if (screen == 'feed') {
                  await tester.ensureVisible(targetFinder);
                } else if (screen == 'stats') {
                  await tester.scrollUntilVisible(
                    targetFinder,
                    120,
                    scrollable: find.byType(Scrollable).first,
                    maxScrolls: 80,
                  );
                } else if (screen == 'editor' || screen == 'content-create' || screen == 'content-edit-deck') {
                  for (var i = 0; i < 60; i++) {
                    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
                    await tester.pumpAndSettle();
                    if (targetFinder.evaluate().isNotEmpty && Focus.of(tester.element(targetFinder)).hasPrimaryFocus) {
                      break;
                    }
                  }
                  expect(Focus.of(tester.element(targetFinder)).hasPrimaryFocus, true);
                } else {
                  await tester.scrollUntilVisible(
                    targetFinder,
                    120,
                    scrollable: find.byType(Scrollable).first,
                    maxScrolls: 250,
                  );
                }
                if (screen != 'content-agent') await tester.ensureVisible(targetFinder);
                await tester.pumpAndSettle();
                if (screen == 'content-agent') {
                  expect(tester.getBottomRight(targetFinder).dy, lessThanOrEqualTo(size.height));
                  expect(tester.widget<EditableText>(targetFinder).controller.text, s.contentAgentRecipe);
                } else {
                  expect(targetFinder.hitTestable(), findsOneWidget);
                }
                if (screen == 'explanation') {
                  expect(tester.getSemantics(targetFinder).getSemanticsData().tooltip, target);
                } else if (screen == 'content-agent') {
                  expect(tester.getSemantics(targetFinder).getSemanticsData().attributedValue.string, target);
                } else {
                  expect(find.bySemanticsLabel(RegExp(RegExp.escape(target))), findsWidgets);
                }
                await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
                await expectLater(tester, meetsGuideline(textContrastGuideline));
                final controlTargets = find.ancestor(
                  of: targetFinder,
                  matching: find.byWidgetPredicate((w) => w is ButtonStyleButton || w is IconButton),
                );
                if (controlTargets.evaluate().isNotEmpty) {
                  expect(tester.getSize(controlTargets.first).height, greaterThanOrEqualTo(48));
                  expect(tester.getSize(controlTargets.first).width, greaterThanOrEqualTo(48));
                }
                expect(tester.takeException(), isNull);
                await tester.pumpWidget(const SizedBox.shrink());
              } finally {
                semantics.dispose();
              }
            },
          );
        }
      }
    }
  }

  testWidgets('connect in-flight and visible error follow locale without another request', (tester) async {
    final auth = _FailingAuth();
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(appearancePrefs),
        appearanceStoreProvider.overrideWithValue(testAppearanceStore(appearancePrefs)),
        sessionStoreProvider.overrideWithValue(MemorySessionStore()),
        clockProvider.overrideWithValue(FakeClock()),
        authRepositoryProvider.overrideWithValue(auth),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const _Host(ConnectScreen())));
    final action = container.read(connectControllerProvider.notifier).probe('https://learn.invalid');
    await container.read(settingsProvider.notifier).setLocale('en-US');
    auth.gate.complete();
    await action;
    await tester.pumpAndSettle();
    final s = lookupAppLocalizations(const Locale('en'));
    await tester.scrollUntilVisible(find.text(s.networkError), 150, scrollable: find.byType(Scrollable).first);
    expect(find.text(s.networkError), findsOneWidget);
    await container.read(settingsProvider.notifier).setLocale('zh');
    await tester.pumpAndSettle();
    expect(find.text(lookupAppLocalizations(const Locale('zh')).networkError), findsOneWidget);
    expect(auth.requests, 1);
    expect(container.read(connectControllerProvider).error, isA<NetworkException>());
    expect(find.textContaining('sentinel'), findsNothing);
  });

  testWidgets('password accepted result follows current locale before and after completion without resubmission', (
    tester,
  ) async {
    final release = Completer<void>();
    final requests = <bool>[];
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(appearancePrefs),
        appearanceStoreProvider.overrideWithValue(testAppearanceStore(appearancePrefs)),
        sessionStoreProvider.overrideWithValue(MemorySessionStore()),
        clockProvider.overrideWithValue(FakeClock()),
        apiFactoryProvider.overrideWithValue(
          (url, {accessToken, mode = ConnectionMode.selfHosted}) => FormApi(requests, release),
        ),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const _Host(PasswordScreen(baseUrl: 'https://learn.invalid')),
      ),
    );
    final button = find.byKey(const ValueKey('password-verify-send'));
    await tester.scrollUntilVisible(button, 160, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(button);
    Focus.of(tester.element(find.descendant(of: button, matching: find.byType(Text)).first)).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await container.read(settingsProvider.notifier).setLocale('en');
    release.complete();
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('password-notice')),
      -160,
      scrollable: find.byType(Scrollable).first,
      maxScrolls: 50,
    );
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('password-notice'))).data,
      lookupAppLocalizations(const Locale('en')).passwordAccepted,
    );
    await container.read(settingsProvider.notifier).setLocale('zh');
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('password-notice'))).data,
      lookupAppLocalizations(const Locale('zh')).passwordAccepted,
    );
    expect(requests, [false]);
  });

  for (final language in ['zh', 'en']) {
    testWidgets('account dialog $language: warning end, cancel and confirm at landscape 200%', (tester) async {
      _landscape(tester);
      final repository = FakeAccount()..status = 202;
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(appearancePrefs),
          appearanceStoreProvider.overrideWithValue(testAppearanceStore(appearancePrefs)),
          sessionStoreProvider.overrideWithValue(
            MemorySessionStore(
              session: Session(
                mode: ConnectionMode.selfHosted,
                baseUrl: 'https://learn.example',
                accessToken: 'synthetic-token',
                user: AuthResponse.fromJson(loadFixture('auth-response.json')).user,
                serverInfo: ServerInfo.fromJson({
                  ...loadFixture('server-info.json'),
                  'opaque_sessions': false,
                  'mode': 'multi_tenant',
                  'protocol_version': '2.5.0',
                }),
              ),
            ),
          ),
          clockProvider.overrideWithValue(FakeClock()),
          accountRepositoryProvider.overrideWithValue(repository),
          accountActionsProvider.overrideWithValue(
            AccountActions(repository: repository, clearLocal: () async {}, destination: FakeExport()),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(settingsProvider.notifier).setLocale(language);
      await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const _Host(AccountScreen())));
      await tester.pumpAndSettle();
      final erase = find.byKey(const ValueKey('erase-account'));
      await tester.ensureVisible(erase);
      await tester.pumpAndSettle();
      await tester.tap(erase);
      await tester.pumpAndSettle();
      await _readWarningEnd(tester, lookupAppLocalizations(Locale(language)).eraseWarning);
      final switched = language == 'zh' ? 'en' : 'zh';
      await container.read(settingsProvider.notifier).setLocale(switched);
      await tester.pumpAndSettle();
      final current = lookupAppLocalizations(Locale(switched));
      await _readWarningEnd(tester, current.eraseWarning);
      await _tapVisible(tester, find.byKey(const ValueKey('erase-cancel')));
      expect(find.byType(AlertDialog), findsNothing);
      expect(repository.deletions, 0);
      await _tapVisible(tester, erase);
      await _readWarningEnd(tester, current.eraseWarning);
      await _tapVisible(tester, find.byKey(const ValueKey('erase-confirm')));
      expect(find.text(current.erasePending), findsOneWidget);
      await container.read(settingsProvider.notifier).setLocale(language);
      await tester.pumpAndSettle();
      expect(find.text(lookupAppLocalizations(Locale(language)).erasePending), findsOneWidget);
      expect(repository.deletions, 1);
      expect(tester.takeException(), isNull);
    });
  }

  for (final language in ['zh', 'en']) {
    for (final viaStats in [false, true]) {
      testWidgets('feed explanation $language viaStats=$viaStats: keyboard ownership at landscape 200%', (
        tester,
      ) async {
        _landscape(tester);
        final clock = FakeClock();
        final feed = FakeFeedRepository([testPage(3)]);
        final container = ProviderContainer(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(appearancePrefs),
            appearanceStoreProvider.overrideWithValue(testAppearanceStore(appearancePrefs)),
            sessionStoreProvider.overrideWithValue(
              MemorySessionStore(
                session: Session(
                  mode: ConnectionMode.selfHosted,
                  baseUrl: 'https://learn.example',
                  serverInfo: ServerInfo.fromJson({...loadFixture('server-info.json'), 'protocol_version': '2.22.0'}),
                ),
              ),
            ),
            clockProvider.overrideWithValue(clock),
            schedulerProvider.overrideWithValue(ManualScheduler(clock)),
            feedRepositoryProvider.overrideWithValue(feed),
            byoAiSettingsProvider.overrideWith((ref) async => const ByoAiSettings()),
            serverAiConsentProvider.overrideWith((ref) async => true),
            feedbackRepositoryProvider.overrideWithValue(FakeFeedbackRepository()),
            feedbackQueueStoreProvider.overrideWithValue(MemoryFeedbackQueueStore()),
            assetRepositoryProvider.overrideWithValue(FakeAssetRepository()),
            audioPlayerFactoryProvider.overrideWithValue(() => FakePlayerFactory().call),
            studyAccessProvider.overrideWithValue(StudyAccess.confirmed),
            audioSessionProvider.overrideWithValue(SilentAudioSession()),
          ],
        );
        addTearDown(container.dispose);
        await container.read(settingsProvider.notifier).setLocale(language);
        final s = lookupAppLocalizations(Locale(language));
        await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const _Host(FeedScreen())));
        await tester.pumpAndSettle();
        final feedBounds = tester.getRect(find.byType(PageView));
        if (!viaStats) {
          await _tapVisible(tester, find.byTooltip(s.cardMoreActions));
          final hide = find.widgetWithText(ListTile, s.hideCard);
          await tester.scrollUntilVisible(
            hide,
            100,
            scrollable: find.descendant(of: find.byType(BottomSheet), matching: find.byType(Scrollable)),
          );
          await _tapVisible(tester, hide);
          for (final label in [s.suspendCard, s.buryCard]) {
            await tester.ensureVisible(find.text(label));
            await tester.pumpAndSettle();
            expect(find.text(label).hitTestable(), findsOneWidget);
          }
          await _tapVisible(tester, find.byType(CloseButton));
        }
        if (viaStats) {
          await _tapVisible(tester, find.byKey(const ValueKey('stats-starred-button')));
          await _tapVisible(
            tester,
            find.descendant(of: find.byType(StatsAndStarredSheet), matching: find.byTooltip(s.explainCard)).first,
          );
        } else {
          await _tapVisible(tester, find.byTooltip(s.cardMoreActions));
          final explain = find.widgetWithText(ListTile, s.keyPointsTitle);
          await tester.scrollUntilVisible(
            explain,
            100,
            scrollable: find.descendant(of: find.byType(BottomSheet), matching: find.byType(Scrollable)),
          );
          await _tapVisible(tester, explain);
        }
        expect(find.byType(DeepExplainDrawer), findsOneWidget);
        expect(feed.explainRequests, hasLength(1));
        tester.view.viewInsets = const FakeViewPadding(bottom: 180);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(tester.getRect(find.byType(PageView, skipOffstage: false)), feedBounds);
        final field = find.byKey(const ValueKey('explain-question-field'));
        await tester.ensureVisible(field);
        await tester.pumpAndSettle();
        await tester.enterText(field, 'Explain this example');
        final send = find.byKey(const ValueKey('explain-send-button'));
        await tester.ensureVisible(send);
        await tester.pumpAndSettle();
        for (final control in [field, send]) {
          final bounds = tester.getRect(control);
          expect(bounds.top, greaterThanOrEqualTo(0));
          expect(bounds.bottom, lessThanOrEqualTo(140));
        }
        await _tapVisible(tester, send);
        expect(feed.explainRequests, hasLength(2));
        expect(feed.explainRequests.last.question, 'Explain this example');
        expect(find.text('Explain this example'), findsOneWidget);
        final drawer = find.byType(DeepExplainDrawer);
        await _tapVisible(tester, find.descendant(of: drawer, matching: find.byType(CloseButton)));
        tester.view.resetViewInsets();
        await tester.pumpAndSettle();
        if (viaStats) {
          await _tapVisible(tester, find.byType(CloseButton));
        }
        expect(find.byType(DeepExplainDrawer), findsNothing);
        expect(find.byType(StatsAndStarredSheet), findsNothing);
        expect(tester.getRect(find.byType(PageView)), feedBounds);
        await _tapVisible(tester, find.byKey(const ValueKey('deck-filter-button')));
        await _tapVisible(tester, find.byKey(const ValueKey('deck-option-all')));
        expect(find.byKey(const ValueKey('deck-filter-button')).hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final language in ['zh', 'en']) {
    for (final command in ['leave', 'delete', 'close', 'revoke']) {
      testWidgets('modal sweep $command $language: warning and actions at landscape 200%', (tester) async {
        _landscape(tester);
        final clock = FakeClock();
        final repository = FakeLifecycleAccount();
        final session = command == 'revoke'
            ? opaque(clock)
            : Session(
                mode: ConnectionMode.selfHosted,
                baseUrl: 'https://learn.example',
                accessToken: 'synthetic-token',
                user: AuthResponse.fromJson(loadFixture('auth-response.json')).user,
                serverInfo: ServerInfo.fromJson({
                  ...loadFixture('server-info.json'),
                  'opaque_sessions': false,
                  'protocol_version': '2.10.0',
                  'mode': 'multi_tenant',
                }),
              );
        final container = ProviderContainer(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(appearancePrefs),
            appearanceStoreProvider.overrideWithValue(testAppearanceStore(appearancePrefs)),
            sessionStoreProvider.overrideWithValue(MemorySessionStore(session: session)),
            clockProvider.overrideWithValue(clock),
            accountRepositoryProvider.overrideWithValue(repository),
            accountActionsProvider.overrideWithValue(
              AccountActions(
                repository: repository,
                supportsLifecycle: true,
                clearLocal: () async {},
                destination: FakeExport(),
              ),
            ),
            apiFactoryProvider.overrideWithValue(
              (url, {accessToken, mode = ConnectionMode.selfHosted}) =>
                  AccessApi(SessionNetwork(), [], baseUrl: url, accessToken: accessToken, mode: mode),
            ),
          ],
        );
        addTearDown(container.dispose);
        await container.read(settingsProvider.notifier).setLocale(language);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: _Host(command == 'revoke' ? AccessScreen(session: session) : const AccountScreen()),
          ),
        );
        await tester.pumpAndSettle();
        final s = lookupAppLocalizations(Locale(language));
        final trigger = switch (command) {
          'revoke' => find.text(s.accessSignOut),
          'leave' => find.byKey(const ValueKey('leave-workspace')),
          'delete' => find.byKey(const ValueKey('delete-workspace')),
          _ => find.byKey(const ValueKey('close-account')),
        };
        await _tapVisible(tester, trigger);
        for (final locale in [language, language == 'zh' ? 'en' : 'zh']) {
          await container.read(settingsProvider.notifier).setLocale(locale);
          await tester.pumpAndSettle();
          final localized = lookupAppLocalizations(Locale(locale));
          final warning = command == 'revoke'
              ? localized.accessSignOutHint
              : switch (command) {
                  'leave' => localized.leaveWorkspaceWarning,
                  'delete' => localized.deleteWorkspaceWarning,
                  _ => localized.closeAccountWarning,
                };
          await _readWarningEnd(tester, warning);
          final confirm = find.descendant(of: find.byType(AlertDialog), matching: find.byType(FilledButton));
          expect(confirm.hitTestable(), findsOneWidget);
        }
        final cancel = find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextButton));
        await _tapVisible(tester, cancel);
        expect(find.byType(AlertDialog), findsNothing);
        expect(repository.commands, isEmpty);
        expect(repository.deletions, 0);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('page transitions retain the platform builder and suppress motion when requested', (tester) async {
    final route = MaterialPageRoute<void>(builder: (_) => const SizedBox.shrink());
    addTearDown(route.dispose);
    const destination = Text('Destination');
    const transitions = AccessiblePageTransitionsBuilder(FadeUpwardsPageTransitionsBuilder());
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    for (final (disable, nativeReduce) in [(false, false), (true, false), (false, true)]) {
      tester.platformDispatcher.accessibilityFeaturesTestValue = FakeAccessibilityFeatures(reduceMotion: nativeReduce);
      Widget? rendered;
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: disable),
            child: Builder(
              builder: (context) {
                rendered = transitions.buildTransitions(
                  route,
                  context,
                  const AlwaysStoppedAnimation(0.5),
                  const AlwaysStoppedAnimation(0),
                  destination,
                );
                return rendered!;
              },
            ),
          ),
        ),
      );
      expect(identical(rendered, destination), disable || nativeReduce);
    }
  });

  testWidgets('recovery controls remain reachable at 200% above a keyboard inset in both languages', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.view.viewInsets = const FakeViewPadding(bottom: 180);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    final semantics = tester.ensureSemantics();
    try {
      for (final locale in ['zh', 'en']) {
        final container = ProviderContainer(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(appearancePrefs),
            appearanceStoreProvider.overrideWithValue(testAppearanceStore(appearancePrefs)),
            sessionStoreProvider.overrideWithValue(MemorySessionStore()),
            clockProvider.overrideWithValue(FakeClock()),
          ],
        );
        addTearDown(container.dispose);
        await container.read(settingsProvider.notifier).setLocale(locale);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const _Host(PasswordScreen(baseUrl: 'https://learn.invalid')),
          ),
        );
        await tester.pumpAndSettle();
        final field = find.byKey(const ValueKey('password-new'));
        await tester.ensureVisible(field);
        await tester.pumpAndSettle();
        await tester.enterText(field, 'synthetic-retained-input');
        await tester.pumpAndSettle();
        // 先经过密码框里的「显示密码」。
        for (var i = 0; i < 2; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pumpAndSettle();
        }
        final reset = find.byKey(const ValueKey('password-reset-confirm'));
        expect(Focus.of(tester.element(find.descendant(of: reset, matching: find.byType(Text)))).hasPrimaryFocus, true);
        await tester.ensureVisible(reset);
        await tester.pumpAndSettle();
        expect(
          reset.hitTestable(),
          findsOneWidget,
          reason:
              '$locale reset rect: ${tester.getRect(reset)}; body: ${tester.getRect(find.byType(ScreenList))}; inset: ${MediaQuery.of(tester.element(find.byType(PasswordScreen))).viewInsets.bottom}',
        );
        expect(tester.getBottomRight(reset).dy, lessThanOrEqualTo(568 - 180));
        expect(tester.widget<FilledButton>(reset).onPressed, isNotNull);
        expect(find.bySemanticsLabel(lookupAppLocalizations(Locale(locale)).passwordReset), findsOneWidget);
        expect(tester.widget<TextField>(field).controller!.text, 'synthetic-retained-input');
        if (locale == 'en') {
          final scroll = Scrollable.of(tester.element(reset)).position;
          expect(scroll.maxScrollExtent, greaterThan(0));
          scroll.jumpTo(0);
          Focus.of(tester.element(find.descendant(of: reset, matching: find.byType(Text)))).requestFocus();
          await tester.pumpAndSettle();
          await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
          await tester.pumpAndSettle();
          expect(scroll.pixels, greaterThan(0));
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      }
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('startup failure changes language and retries through a labelled keyboard action', (tester) async {
    var retries = 0;
    await tester.pumpWidget(StartupFailureApp(onRetry: () => retries++));
    await tester.pumpAndSettle();
    final before = tester.widget<Text>(find.byType(Text).first).data;
    final language = find.byType(InterfaceLanguageTile);
    await tester.tap(language);
    await tester.pumpAndSettle();
    final english = lookupAppLocalizations(const Locale('en'));
    final next = before == english.startupUnavailable ? english.localeZh : english.localeEn;
    await tester.tap(find.widgetWithText(ListTile, next));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.byType(Text).first).data, isNot(before));
    final retry = find.byType(TextButton).first;
    Focus.of(tester.element(find.descendant(of: retry, matching: find.byType(Text)).first)).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(retries, 1);
    expect(tester.takeException(), isNull);
  });
}
