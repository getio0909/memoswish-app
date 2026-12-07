import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/config.dart';
import 'package:memoswish/core/edition.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/domain/ports/audio_session.dart';
import 'package:memoswish/presentation/appearance/appearance_controller.dart';
import 'package:memoswish/presentation/connect/connect_controller.dart';
import 'package:memoswish/presentation/connect/connect_screen.dart';
import 'package:memoswish/presentation/feed/feed_screen.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/providers.dart';
import 'package:memoswish/presentation/settings/settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/appearance.dart';
import '../support/fakes.dart';

class _LocalPolicyApi extends MemoswishApi {
  _LocalPolicyApi(String url) : super(baseUrl: url);
  @override
  Future<ServerInfo> serverInfo() async => ServerInfo.fromJson(loadFixture('server-info.json'));
  @override
  Future<PrivacyPolicy> privacyPolicy() async => const PrivacyPolicy();
  @override
  Future<PrivacyState> privacyState() async => const PrivacyState();
}

void main() {
  late SharedPreferences appearancePrefs;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    appearancePrefs = await SharedPreferences.getInstance();
  });
  test('release server defaults require explicit selection and preserve override and remembered precedence', () {
    for (final android in [false, true]) {
      for (final development in [false, true]) {
        String url({String? saved, String override = ''}) =>
            defaultServerUrl(lastUsed: saved, isAndroid: android, development: development, override: override);
        expect(url(override: 'https://packaged.example', saved: 'https://saved.example'), 'https://packaged.example');
        expect(url(saved: 'https://saved.example'), 'https://saved.example');
        expect(
          url(),
          development ? (android ? AppConfig.androidEmulatorServerUrl : AppConfig.defaultDevServerUrl) : '',
        );
      }
    }
  });

  for (final locale in ['zh', 'en']) {
    for (final edition in [EditionConfiguration.community, EditionConfiguration.commercial]) {
      testWidgets('${edition.name} connection capabilities in $locale', (tester) async {
        final c = ProviderContainer(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(appearancePrefs),
            appearanceStoreProvider.overrideWithValue(testAppearanceStore(appearancePrefs)),
            sessionStoreProvider.overrideWithValue(MemorySessionStore()),
            editionProvider.overrideWithValue(edition),
            officialCloudUrlProvider.overrideWithValue('https://configured.example'),
            apiFactoryProvider.overrideWithValue((url, {accessToken, mode = ConnectionMode.selfHosted}) {
              throw StateError('Unsupported cloud must never discover or submit');
            }),
          ],
        );
        addTearDown(c.dispose);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: c,
            child: MaterialApp(
              locale: Locale(locale),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: const ConnectScreen(),
            ),
          ),
        );
        final s = lookupAppLocalizations(Locale(locale));
        expect(find.text(s.modeCloud), edition.officialCloud ? findsOneWidget : findsNothing);
        if (!edition.officialCloud) {
          final controller = c.read(connectControllerProvider.notifier);
          controller.setMode(ConnectionMode.cloud);
          await controller.discoverCloud();
          await controller.login('user', 'synthetic-password');
          await controller.register(email: 'user', password: 'synthetic-password', displayName: 'user');
          expect(c.read(connectControllerProvider).mode, ConnectionMode.selfHosted);
          expect(c.read(connectControllerProvider).error, ConnectIssue.cloudUnavailable);
          expect(c.read(sessionProvider), isNull);
        }
      });
    }
  }

  for (final configured in [false, true]) {
    testWidgets('commercial cloud discovery retains configured=$configured behavior', (tester) async {
      final api = _LocalPolicyApi('https://configured.example');
      final c = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(appearancePrefs),
          appearanceStoreProvider.overrideWithValue(testAppearanceStore(appearancePrefs)),
          sessionStoreProvider.overrideWithValue(MemorySessionStore()),
          editionProvider.overrideWithValue(EditionConfiguration.commercial),
          officialCloudUrlProvider.overrideWithValue(configured ? 'https://configured.example' : ''),
          apiFactoryProvider.overrideWithValue((url, {accessToken, mode = ConnectionMode.selfHosted}) => api),
        ],
      );
      addTearDown(c.dispose);
      addTearDown(api.close);
      final controller = c.read(connectControllerProvider.notifier);
      controller.setMode(ConnectionMode.cloud);
      await controller.discoverCloud();
      final state = c.read(connectControllerProvider);
      expect(state.mode, ConnectionMode.cloud);
      expect(state.policyReady, configured);
      expect(state.error, configured ? null : ConnectIssue.cloudUnavailable);
      expect(state.pendingBaseUrl, configured ? 'https://configured.example' : null);
    });
  }

  testWidgets('release HUD policy hides both navigation entries and a persisted-enabled overlay', (tester) async {
    final clock = FakeClock();
    final store = MemorySessionStore(
      session: Session(
        mode: ConnectionMode.selfHosted,
        baseUrl: 'https://unused.example',
        serverInfo: ServerInfo.fromJson(loadFixture('server-info.json')),
      ),
    );
    await store.saveSettings(const AppSettings(showDebugHud: true));
    final c = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(appearancePrefs),
        appearanceStoreProvider.overrideWithValue(testAppearanceStore(appearancePrefs)),
        sessionStoreProvider.overrideWithValue(store),
        apiFactoryProvider.overrideWithValue(
          (url, {accessToken, mode = ConnectionMode.selfHosted}) => _LocalPolicyApi(url),
        ),
        clockProvider.overrideWithValue(clock),
        schedulerProvider.overrideWithValue(ManualScheduler(clock)),
        debugHudAvailableProvider.overrideWithValue(false),
        feedRepositoryProvider.overrideWithValue(FakeFeedRepository([testPage(2)])),
        feedbackRepositoryProvider.overrideWithValue(FakeFeedbackRepository()),
        feedbackQueueStoreProvider.overrideWithValue(MemoryFeedbackQueueStore()),
        assetRepositoryProvider.overrideWithValue(FakeAssetRepository()),
        audioPlayerFactoryProvider.overrideWithValue(() => FakePlayerFactory().call),
        audioSessionProvider.overrideWithValue(SilentAudioSession()),
      ],
    );
    addTearDown(c.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: const MaterialApp(home: FeedScreen()),
      ),
    );
    await tester.pumpAndSettle();
    final s = lookupAppLocalizations(const Locale('zh'));
    expect(find.byKey(const ValueKey('debug-hud-button')), findsNothing);
    expect(find.textContaining('PCM'), findsNothing);
    await tester.tap(find.widgetWithText(NavigationDestination, s.navProfile));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('debug-hud-button')), findsNothing);
    await tester.tap(find.text(s.settings));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.text(s.debugHud), findsNothing);
    expect(c.read(settingsProvider).showDebugHud, isTrue);
    final retiring = c.read(sessionResourcesProvider).retire();
    await tester.pumpWidget(const SizedBox.shrink());
    var retired = false;
    unawaited(retiring.then((_) => retired = true));
    while (!retired) {
      await tester.pump(const Duration(milliseconds: 10));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    }
  });
}
