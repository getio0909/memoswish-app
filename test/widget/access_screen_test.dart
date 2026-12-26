import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/presentation/account/access_screen.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/providers.dart';

import '../support/fakes.dart';
import '../support/session_fakes.dart';

class AccessApi extends SessionApi {
  AccessApi(super.network, this.calls, {required super.baseUrl, super.accessToken, super.mode});
  final List<String?> calls;
  Completer<AccessPage>? pending;
  @override
  Future<AccessPage> accessPage(AccessKind kind, {String? after}) async {
    calls.add(after);
    if (pending case final future?) return future.future;
    return AccessPage(
      items: [
        AccessSummary(
          id: after ?? 'other',
          kind: kind.wire,
          status: 'active',
          label: 'Device',
          scopes: const ['content:read'],
          scopesLimited: true,
        ),
      ],
      nextCursor: after == null ? 'next' : null,
    );
  }

  @override
  Future<void> revokeAccess(AccessKind kind, AccessSummary target) async {}
}

void main() {
  testWidgets('access page exposes labelled actions at 200%, paginates and removes summaries on account switch', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(568, 320);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final semantics = tester.ensureSemantics();
    try {
      final clock = FakeClock();
      final session = opaque(clock);
      final store = MemorySessionStore()..session = session;
      final calls = <String?>[];
      final network = SessionNetwork();
      late ProviderContainer container;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            clockProvider.overrideWithValue(clock),
            sessionStoreProvider.overrideWithValue(store),
            apiFactoryProvider.overrideWithValue(
              (url, {accessToken, mode = ConnectionMode.selfHosted}) =>
                  AccessApi(network, calls, baseUrl: url, accessToken: accessToken, mode: mode),
            ),
          ],
          child: Builder(
            builder: (context) {
              container = ProviderScope.containerOf(context);
              return MaterialApp(
                locale: const Locale('en'),
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(2)),
                  child: child!,
                ),
                home: AccessScreen(session: session, initialKind: AccessKind.grants),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(calls, [null]);
      final remove = find.widgetWithText(OutlinedButton, 'Remove');
      await tester.scrollUntilVisible(remove, 100, scrollable: find.byType(Scrollable).first);
      expect(find.bySemanticsLabel('Remove'), findsOneWidget);
      expect(find.textContaining('Has access'), findsOneWidget);
      expect(find.textContaining('Can: see your cards'), findsOneWidget);
      expect(find.textContaining('content:read'), findsNothing);
      expect(find.textContaining('Some of these no longer apply to your role'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Next page'), 100, scrollable: find.byType(Scrollable).first);
      await tester.tap(find.text('Next page'));
      await tester.pumpAndSettle();
      expect(calls, [null, 'next']);
      expect(find.byKey(const ValueKey('access-other')), findsNothing);
      expect(tester.takeException(), isNull);
      await container.read(sessionProvider.notifier).connect(opaque(clock, account: 'b'));
      await tester.pumpAndSettle();
      expect(find.text('Device'), findsNothing);
      expect(find.text('Your sign-in has changed. Go back and open this page again.'), findsOneWidget);
      await expectLater(
        container.read(sessionProvider.notifier).accessPage(session, AccessKind.sessions),
        throwsA(anything),
      );
    } finally {
      semantics.dispose();
    }
  });
  test('self-revoke retires local session even if response is lost; unrelated mutations preserve it', () async {
    for (final fail in [false, true]) {
      final clock = FakeClock();
      final session = opaque(clock, workspace: true);
      final store = MemorySessionStore()..session = session;
      final network = SessionNetwork();
      if (fail) network.revocationError = StateError('lost response');
      final container = ProviderContainer(
        overrides: [
          clockProvider.overrideWithValue(clock),
          sessionStoreProvider.overrideWithValue(store),
          apiFactoryProvider.overrideWithValue(
            (url, {accessToken, mode = ConnectionMode.selfHosted}) =>
                AccessApi(network, [], baseUrl: url, accessToken: accessToken, mode: mode),
          ),
        ],
      );
      final controller = container.read(sessionProvider.notifier);
      var retired = false;
      container.read(sessionResourcesProvider).register(() async {
        retired = true;
      });
      await controller.revokeAccess(
        session,
        AccessKind.apiTokens,
        const AccessSummary(id: 'token', kind: 'api-tokens', status: 'active', tenantId: 'one'),
      );
      expect(container.read(sessionProvider), same(session));
      final result = controller.revokeAccess(
        session,
        AccessKind.sessions,
        AccessSummary(
          id: session.accountCredentials!.response.sessionId,
          kind: 'sessions',
          status: 'active',
          current: true,
        ),
      );
      if (fail) {
        await expectLater(result, throwsStateError);
      } else {
        await result;
      }
      expect(container.read(sessionProvider), isNull);
      expect(store.session, isNull);
      expect(retired, true);
      expect(network.revocations, [('Bearer access-root-a', false)]);
      container.dispose();
    }
  });
  test('expired account and stale server/session commands cannot send access mutations', () async {
    final clock = FakeClock();
    final session = opaque(clock, expired: true);
    final store = MemorySessionStore()..session = session;
    final calls = <String?>[];
    final container = ProviderContainer(
      overrides: [
        clockProvider.overrideWithValue(clock),
        sessionStoreProvider.overrideWithValue(store),
        apiFactoryProvider.overrideWithValue(
          (url, {accessToken, mode = ConnectionMode.selfHosted}) =>
              AccessApi(SessionNetwork(), calls, baseUrl: url, accessToken: accessToken, mode: mode),
        ),
      ],
    );
    addTearDown(container.dispose);
    final controller = container.read(sessionProvider.notifier);
    await expectLater(controller.accessPage(session, AccessKind.sessions), throwsA(anything));
    await expectLater(
      controller.revokeAccess(
        session,
        AccessKind.sessions,
        const AccessSummary(id: 'other', kind: 'sessions', status: 'active'),
      ),
      throwsA(anything),
    );
    expect(calls, isEmpty);
  });
}
