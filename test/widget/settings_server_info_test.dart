import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/app.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/domain/ports/audio_session.dart';
import 'package:memoswish/presentation/appearance/appearance_controller.dart';
import 'package:memoswish/presentation/feed/feed_screen.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/l10n/localization.dart';
import 'package:memoswish/presentation/privacy/privacy_controller.dart';
import 'package:memoswish/presentation/providers.dart';
import 'package:memoswish/presentation/settings/advanced_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/appearance.dart';
import '../support/fakes.dart';

class _ServerInfoApi extends MemoswishApi {
  _ServerInfoApi(String url, this.read) : super(baseUrl: url);
  final Future<ServerInfo> Function() read;

  @override
  Future<ServerInfo> serverInfo() => read();
}

void main() {
  testWidgets('About refreshes on connection and resume and dates the saved version after an offline restart', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final clock = FakeClock();
    ServerInfo info(String protocol) => ServerInfo.fromJson({
      ...loadFixture('server-info.json'),
      'version': testSettingsServerVersion,
      'protocol_version': protocol,
    });
    final stored = Session(mode: ConnectionMode.selfHosted, baseUrl: 'https://example.com', serverInfo: info('2.24.0'));
    final store = MemorySessionStore(settings: const AppSettings(locale: 'en'));
    final requests = <(String, String?)>[];
    var protocol = '2.26.0';
    var offline = false;
    final s = lookupAppLocalizations(const Locale('en'));

    Future<ProviderContainer> start() async {
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          appearanceStoreProvider.overrideWithValue(testAppearanceStore(prefs)),
          sessionStoreProvider.overrideWithValue(store),
          apiFactoryProvider.overrideWithValue(
            (url, {accessToken, mode = ConnectionMode.selfHosted}) => _ServerInfoApi(url, () async {
              requests.add((url, accessToken));
              if (offline) throw const NetworkException('Network unavailable');
              return info(protocol);
            }),
          ),
          studyAccessProvider.overrideWithValue(StudyAccess.confirmed),
          clockProvider.overrideWithValue(clock),
          schedulerProvider.overrideWithValue(ManualScheduler(clock)),
          feedRepositoryProvider.overrideWithValue(FakeFeedRepository([testPage(2)])),
          feedbackRepositoryProvider.overrideWithValue(FakeFeedbackRepository()),
          feedbackQueueStoreProvider.overrideWithValue(MemoryFeedbackQueueStore()),
          assetRepositoryProvider.overrideWithValue(FakeAssetRepository()),
          audioPlayerFactoryProvider.overrideWithValue(() => FakePlayerFactory().call),
          audioSessionProvider.overrideWithValue(SilentAudioSession()),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const MemoswishApp()));
      await tester.pumpAndSettle();
      return container;
    }

    Future<void> showAbout() async {
      final navigator = Navigator.of(tester.element(find.byType(FeedScreen)));
      unawaited(navigator.push(MaterialPageRoute<void>(builder: (_) => const AdvancedScreen())));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('server-info')));
      await tester.pumpAndSettle();
    }

    final container = await start();
    expect(requests, isEmpty);
    await container.read(sessionProvider.notifier).connect(stored);
    await tester.pumpAndSettle();
    expect(container.read(sessionProvider), same(stored));
    expect(requests, [(stored.baseUrl, null)]);
    final study = tester.state(find.byType(FeedScreen));
    await showAbout();
    expect(find.textContaining(testSettingsServerVersion), findsOneWidget);
    expect(find.textContaining(s.serverProtocol('2.26.0')), findsOneWidget);

    Future<void> resume() async {
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pumpAndSettle();
    }

    clock.advance(const Duration(minutes: 30));
    protocol = '2.27.0';
    await resume();
    expect(requests, hasLength(2));
    expect(find.textContaining(s.serverProtocol('2.27.0')), findsOneWidget);
    expect(container.read(sessionProvider), same(stored));
    expect(tester.state(find.byType(FeedScreen, skipOffstage: false)), same(study));
    final context = tester.element(find.byType(AdvancedScreen));
    final updated = s.serverInfoLastRefreshed(localizedDateTime(context, clock.nowUtc()));
    offline = true;
    clock.advance(const Duration(minutes: 30));
    await resume();
    expect(requests, hasLength(3));
    expect(find.textContaining(s.serverProtocol('2.27.0')), findsOneWidget);
    expect(find.textContaining(updated), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await start();
    await showAbout();
    expect(requests, List.filled(4, (stored.baseUrl, null)));
    expect(find.textContaining(s.serverProtocol('2.27.0')), findsOneWidget);
    expect(find.textContaining(updated), findsOneWidget);

    final other = Session(
      mode: ConnectionMode.selfHosted,
      baseUrl: 'https://other.example.com',
      serverInfo: info('2.25.0'),
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    store.session = other;
    await start();
    await showAbout();
    expect(requests.last, (other.baseUrl, null));
    expect(find.textContaining(s.serverProtocol('2.25.0')), findsOneWidget);
    expect(find.textContaining(s.serverInfoRefreshUnknown), findsOneWidget);
    expect(find.textContaining(s.serverProtocol('2.27.0')), findsNothing);
  });
}
