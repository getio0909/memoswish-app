import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/domain/ports/audio_session.dart';
import 'package:memoswish/presentation/appearance/appearance_controller.dart';
import 'package:memoswish/presentation/feed/feed_screen.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/layout/main_navigation.dart';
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
    await tester.tap(find.widgetWithText(NavigationTab, s.navProfile));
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
