import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/presentation/connect/connect_controller.dart';
import 'package:memoswish/presentation/connect/connect_screen.dart';
import 'package:memoswish/presentation/diagnostics/diagnostic_controller.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/layout/setting_row.dart';
import 'package:memoswish/presentation/privacy/privacy_controller.dart';
import 'package:memoswish/presentation/privacy/privacy_screen.dart';
import 'package:memoswish/presentation/providers.dart';

import '../support/fakes.dart';

const policy = PrivacyPolicy(
  hosted: true,
  noticeVersion: 'n1',
  termsVersion: 't1',
  privacyUrl: 'https://operator.example/privacy',
  termsUrl: 'https://operator.example/terms',
  allowedRegions: ['region-a'],
  purposeVersions: {'external_ai': 'ai1', 'external_tts': 'tts1'},
);
PrivacyRecord record(String kind, String version, {bool decision = true, String value = ''}) => PrivacyRecord(
  kind: kind,
  version: version,
  decision: decision,
  value: value,
  recordedAt: 1,
  evidence: 'self_asserted',
);
PrivacyState eligible({List<PrivacyRecord> purposes = const []}) => PrivacyState(
  revision: 3,
  accountRecords: [
    record('notice', 'n1'),
    record('terms', 't1'),
    record('age', 'n1', value: 'region-a'),
  ],
  purposeRecords: purposes,
);
Session session(String url) => Session(
  mode: ConnectionMode.selfHosted,
  baseUrl: url,
  serverInfo: ServerInfo.fromJson(loadFixture('server-info.json')),
);

class PrivacyNetwork {
  PrivacyState records = const PrivacyState();
  PrivacyPolicy deploymentPolicy = policy;
  Object? failure;
  Object? stateFailure;
  Object? policyFailure;
  bool singleUser = false;
  Completer<void>? entered, release;
  final updates = <(String, PrivacyUpdate)>[];
  final policyTokens = <String?>[];
  final registrations = <RegisterRequest>[];
  final logins = <String>[];
  Object? registrationError;
  int stateReads = 0;
}

class PrivacyApi extends MemoswishApi {
  PrivacyApi(this.network, {required super.baseUrl, super.accessToken, super.mode});
  final PrivacyNetwork network;
  @override
  Future<ServerInfo> serverInfo() async => ServerInfo.fromJson({
    ...loadFixture('server-info.json'),
    'mode': network.singleUser ? 'single_user' : 'multi_tenant',
    'registration_open': true,
  });
  @override
  Future<PrivacyPolicy> privacyPolicy() async {
    network.policyTokens.add(authHeaders['Authorization']);
    if (network.policyFailure != null) throw network.policyFailure!;
    return network.deploymentPolicy;
  }

  @override
  Future<PrivacyState> privacyState() async {
    network.stateReads++;
    if (network.stateFailure != null) throw network.stateFailure!;
    return network.records;
  }

  @override
  Future<PrivacyState> updatePrivacy(PrivacyUpdate update) async {
    network.updates.add((baseUrl, update));
    network.entered?.complete();
    await network.release?.future;
    if (network.failure != null) throw network.failure!;
    final r = record(update.kind, update.version, decision: update.decision, value: update.value);
    final account = {'notice', 'terms', 'age'}.contains(update.kind);
    network.records = PrivacyState(
      revision: network.records.revision + 1,
      accountRecords: account
          ? [...network.records.accountRecords.where((r) => r.kind != update.kind), r]
          : network.records.accountRecords,
      purposeRecords: account
          ? network.records.purposeRecords
          : [...network.records.purposeRecords.where((r) => r.kind != update.kind), r],
    );
    return network.records;
  }

  @override
  Future<SessionResponse> registerSession(RegisterRequest request) async {
    network.registrations.add(request);
    throw network.registrationError ?? const NetworkException('Synthetic registration failure');
  }

  @override
  Future<SessionResponse> loginSession(LoginRequest request) async {
    network.logins.add(request.email);
    // 与公共实例一致：账号或密码错误时返回 401 与固定公共消息。
    throw const ApiException(statusCode: 401, code: 'unauthorized', message: 'authentication required');
  }
}

ProviderContainer containerFor(PrivacyNetwork network, {bool connected = true, Future<bool> Function(Uri)? launcher}) =>
    ProviderContainer(
      overrides: [
        if (launcher != null) policyLauncherProvider.overrideWithValue(launcher),
        feedbackQueueStoreProvider.overrideWithValue(MemoryFeedbackQueueStore()),
        sessionStoreProvider.overrideWithValue(
          MemorySessionStore(session: connected ? session('https://a.example') : null),
        ),
        clockProvider.overrideWithValue(FakeClock()),
        apiFactoryProvider.overrideWithValue(
          (url, {accessToken, mode = ConnectionMode.selfHosted}) =>
              PrivacyApi(network, baseUrl: url, accessToken: accessToken, mode: mode),
        ),
      ],
    );
Future<void> show(WidgetTester tester, ProviderContainer container, Widget child, {String language = 'zh'}) =>
    tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          locale: Locale(language),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: child,
        ),
      ),
    );

final testZh = lookupAppLocalizations(const Locale('zh'));

void main() {
  group('after the sign-in is renewed in place', () {
    late PrivacyNetwork network;
    late ProviderContainer container;
    final seen = <StudyAccess>[];
    setUp(() async {
      network = PrivacyNetwork()..records = eligible();
      container = containerFor(network);
      addTearDown(container.dispose);
      seen.clear();
      container.listen(studyAccessProvider, (_, next) => seen.add(next));
      await container.read(privacyControllerProvider.future);
      await container.pump();
      expect(container.read(studyAccessProvider), StudyAccess.confirmed);
      seen.clear();
    });

    Future<void> renew() async {
      container.read(sessionRenewalsProvider.notifier).renewed();
      await container.pump();
      await Future<void>.delayed(Duration.zero);
      await container.pump();
    }

    test('unchanged consent keeps study open without a loading state', () async {
      final session = container.read(sessionProvider);
      await renew();
      expect(network.stateReads, 2);
      expect(seen, isEmpty);
      expect(container.read(sessionProvider), same(session));
    });

    test('consent withdrawn on another device closes study', () async {
      network.records = PrivacyState(
        revision: 4,
        accountRecords: [
          record('notice', 'n1', decision: false),
          record('terms', 't1'),
          record('age', 'n1', value: 'region-a'),
        ],
      );
      await renew();
      expect(container.read(studyAccessProvider), StudyAccess.decision);
      expect(seen, isNot(contains(StudyAccess.checking)));
    });

    test('new terms on the server ask for consent again', () async {
      network.deploymentPolicy = const PrivacyPolicy(
        hosted: true,
        noticeVersion: 'n1',
        termsVersion: 't2',
        allowedRegions: ['region-a'],
      );
      await renew();
      await renew();
      expect(container.read(studyAccessProvider), StudyAccess.decision);
    });

    test('a lost connection keeps the last answer and a refusal does not', () async {
      network.stateFailure = const NetworkException('Offline');
      await renew();
      expect(container.read(studyAccessProvider), StudyAccess.confirmed);
      network.stateFailure = const ApiException(statusCode: 403, code: 'forbidden', message: 'No');
      await renew();
      expect(container.read(studyAccessProvider), StudyAccess.unavailable);
    });

    test('a renewal reads again what could not be read before', () async {
      network.stateFailure = const ApiException(statusCode: 503, code: 'unavailable', message: 'Down');
      await renew();
      expect(container.read(studyAccessProvider), StudyAccess.unavailable);
      network.stateFailure = null;
      await renew();
      expect(container.read(studyAccessProvider), StudyAccess.confirmed);

      network.policyFailure = const NetworkException('Offline');
      container.invalidate(publicPrivacyPolicyProvider);
      await renew();
      await renew();
      expect(container.read(studyAccessProvider), StudyAccess.offline);
      network.policyFailure = null;
      await renew();
      await renew();
      expect(container.read(studyAccessProvider), StudyAccess.confirmed);
    });

    test('diagnostics follow consent withdrawn on another device', () async {
      network.deploymentPolicy = const PrivacyPolicy(
        hosted: true,
        noticeVersion: 'n1',
        termsVersion: 't1',
        allowedRegions: ['region-a'],
        purposeVersions: {'diagnostics': 'd1'},
      );
      network.records = eligible(purposes: [record('diagnostics', 'd1')]);
      container.invalidate(publicPrivacyPolicyProvider);
      final status = container.listen(diagnosticControllerProvider, (_, _) {});
      Future<void> settle() async {
        for (var i = 0; i < 5; i++) {
          await Future<void>.delayed(Duration.zero);
          await container.pump();
        }
      }

      await settle();
      expect(status.read().granted, isTrue);
      final granted = status.read();
      await renew();
      await settle();
      expect(status.read(), same(granted));
      network.records = PrivacyState(
        revision: 4,
        accountRecords: network.records.accountRecords,
        purposeRecords: [record('diagnostics', 'd1', decision: false)],
      );
      await renew();
      await settle();
      expect(status.read().granted, isFalse);
    });

    test('a self-hosted server that changes what diagnostics collect asks again', () async {
      PrivacyPolicy selfHosted(String version) => PrivacyPolicy(
        noticeVersion: 'n1',
        termsVersion: 't1',
        allowedRegions: const ['region-a'],
        purposeVersions: {'diagnostics': version},
      );
      network
        ..deploymentPolicy = selfHosted('d1')
        ..records = eligible(purposes: [record('diagnostics', 'd1')]);
      container.invalidate(publicPrivacyPolicyProvider);
      final status = container.listen(diagnosticControllerProvider, (_, _) {});
      Future<void> settle() async {
        for (var i = 0; i < 5; i++) {
          await Future<void>.delayed(Duration.zero);
          await container.pump();
        }
      }

      await settle();
      expect(status.read().granted, isTrue);
      network.deploymentPolicy = selfHosted('d2');
      await renew();
      await settle();
      expect(status.read().policy!.purposeVersions['diagnostics'], 'd2');
      expect(status.read().granted, isFalse);
    });
  });

  test('missing, stale, denied and unsupported age evidence never opens hosted route', () {
    expect(const PrivacyView(policy, PrivacyState()).eligible, false);
    expect(PrivacyView(policy, eligible()).eligible, true);
    for (final r in [
      record('age', 'n1', decision: false, value: 'region-a'),
      record('age', 'old', value: 'region-a'),
      record('age', 'n1', value: 'unknown'),
    ]) {
      final data = eligible();
      expect(PrivacyView(policy, PrivacyState(accountRecords: [...data.accountRecords.take(2), r])).eligible, false);
    }
  });
  test('policy destinations reject unsafe schemes, credentials and malformed destinations', () {
    for (final url in [
      'javascript:alert(1)',
      'file:///privacy',
      '//operator.example/privacy',
      'http://operator.example/privacy',
      'https://secret@operator.example/privacy',
      'https://operator.example/\\privacy',
      'https:///privacy',
      'https://[invalid/privacy',
      ' https://operator.example/privacy',
      '',
    ]) {
      expect(policyDestination(url), isNull, reason: url);
    }
    expect(policyDestination(policy.privacyUrl)?.host, 'operator.example');
  });
  testWidgets('HTTPS policy section anchors reach the launcher', (tester) async {
    const anchored = PrivacyPolicy(
      privacyUrl: 'https://operator.example/legal#privacy',
      termsUrl: 'https://operator.example/legal#terms',
    );
    final urls = <Uri>[];
    final c = containerFor(
      PrivacyNetwork(),
      launcher: (uri) async {
        urls.add(uri);
        return true;
      },
    );
    addTearDown(c.dispose);
    await show(tester, c, const Scaffold(body: PolicyLinks(policy: anchored)));
    await tester.tap(find.byKey(const ValueKey('privacy-policy-link')));
    await tester.tap(find.byKey(const ValueKey('privacy-terms-link')));
    await tester.pumpAndSettle();
    expect(urls.map((uri) => uri.toString()), [anchored.privacyUrl, anchored.termsUrl]);
    expect(find.byKey(const ValueKey('privacy-link-error')), findsNothing);
  });
  testWidgets('policy launch failure is visible; no token is passed to launcher', (tester) async {
    final network = PrivacyNetwork();
    final c = containerFor(network);
    addTearDown(c.dispose);
    final urls = <Uri>[];
    final linkContainer = ProviderContainer(
      parent: c,
      overrides: [
        policyLauncherProvider.overrideWithValue((uri) async {
          urls.add(uri);
          return false;
        }),
      ],
    );
    addTearDown(linkContainer.dispose);
    await show(tester, linkContainer, const Scaffold(body: PolicyLinks(policy: policy)));
    await tester.tap(find.byKey(const ValueKey('privacy-policy-link')));
    await tester.pumpAndSettle();
    expect(find.text(testZh.privacyLinkFailed), findsOneWidget);
    expect(urls.single.toString(), policy.privacyUrl);
  });
  testWidgets('hosted gate keeps unknown users outside feed and preserves rights and demo exit', (tester) async {
    final network = PrivacyNetwork();
    final c = containerFor(network);
    addTearDown(c.dispose);
    await show(tester, c, const PrivacyGate(child: Text('private feed')));
    await tester.pumpAndSettle();
    expect(find.text('private feed'), findsNothing);
    expect(find.textContaining(testZh.privacyRouteBlocked), findsOneWidget);
    await tester.scrollUntilVisible(find.byKey(const ValueKey('privacy-account-rights')), 250);
    expect(find.byKey(const ValueKey('privacy-account-rights')), findsOneWidget);
    expect(find.byKey(const ValueKey('privacy-logout')), findsOneWidget);

    // 保存失败后仍挡在这一页，账号与退出不能跟着消失。
    network.failure = const NetworkException('offline');
    final save = find.byKey(const ValueKey('privacy-age-save'));
    await tester.scrollUntilVisible(save, -250);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(network.updates, isNotEmpty);
    expect(c.read(studyAccessProvider), StudyAccess.offline);
    expect(find.text('private feed'), findsNothing);
    await tester.scrollUntilVisible(find.byKey(const ValueKey('privacy-logout')), 250);
    expect(find.byKey(const ValueKey('privacy-account-rights')), findsOneWidget);
  });
  testWidgets('non-hosted public policy does not start an account command or private state read', (tester) async {
    final network = PrivacyNetwork()..deploymentPolicy = const PrivacyPolicy();
    final c = containerFor(network);
    addTearDown(c.dispose);
    await show(tester, c, const PrivacyGate(child: Text('local feed')));
    await tester.pumpAndSettle();
    expect(find.text('local feed'), findsOneWidget);
    expect(network.stateReads, 0);
  });
  testWidgets('policy transport failure keeps the shell mounted with remote work disabled', (tester) async {
    final network = PrivacyNetwork()..policyFailure = const NetworkException('offline');
    final c = containerFor(network);
    addTearDown(c.dispose);
    await show(tester, c, const PrivacyGate(child: Text('private feed')));
    await tester.pumpAndSettle();
    expect(find.text('private feed'), findsOneWidget);
    expect(c.read(studyAccessProvider), StudyAccess.offline);
    expect(find.byType(PrivacyScreen), findsNothing);
    expect(network.stateReads, 0);
    expect(network.updates, isEmpty);
  });
  for (final error in [
    const ApiException(statusCode: 401, code: 'unauthorized', message: 'Unauthorized'),
    const ApiException(statusCode: 403, code: 'forbidden', message: 'Forbidden'),
    const ApiException(statusCode: 503, code: 'unavailable', message: 'Unavailable'),
    const ProtocolException('Invalid policy response'),
  ]) {
    testWidgets('policy $error cannot authorize local cache fallback', (tester) async {
      final network = PrivacyNetwork()..policyFailure = error;
      final c = containerFor(network);
      addTearDown(c.dispose);
      final current = c.read(sessionProvider)!;
      await c
          .read(sessionStoreProvider)
          .saveCachedFeedPage(testPage(2), scope: AccountScope.fromSession(current), acquiredAt: FakeClock().nowUtc());
      await show(tester, c, const PrivacyGate(child: Text('private feed')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('local-learning-screen')), findsNothing);
      expect(find.text('private feed'), findsOneWidget);
      expect(find.text(testPage(2).items.first.card.front.title), findsNothing);
      expect(c.read(studyAccessProvider), StudyAccess.unavailable);
      expect(find.byType(PrivacyScreen), findsNothing);
      expect(network.stateReads, 0);
    });
  }
  testWidgets('age choices submit explicit unknown and underage wire values; only supported adults qualify', (
    tester,
  ) async {
    final c = containerFor(PrivacyNetwork());
    addTearDown(c.dispose);
    final choices = <(bool, String)>[];
    await show(
      tester,
      c,
      Scaffold(
        body: AgeRoutingChoice(policy: policy, onSave: (adult, value) => choices.add((adult, value))),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('privacy-age-save')));
    expect(choices.last, (false, 'unknown'));
    await tester.tap(find.byKey(const ValueKey('privacy-age')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(testZh.privacyUnderage).last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('privacy-age-save')));
    expect(choices.last, (false, 'underage'));
    await tester.tap(find.byKey(const ValueKey('privacy-age')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(testZh.privacyAdult).last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('privacy-age-save')));
    expect(choices.last, (false, 'unknown'));
    await tester.tap(find.byKey(const ValueKey('privacy-region')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('region-a').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('privacy-age-save')));
    expect(choices.last, (true, 'region-a'));
  });
  testWidgets('each purpose is separate, off by default, and old grants can be withdrawn', (tester) async {
    final network = PrivacyNetwork()..records = eligible(purposes: [record('external_ai', 'old-ai')]);
    final c = containerFor(network);
    addTearDown(c.dispose);
    await show(tester, c, const PrivacyScreen());
    await tester.pumpAndSettle();
    final ai = find.byKey(const ValueKey('privacy-purpose-external_ai'));
    final tts = find.byKey(const ValueKey('privacy-purpose-external_tts'));
    await tester.scrollUntilVisible(tts, 250);
    expect(tester.widget<SettingSwitch>(ai).value, true);
    expect(tester.widget<SettingSwitch>(tts).value, false);
    await tester.ensureVisible(ai);
    await tester.tap(ai);
    await tester.pumpAndSettle();
    final update = network.updates.single.$2;
    expect(update.kind, 'external_ai');
    expect(update.version, 'old-ai');
    expect(update.decision, false);
    expect(update.expectedRevision, 3);
    expect(network.records.purposeRecords.where((r) => r.kind == 'external_tts'), isEmpty);
    expect(network.policyTokens, everyElement(isNull));
  });
  for (final error in [
    const NetworkException('offline'),
    const ApiException(statusCode: 503, code: 'unavailable', message: 'unavailable'),
    const ApiException(statusCode: 409, code: 'conflict', message: 'stale'),
  ]) {
    testWidgets('public policy links survive a failed private state read: $error', (tester) async {
      final network = PrivacyNetwork()..stateFailure = error;
      final urls = <Uri>[];
      final c = containerFor(
        network,
        launcher: (uri) async {
          urls.add(uri);
          return true;
        },
      );
      addTearDown(c.dispose);
      await show(tester, c, const PrivacyScreen());
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('privacy-state-error')), findsOneWidget);
      expect(find.byType(SwitchListTile), findsNothing);
      expect(find.byType(AgeRoutingChoice), findsNothing);
      await tester.tap(find.byKey(const ValueKey('privacy-policy-link')));
      await tester.tap(find.byKey(const ValueKey('privacy-terms-link')));
      await tester.pumpAndSettle();
      expect(urls.map((uri) => uri.toString()), [policy.privacyUrl, policy.termsUrl]);
      expect(network.updates, isEmpty);
      expect(network.policyTokens, everyElement(isNull));
    });
    testWidgets('failed update never looks granted or automatically retries: $error', (tester) async {
      final network = PrivacyNetwork()
        ..records = eligible()
        ..failure = error;
      final urls = <Uri>[];
      final c = containerFor(
        network,
        launcher: (uri) async {
          urls.add(uri);
          return true;
        },
      );
      addTearDown(c.dispose);
      await show(tester, c, const PrivacyScreen());
      await tester.pumpAndSettle();
      final ai = find.byKey(const ValueKey('privacy-purpose-external_ai'));
      await tester.ensureVisible(ai);
      await tester.tap(ai);
      await tester.pumpAndSettle();
      expect(find.text(testZh.privacySaveFailed), findsOneWidget);
      expect(network.updates.length, 1);
      expect(network.records.purposeRecords, isEmpty);
      expect(find.byType(SwitchListTile), findsNothing);
      expect(find.byType(AgeRoutingChoice), findsNothing);
      await tester.tap(find.byKey(const ValueKey('privacy-policy-link')));
      await tester.tap(find.byKey(const ValueKey('privacy-terms-link')));
      await tester.pumpAndSettle();
      expect(urls.map((uri) => uri.toString()), [policy.privacyUrl, policy.termsUrl]);
      await tester.ensureVisible(find.byKey(const ValueKey('privacy-reload')));
      await tester.tap(find.byKey(const ValueKey('privacy-reload')));
      await tester.pumpAndSettle();
      expect(tester.widget<SettingSwitch>(ai).value, false);
    });
  }
  test('in-flight update serializes switching; A response cannot mutate B state', () async {
    final network = PrivacyNetwork()
      ..records = eligible()
      ..entered = Completer()
      ..release = Completer();
    final c = containerFor(network);
    addTearDown(c.dispose);
    final sub = c.listen(privacyControllerProvider, (_, _) {});
    addTearDown(sub.close);
    await c.read(privacyControllerProvider.future);
    final save = c.read(privacyControllerProvider.notifier).submit('external_ai', 'ai1', true);
    await network.entered!.future;
    final switching = c.read(sessionProvider.notifier).connect(session('https://b.example'));
    expect(c.read(sessionProvider)!.baseUrl, 'https://a.example');
    network.release!.complete();
    await save;
    await switching;
    network.records = const PrivacyState();
    await c.read(privacyControllerProvider.future);
    expect(c.read(sessionProvider)!.baseUrl, 'https://b.example');
    expect(c.read(privacyControllerProvider).requireValue.records.purposeRecords, isEmpty);
    expect(network.updates.single.$1, 'https://a.example');
  });
  testWidgets('single-user onboarding exposes policy links before installing a session without consent', (
    tester,
  ) async {
    final network = PrivacyNetwork()
      ..singleUser = true
      ..deploymentPolicy = const PrivacyPolicy(
        privacyUrl: 'https://operator.example/privacy',
        termsUrl: 'https://operator.example/terms',
      );
    final urls = <Uri>[];
    final c = containerFor(
      network,
      connected: false,
      launcher: (uri) async {
        urls.add(uri);
        return true;
      },
    );
    addTearDown(c.dispose);
    await show(tester, c, const ConnectScreen());
    await c.read(connectControllerProvider.notifier).probe('https://a.example');
    await tester.pumpAndSettle();
    expect(c.read(sessionProvider), isNull);
    expect(find.byKey(const ValueKey('email-field')), findsNothing);
    expect(find.byType(AgeRoutingChoice), findsNothing);
    expect(find.byType(SwitchListTile), findsNothing);
    await tester.tap(find.byKey(const ValueKey('privacy-policy-link')));
    await tester.tap(find.byKey(const ValueKey('privacy-terms-link')));
    await tester.pumpAndSettle();
    expect(urls.map((uri) => uri.toString()), [policy.privacyUrl, policy.termsUrl]);
    expect(c.read(sessionProvider), isNull);
    await tester.tap(find.byKey(const ValueKey('start-learning-button')));
    await tester.pumpAndSettle();
    expect(c.read(sessionProvider)?.baseUrl, 'https://a.example');
    await show(tester, c, const PrivacyGate(child: Text('local feed')));
    await tester.pumpAndSettle();
    expect(find.text('local feed'), findsOneWidget);
    expect(network.stateReads, 0);
    expect(network.updates, isEmpty);
    expect(network.policyTokens, everyElement(isNull));
  });
  test('queued update after a session switch does not send using retired A credentials', () async {
    final network = PrivacyNetwork()..records = eligible();
    final c = containerFor(network);
    addTearDown(c.dispose);
    final sub = c.listen(privacyControllerProvider, (_, _) {});
    addTearDown(sub.close);
    await c.read(privacyControllerProvider.future);
    final entered = Completer<void>(), release = Completer<void>();
    final sessions = c.read(sessionProvider.notifier);
    final blocker = sessions.runAccountCommand(c.read(sessionProvider)!, () async {
      entered.complete();
      await release.future;
    });
    await entered.future;
    final switching = sessions.connect(session('https://b.example'));
    final save = c.read(privacyControllerProvider.notifier).submit('external_ai', 'ai1', true);
    release.complete();
    await blocker;
    await switching;
    await save;
    expect(network.updates, isEmpty);
  });
  testWidgets('onboarding policy failure prevents credentials and registration; retry shows policy links', (
    tester,
  ) async {
    final network = PrivacyNetwork()..policyFailure = const NetworkException('offline');
    final c = containerFor(network, connected: false);
    addTearDown(c.dispose);
    await show(tester, c, const ConnectScreen());
    await c.read(connectControllerProvider.notifier).probe('https://a.example');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('email-field')), findsNothing);
    expect(c.read(sessionProvider), isNull);
    network.policyFailure = null;
    await c.read(connectControllerProvider.notifier).probe('https://a.example');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('privacy-policy-link')), findsOneWidget);
    expect(find.byKey(const ValueKey('email-field')), findsOneWidget);
    expect(find.byKey(const ValueKey('toggle-register-button')), findsOneWidget);
    await c
        .read(connectControllerProvider.notifier)
        .register(email: 'a@example.invalid', password: 'test', displayName: 'A');
    expect(network.registrations, isEmpty);
  });

  for (final language in ['zh', 'en']) {
    testWidgets('hosted signup confirms current policy in $language', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(800, 1200);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final network = PrivacyNetwork()
        ..deploymentPolicy = const PrivacyPolicy(
          hosted: true,
          noticeVersion: 'n1',
          termsVersion: 't1',
          privacyUrl: 'https://example.com/privacy',
          termsUrl: 'https://example.com/terms',
          allowedRegions: ['region-a', 'region-b'],
        );
      final c = containerFor(network, connected: false);
      addTearDown(c.dispose);
      final strings = lookupAppLocalizations(Locale(language));
      await show(tester, c, const ConnectScreen(), language: language);
      await c.read(connectControllerProvider.notifier).probe('https://example.com');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('toggle-register-button')));
      await tester.pumpAndSettle();
      expect(find.text(strings.registrationPolicyChoice), findsOneWidget);
      expect(find.text(strings.privacyAdult), findsOneWidget);
      expect(find.textContaining('n1'), findsOneWidget);
      expect(find.textContaining('t1'), findsOneWidget);

      final submit = find.byKey(const ValueKey('auth-submit-button'));
      bool canSubmit() => tester.widget<FilledButton>(submit).onPressed != null;
      expect(canSubmit(), isFalse);
      expect(network.registrations, isEmpty);

      await tester.tap(find.byKey(const ValueKey('registration-policy')));
      await tester.pumpAndSettle();
      expect(canSubmit(), isFalse);
      await tester.tap(find.byKey(const ValueKey('registration-adult')));
      await tester.pumpAndSettle();
      expect(canSubmit(), isFalse);
      await tester.tap(find.byKey(const ValueKey('registration-region')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('region-a').last);
      await tester.pumpAndSettle();
      expect(canSubmit(), isTrue);

      await tester.enterText(find.byKey(const ValueKey('email-field')), 'learner@example.com');
      await tester.enterText(find.byKey(const ValueKey('password-field')), 'synthetic-password');
      await tester.enterText(find.byKey(const ValueKey('display-name-field')), 'Learner');
      network.deploymentPolicy = const PrivacyPolicy(
        hosted: true,
        noticeVersion: 'notice-updated',
        termsVersion: 'terms-updated',
        privacyUrl: 'https://example.com/privacy',
        termsUrl: 'https://example.com/terms',
        allowedRegions: ['region-b'],
      );
      network.registrationError = const ApiException(
        statusCode: 409,
        code: 'registration_policy_required',
        message: 'Current registration policy required',
      );
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(network.registrations.single.toJson()['consent'], {
        'notice_version': 'n1',
        'terms_version': 't1',
        'adult_region': 'region-a',
      });
      expect(network.policyTokens, [null, null]);
      expect(find.textContaining('notice-updated'), findsOneWidget);
      expect(find.textContaining('terms-updated'), findsOneWidget);
      expect(find.text(strings.registrationPolicyChanged), findsOneWidget);
      expect(canSubmit(), isFalse);
      for (final name in ['registration-policy', 'registration-adult']) {
        expect(tester.widget<CheckboxListTile>(find.byKey(ValueKey(name))).value, isFalse);
      }
      // 新政策只开放一个地区：声明里写明该地区，不再要求选择。
      expect(find.byKey(const ValueKey('registration-region')), findsNothing);
      expect(find.text(strings.registrationAdultIn('region-b')), findsOneWidget);
    });
  }

  testWidgets('registration explains each invalid field and sends nothing until they are fixed', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 1600);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final network = PrivacyNetwork();
    final c = containerFor(network, connected: false);
    addTearDown(c.dispose);
    final en = lookupAppLocalizations(const Locale('en'));
    await show(tester, c, const ConnectScreen(), language: 'en');
    await c.read(connectControllerProvider.notifier).probe('https://example.com');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('toggle-register-button')));
    await tester.pumpAndSettle();
    for (final name in ['registration-policy', 'registration-adult']) {
      await tester.ensureVisible(find.byKey(ValueKey(name)));
      await tester.tap(find.byKey(ValueKey(name)));
      await tester.pumpAndSettle();
    }
    final submit = find.byKey(const ValueKey('auth-submit-button'));
    await tester.enterText(find.byKey(const ValueKey('password-field')), 'short');
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(network.registrations, isEmpty);
    expect(find.text(en.emailInvalid), findsOneWidget);
    expect(find.text(en.passwordTooShort), findsOneWidget);
    expect(find.text(en.displayNameRequired), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('email-field')), '  learner@example.com ');
    await tester.enterText(find.byKey(const ValueKey('password-field')), 'synthetic-password');
    await tester.enterText(find.byKey(const ValueKey('display-name-field')), 'Learner');
    await tester.pumpAndSettle();
    expect(find.text(en.emailInvalid), findsNothing);
    expect(find.text(en.passwordTooShort), findsNothing);
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(network.registrations.single.email, 'learner@example.com');
  });

  testWidgets('registration failures name the cause instead of a generic server error', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 1600);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final network = PrivacyNetwork();
    final c = containerFor(network, connected: false);
    addTearDown(c.dispose);
    final en = lookupAppLocalizations(const Locale('en'));
    await show(tester, c, const ConnectScreen(), language: 'en');
    await c.read(connectControllerProvider.notifier).probe('https://example.com');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('toggle-register-button')));
    await tester.pumpAndSettle();
    for (final name in ['registration-policy', 'registration-adult']) {
      await tester.ensureVisible(find.byKey(ValueKey(name)));
      await tester.tap(find.byKey(ValueKey(name)));
      await tester.pumpAndSettle();
    }
    await tester.enterText(find.byKey(const ValueKey('email-field')), 'learner@example.com');
    await tester.enterText(find.byKey(const ValueKey('password-field')), 'synthetic-password');
    await tester.enterText(find.byKey(const ValueKey('display-name-field')), 'Learner');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    final submit = find.byKey(const ValueKey('auth-submit-button'));
    final cases = <ApiException, String>{
      const ApiException(statusCode: 409, code: 'conflict', message: 'Sign-in ID already in use'):
          en.registerEmailTaken,
      const ApiException(statusCode: 403, code: 'http_403', message: 'Authentication request failed'):
          en.registerClosed,
      const ApiException(statusCode: 429, code: 'http_429', message: 'Authentication request failed'):
          en.authTooManyAttempts,
      const ApiException(statusCode: 503, code: 'http_503', message: 'Authentication request failed'):
          en.authServiceUnavailable,
    };
    for (final MapEntry(key: error, value: text) in cases.entries) {
      network.registrationError = error;
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(find.text(text), findsOneWidget, reason: '${error.statusCode}');
      expect(find.text(en.quotaExceededNotice), findsNothing);
      expect(find.textContaining('Authentication request failed'), findsNothing);
    }
    expect(network.registrations, hasLength(cases.length));
  });

  testWidgets('a rejected sign-in says the email or password is wrong, not that a session expired', (tester) async {
    final network = PrivacyNetwork();
    final c = containerFor(network, connected: false);
    addTearDown(c.dispose);
    final en = lookupAppLocalizations(const Locale('en'));
    await show(tester, c, const ConnectScreen(), language: 'en');
    await c.read(connectControllerProvider.notifier).probe('https://example.com');
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('email-field')), 'learner@example.com');
    await tester.enterText(find.byKey(const ValueKey('password-field')), 'wrong-password');
    final submit = find.byKey(const ValueKey('auth-submit-button'));
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(network.logins, ['learner@example.com']);
    expect(find.text(en.loginWrongCredentials), findsOneWidget);
    expect(find.text(en.sessionExpired), findsNothing);
  });

  test('legacy signup encoding omits consent when it is absent', () {
    const request = RegisterRequest(
      email: 'learner@example.com',
      password: 'synthetic-password',
      displayName: 'Learner',
    );
    expect(request.toJson(), {
      'email': 'learner@example.com',
      'password': 'synthetic-password',
      'display_name': 'Learner',
    });
  });
}
