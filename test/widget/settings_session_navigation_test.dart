import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/app.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/domain/ports/audio_session.dart';
import 'package:memoswish/presentation/account/workspace_screen.dart';
import 'package:memoswish/presentation/appearance/appearance_controller.dart';
import 'package:memoswish/presentation/connect/connect_controller.dart';
import 'package:memoswish/presentation/connect/connect_screen.dart';
import 'package:memoswish/presentation/feed/feed_screen.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/l10n/localization.dart';
import 'package:memoswish/presentation/layout/main_navigation.dart';
import 'package:memoswish/presentation/providers.dart';
import 'package:memoswish/presentation/settings/settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/appearance.dart';
import '../support/fakes.dart';
import '../support/session_fakes.dart';

final testZh = lookupAppLocalizations(const Locale('zh'));
String testError(Object error) => localizedError(lookupAppLocalizations(const Locale('zh')), error);

void main() {
  late SharedPreferences appearancePrefs;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    appearancePrefs = await SharedPreferences.getInstance();
  });
  for (final app in [false, true]) {
    for (final action in ['workspace', 'logout', 'offline', 'switch']) {
      testWidgets('Feed Settings $action reaches RootGate; app navigation=$app', (tester) async {
        final clock = FakeClock();
        final network = SessionNetwork();
        if (action == 'offline') network.revocationError = const NetworkException('Offline');
        final original = opaque(clock, workspace: true);
        const publicUrl = 'https://example.com/memoswish';
        const customUrl = 'https://example.com/private';
        final startUrl = app ? publicUrl : customUrl;
        final store = NavigationSessionStore(
          session: action == 'switch'
              ? Session(
                  mode: ConnectionMode.selfHosted,
                  baseUrl: startUrl,
                  serverInfo: original.serverInfo,
                  accountCredentials: original.accountCredentials,
                  workspaceCredentials: original.workspaceCredentials,
                )
              : original,
        );
        await store.saveLastServerUrl(customUrl);
        final players = FakePlayerFactory();
        var privateActivations = 0;
        final container = ProviderContainer(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(appearancePrefs),
            appearanceStoreProvider.overrideWithValue(testAppearanceStore(appearancePrefs)),
            sessionStoreProvider.overrideWithValue(store),
            if (action == 'switch') publicServerUrlProvider.overrideWithValue(publicUrl),
            clockProvider.overrideWithValue(clock),
            schedulerProvider.overrideWithValue(ManualScheduler(clock)),
            apiFactoryProvider.overrideWithValue(
              (url, {accessToken, mode = ConnectionMode.selfHosted}) =>
                  SessionApi(network, baseUrl: url, accessToken: accessToken, mode: mode),
            ),
            feedRepositoryProvider.overrideWith((ref) {
              expect(ref.watch(accountScopeProvider), isNotNull);
              privateActivations++;
              return FakeFeedRepository([FeedPage.fromJson(loadFixture('feed-page.json'))]);
            }),
            feedbackRepositoryProvider.overrideWithValue(FakeFeedbackRepository()),
            feedbackQueueStoreProvider.overrideWith((ref) {
              expect(ref.watch(accountScopeProvider), isNotNull);
              return MemoryFeedbackQueueStore();
            }),
            assetRepositoryProvider.overrideWithValue(FakeAssetRepository()),
            audioPlayerFactoryProvider.overrideWithValue(() => players.call),
            audioSessionProvider.overrideWithValue(SilentAudioSession()),
          ],
        );
        addTearDown(container.dispose);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: app ? const MemoswishApp() : const MaterialApp(home: RootGate()),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(FeedScreen), findsOneWidget);
        await tester.tap(find.widgetWithText(NavigationTab, testZh.navProfile));
        await tester.pumpAndSettle();
        await tester.tap(find.text(testZh.settings));
        await tester.pumpAndSettle();
        expect(find.byType(SettingsScreen), findsOneWidget);
        final activationsBefore = privateActivations;
        final entry = find.byKey(ValueKey(action == 'switch' ? 'advanced-settings' : 'manage-account'));
        await tester.ensureVisible(entry);
        await tester.pumpAndSettle();
        await tester.tap(entry);
        await tester.pumpAndSettle();
        if (action == 'switch') {
          expect(find.textContaining(startUrl), findsOneWidget);
          expect(find.text(testZh.publicServer(testZh.appName)), app ? findsOneWidget : findsNothing);
        }
        final target = find.byKey(
          ValueKey(switch (action) {
            'workspace' => 'choose-workspace',
            'switch' => 'switch-server',
            _ => 'logout-everywhere',
          }),
        );
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        if (action != 'workspace') {
          await tester.pumpAndSettle();
          await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.byType(FilledButton)));
        }
        // 持续驱动卸载和异步流关闭，以实际写入完成为边界而非动画帧数。
        while (!store.transitioned.isCompleted) {
          await tester.pump();
          await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        }
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byType(SettingsScreen), findsNothing);
        expect(container.read(accountScopeProvider), isNull);
        expect(privateActivations, activationsBefore);
        if (action == 'workspace') {
          expect(find.byType(WorkspaceScreen), findsOneWidget);
          expect(container.read(sessionProvider)!.isAccountOnly, true);
          expect(network.revocations, isEmpty);
        } else {
          expect(find.byType(ConnectScreen), findsOneWidget);
          expect(store.session, isNull);
          expect(network.revocations, [('Bearer access-root-a', action != 'switch')]);
          if (action == 'switch') {
            await tester.tap(find.text(app ? testZh.useOwnServer : testZh.usePublicServer(testZh.appName)));
            await tester.pumpAndSettle();
            if (app) {
              expect(
                tester.widget<TextField>(find.byKey(const ValueKey('server-url-field'))).controller!.text,
                customUrl,
              );
              await tester.tap(find.byKey(const ValueKey('connect-button')));
              await tester.pumpAndSettle();
            }
            final state = container.read(connectControllerProvider);
            expect(state.pendingBaseUrl, app ? customUrl : publicUrl);
            expect(state.policyReady, isTrue);
            expect(store.session, isNull);
            await tester.enterText(find.byKey(const ValueKey('email-field')), 'learner@example.com');
            await tester.enterText(find.byKey(const ValueKey('password-field')), 'synthetic-password');
            final submit = find.byKey(const ValueKey('auth-submit-button'));
            await tester.ensureVisible(submit);
            await tester.tap(submit);
            await tester.pumpAndSettle();
            expect(network.logins, 1);
            expect(store.session?.baseUrl, app ? customUrl : publicUrl);
            expect(store.session?.isAccountOnly, isTrue);
            expect(store.session?.accessToken, 'access-login');
            expect(container.read(accountScopeProvider), isNull);
          }
          if (action == 'offline') {
            expect(container.read(sessionNoticeProvider), isA<SessionRevocationException>());
            expect(
              find.text(testError(const SessionRevocationException('Remote revocation unconfirmed'))),
              findsOneWidget,
            );
          }
        }
        await tester.pumpWidget(const SizedBox.shrink());
        // 已退役的工作区资源最后一次重试到期后不再安排。
        await tester.pump(const Duration(seconds: 5));
      });
    }
  }
}

class NavigationSessionStore extends MemorySessionStore {
  NavigationSessionStore({super.session});
  final transitioned = Completer<void>();

  @override
  Future<void> saveSession(Session session) async {
    await super.saveSession(session);
    if (!transitioned.isCompleted) transitioned.complete();
  }

  @override
  Future<void> clearSession() async {
    await super.clearSession();
    transitioned.complete();
  }
}
