@Tags(['integration'])
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/app.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/domain/ports/audio_session.dart';
import 'package:memoswish/presentation/appearance/appearance_controller.dart';
import 'package:memoswish/presentation/diagnostics/diagnostic_controller.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/layout/main_navigation.dart';
import 'package:memoswish/presentation/providers.dart';
import 'package:memoswish/presentation/settings/settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test/support/appearance.dart';
import '../test/support/fakes.dart';
import '../test/support/isolated_learning_daemon.dart';
import '../test/support/legacy_environment.dart';
import '../test/support/provider_lifecycle.dart';

class RealNetwork extends HttpOverrides {}

Dio realDio() => MemoswishApi.createDio()
  ..httpClientAdapter = IOHttpClientAdapter(
    createHttpClient: () => HttpOverrides.runWithHttpOverrides(HttpClient.new, RealNetwork()),
  );
MemoswishApi realApi(String url, {String? accessToken, ConnectionMode mode = ConnectionMode.selfHosted}) =>
    MemoswishApi(baseUrl: url, accessToken: accessToken, mode: mode, dio: realDio(), assetDio: realDio());
Future<void> until(WidgetTester tester, bool Function() done) async {
  for (var i = 0; i < 1000 && !done(); i++) {
    await tester.pump(const Duration(milliseconds: 10));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 1)));
  }
  expect(done(), true, reason: 'Expected production composition transition');
}

final testZh = lookupAppLocalizations(const Locale('zh'));

void main() {
  rejectLegacyEnvironment(Platform.environment);
  late SharedPreferences appearancePrefs;
  late MemoswishApi api;
  late Session session;
  late FeedPage page;

  setUp(() async {
    appearancePrefs = await resetTestPreferences();
    final url = await startIsolatedLearningDaemon(
      extraConfig: '''
[privacy]
notice_version = "notice-v1"
terms_version = "terms-v1"
privacy_url = "https://operator.example/privacy"
terms_url = "https://operator.example/terms"
allowed_regions = ["example-region"]
[privacy.purpose_versions]
diagnostics = "diagnostics-v1"
''',
    );
    api = realApi(url);
    addTearDown(api.close);
    for (final (kind, version, value) in [
      ('notice', 'notice-v1', ''),
      ('terms', 'terms-v1', ''),
      ('age', 'notice-v1', 'example-region'),
    ]) {
      final state = await api.privacyState();
      await api.updatePrivacy(
        PrivacyUpdate(expectedRevision: state.revision, kind: kind, version: version, decision: true, value: value),
      );
    }
    session = Session(mode: ConnectionMode.selfHosted, baseUrl: url, serverInfo: await api.serverInfo());
    page = await issueFixtureCard(api);
  });

  Future<void> exercise(WidgetTester tester, {required bool lateGrant}) async {
    Completer<void>? grantReadGate, grantReadReached;
    var withdrawals = 0;
    MemoswishApi fixtureApi(String url, {String? accessToken, ConnectionMode mode = ConnectionMode.selfHosted}) {
      final dio = realDio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              final data = options.data;
              if (options.method == 'POST' &&
                  options.path.endsWith('/v1/privacy/state') &&
                  data is Map<String, Object?> &&
                  data['kind'] == 'diagnostics' &&
                  data['decision'] == false) {
                withdrawals++;
              }
              handler.next(options);
            },
            onResponse: (response, handler) async {
              final gate = grantReadGate;
              if (gate != null &&
                  response.requestOptions.method == 'GET' &&
                  response.requestOptions.path.endsWith('/v1/privacy/state')) {
                if (!grantReadReached!.isCompleted) grantReadReached!.complete();
                await gate.future;
              }
              handler.next(response);
            },
          ),
        );
      return MemoswishApi(baseUrl: url, accessToken: accessToken, mode: mode, dio: dio, assetDio: realDio());
    }

    addTearDown(() {
      if (grantReadGate != null && !grantReadGate!.isCompleted) grantReadGate!.complete();
    });
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(appearancePrefs),
        appearanceStoreProvider.overrideWithValue(testAppearanceStore(appearancePrefs)),
        sessionStoreProvider.overrideWithValue(MemorySessionStore(session: session)),
        apiFactoryProvider.overrideWithValue(fixtureApi),
        feedRepositoryProvider.overrideWithValue(FakeFeedRepository([page])),
        feedbackRepositoryProvider.overrideWithValue(FakeFeedbackRepository()),
        assetRepositoryProvider.overrideWithValue(FakeAssetRepository()),
        audioPlayerFactoryProvider.overrideWithValue(() => FakePlayerFactory().call),
        audioSessionProvider.overrideWithValue(SilentAudioSession()),
        feedbackQueueStoreProvider.overrideWithValue(MemoryFeedbackQueueStore()),
      ],
    );
    var containerClosed = false;
    addTearDown(() {
      if (!containerClosed) container.dispose();
    });
    await tester.runAsync(() async {
      final ready = Completer<void>();
      final subscription = container.listen(diagnosticControllerProvider, (_, next) {
        if (!next.loading && !ready.isCompleted) ready.complete();
      }, fireImmediately: true);
      await ready.future.timeout(const Duration(seconds: 10));
      subscription.close();
    });
    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const MemoswishApp()));
    await until(
      tester,
      () => !container.read(diagnosticControllerProvider).loading && !container.read(sessionBusyProvider),
    );
    expect(container.read(diagnosticControllerProvider).granted, false);
    await tester.runAsync(() async {
      FlutterError.onError!(FlutterErrorDetails(exception: StateError('secret-before-consent')));
    });
    expect(tester.takeException(), isA<StateError>());
    await tester.runAsync(() async {
      expect((await api.exportAccountData())['diagnostic_reports'], isEmpty);
    });
    final profile = find.widgetWithText(NavigationTab, testZh.navProfile);
    await until(tester, () => profile.hitTestable().evaluate().isNotEmpty);
    await tester.tap(profile);
    await tester.pumpAndSettle();
    final settings = find.text(testZh.settings);
    await tester.ensureVisible(settings);
    await tester.tap(settings.hitTestable());
    await tester.pumpAndSettle();
    final screen = find.byType(SettingsScreen);
    expect(screen, findsOneWidget);
    expect(find.descendant(of: screen, matching: find.text(testZh.settingsMore)), findsOneWidget);
    final control = find.byKey(const ValueKey('diagnostic-consent'));
    expect(control, findsNothing);
    final advanced = find.text(testZh.settingsAdvanced);
    await tester.ensureVisible(advanced);
    await tester.tap(advanced.hitTestable());
    await tester.pumpAndSettle();
    await tester.ensureVisible(control);
    expect(control.hitTestable(), findsOneWidget);
    final toggle = find.descendant(of: control, matching: find.byType(SwitchListTile));
    if (lateGrant) {
      // 屏障在真实异步区创建，确保服务端响应可在不绘帧时完成。
      await tester.runAsync(() async {
        grantReadGate = Completer<void>();
        grantReadReached = Completer<void>();
      });
    }
    await tester.runAsync(() => tester.tap(control));
    if (lateGrant) {
      await tester.runAsync(() => grantReadReached!.future.timeout(const Duration(seconds: 10)));
      await tester.pump();
      expect(tester.widget<SwitchListTile>(toggle).onChanged, isNull);
      await tester.runAsync(() async {
        final ready = Completer<void>();
        final subscription = container.listen(diagnosticControllerProvider, (_, next) {
          if (next.granted && !next.loading && !ready.isCompleted) ready.complete();
        }, fireImmediately: true);
        try {
          grantReadGate!.complete();
          grantReadGate = null;
          await ready.future.timeout(const Duration(seconds: 10));
        } finally {
          subscription.close();
        }
      });
    }
    await until(
      tester,
      () =>
          container.read(diagnosticControllerProvider).granted && !container.read(diagnosticControllerProvider).loading,
    );
    await tester.runAsync(() async {
      FlutterError.onError!(
        FlutterErrorDetails(
          exception: StateError('secret@example.invalid https://u:password@host/path?token=秘密'),
          stack: StackTrace.current,
        ),
      );
    });
    expect(tester.takeException(), isA<StateError>());
    await tester.runAsync(() async {
      for (var i = 0; i < 100; i++) {
        final exported = await api.exportAccountData();
        final rows = exported['diagnostic_reports'] as List;
        if (rows.isNotEmpty) {
          expect(rows, hasLength(1));
          expect(jsonEncode(rows), isNot(contains('secret')));
          return;
        }
      }
      fail('Sanitized production hook did not reach SQL inbox');
    });
    if (lateGrant) {
      // provider 已就绪，但上一帧仍禁用；旧测试的点击不会发出撤回请求。
      expect(container.read(diagnosticControllerProvider).granted, true);
      expect(container.read(diagnosticControllerProvider).loading, false);
      expect(tester.widget<SwitchListTile>(toggle).value, false);
      expect(tester.widget<SwitchListTile>(toggle).onChanged, isNull);
      await tester.runAsync(() => tester.tap(control));
      expect(withdrawals, 0);
      expect(container.read(diagnosticControllerProvider).granted, true);
      expect(container.read(diagnosticControllerProvider).loading, false);
    }
    // 交互前刷新当前控件；provider 状态不等于已经绘制的 UI 状态。
    await tester.pump();
    expect(tester.widget<SwitchListTile>(toggle).value, true);
    expect(tester.widget<SwitchListTile>(toggle).onChanged, isNotNull);
    await tester.tap(control);
    expect(container.read(diagnosticControllerProvider).granted, true);
    expect(container.read(diagnosticControllerProvider).loading, true);
    await tester.pump();
    expect(tester.widget<SwitchListTile>(toggle).onChanged, isNull);
    await until(
      tester,
      () =>
          !container.read(diagnosticControllerProvider).granted &&
          !container.read(diagnosticControllerProvider).loading,
    );
    expect(withdrawals, 1);
    await tester.runAsync(() async {
      expect((await api.exportAccountData())['diagnostic_reports'], isEmpty);
    });
    await tester.runAsync(() async {
      FlutterError.onError!(FlutterErrorDetails(exception: StateError('secret-after-withdrawal')));
    });
    expect(tester.takeException(), isA<StateError>());
    final switching = container
        .read(sessionProvider.notifier)
        .connect(Session(mode: ConnectionMode.demo, baseUrl: '', serverInfo: session.serverInfo));
    await until(
      tester,
      () => !container.read(sessionBusyProvider) && container.read(sessionProvider)?.mode == ConnectionMode.demo,
    );
    await switching;
    await tester.pump();
    expect(container.read(diagnosticControllerProvider).granted, false);
    await tester.pumpWidget(const SizedBox.shrink());
    var disposed = false;
    final disposal = disposeSessionContainer(container).whenComplete(() => disposed = true);
    containerClosed = true;
    await until(tester, () => disposed);
    await disposal;
  }

  for (final lateGrant in [false, true]) {
    testWidgets(
      'production App with real Rust HTTP: deny, grant, sanitized hook, withdrawal and switch (late grant: $lateGrant)',
      (tester) => exercise(tester, lateGrant: lateGrant),
      timeout: const Timeout(Duration(seconds: 60)),
    );
  }
}
