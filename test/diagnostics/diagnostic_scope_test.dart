import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/presentation/diagnostics/diagnostic_controller.dart';
import 'package:memoswish/presentation/privacy/privacy_controller.dart';
import 'package:memoswish/presentation/providers.dart';

import '../support/fakes.dart';
import '../support/provider_lifecycle.dart';
import '../support/session_fakes.dart';
import 'diagnostic_reporter_test.dart' show policy, authority;

class DiagnosticSessionApi extends SessionApi {
  DiagnosticSessionApi(
    super.network, {
    required super.baseUrl,
    super.accessToken,
    super.mode,
    required this.reports,
    required this.subject,
    this.pending,
  });
  final List<(String, DiagnosticReport)> reports;
  final String subject;
  final Completer<PrivacyState>? pending;
  @override
  Future<PrivacyPolicy> privacyPolicy() async => policy;
  @override
  Future<PrivacyState> privacyState() => pending?.future ?? Future.value(authority());
  @override
  Future<void> sendDiagnostic(DiagnosticReport report, CancelToken cancelToken) async {
    if (!cancelToken.isCancelled) reports.add((subject, report));
  }
}

Future<void> settle(ProviderContainer container) async {
  for (var i = 0; i < 60; i++) {
    await container.pump();
    await Future<void>.value();
  }
}

class PrivacyFixture {
  PrivacyState state = authority();
  bool failWithdrawal = false;
}

class MutablePrivacyApi extends DiagnosticSessionApi {
  MutablePrivacyApi(
    super.network, {
    required super.baseUrl,
    super.accessToken,
    super.mode,
    required super.reports,
    required super.subject,
    required this.fixture,
  });
  final PrivacyFixture fixture;
  @override
  Future<PrivacyState> privacyState() async => fixture.state;
  @override
  Future<PrivacyState> updatePrivacy(PrivacyUpdate update) async {
    if (fixture.failWithdrawal) throw StateError('Fixture offline');
    return fixture.state = authority(grant: update.decision, revision: fixture.state.revision + 1);
  }
}

void main() {
  for (final minor in [14, 15, 16]) {
    test('diagnostics collection requires protocol 2.16 on a 2.$minor server', () async {
      final clock = FakeClock(), network = SessionNetwork();
      final reports = <(String, DiagnosticReport)>[];
      final container = ProviderContainer(
        overrides: [
          sessionStoreProvider.overrideWithValue(MemorySessionStore()),
          clockProvider.overrideWithValue(clock),
          apiFactoryProvider.overrideWithValue(
            (url, {accessToken, mode = ConnectionMode.selfHosted}) => DiagnosticSessionApi(
              network,
              baseUrl: url,
              accessToken: accessToken,
              mode: mode,
              reports: reports,
              subject: accessToken ?? '',
            ),
          ),
        ],
      );
      addTearDown(() => disposeSessionContainer(container));
      final subscription = container.listen(diagnosticControllerProvider, (_, _) {});
      addTearDown(subscription.close);
      final session = opaque(clock, workspace: true);
      await container
          .read(sessionProvider.notifier)
          .connect(
            Session(
              mode: session.mode,
              baseUrl: session.baseUrl,
              serverInfo: ServerInfo.fromJson({...session.serverInfo.toJson(), 'protocol_version': '2.$minor.0'}),
              accountCredentials: session.accountCredentials,
              workspaceCredentials: session.workspaceCredentials,
            ),
          );
      await settle(container);
      expect(container.read(diagnosticControllerProvider).granted, minor >= 16);
      container
          .read(diagnosticControllerProvider.notifier)
          .capture('dart', StateError('sanitized'), StackTrace.current);
      await settle(container);
      expect(reports, hasLength(minor >= 16 ? 1 : 0));
      if (minor >= 16) {
        final appBuildName = File('pubspec.yaml')
            .readAsLinesSync()
            .singleWhere((line) => line.startsWith('version:'))
            .substring('version:'.length)
            .trim()
            .split('+')
            .first;
        expect(const String.fromEnvironment('FLUTTER_BUILD_NAME'), appBuildName);
        expect(reports.single.$2.build, appBuildName);
        expect(reports.single.$2.build, matches(RegExp(r'^[0-9]+\.[0-9]+\.[0-9]+(?:-dev)?$')));
      }
    });
  }

  for (final kind in ['diagnostics', 'notice', 'terms', 'age']) {
    test('general privacy $kind withdrawal closes collection before IO and survives failed update', () async {
      final clock = FakeClock(), network = SessionNetwork(), fixture = PrivacyFixture()..failWithdrawal = true;
      final reports = <(String, DiagnosticReport)>[];
      final container = ProviderContainer(
        overrides: [
          sessionStoreProvider.overrideWithValue(MemorySessionStore()),
          clockProvider.overrideWithValue(clock),
          publicPrivacyPolicyProvider('https://learn.example').overrideWith((ref) async => policy),
          apiFactoryProvider.overrideWithValue(
            (url, {accessToken, mode = ConnectionMode.selfHosted}) => MutablePrivacyApi(
              network,
              baseUrl: url,
              accessToken: accessToken,
              mode: mode,
              reports: reports,
              subject: accessToken ?? '',
              fixture: fixture,
            ),
          ),
        ],
      );
      addTearDown(() => disposeSessionContainer(container));
      final diagnostic = container.listen(diagnosticControllerProvider, (_, _) {});
      final privacy = container.listen(privacyControllerProvider, (_, _) {});
      addTearDown(diagnostic.close);
      addTearDown(privacy.close);
      await container.read(sessionProvider.notifier).connect(opaque(clock, workspace: true));
      await settle(container);
      expect(container.read(diagnosticControllerProvider).granted, true);
      final mutation = container
          .read(privacyControllerProvider.notifier)
          .submit(
            kind,
            kind == 'terms'
                ? 't1'
                : kind == 'diagnostics'
                ? 'd1'
                : 'n1',
            false,
          );
      container
          .read(diagnosticControllerProvider.notifier)
          .capture('dart', StateError('secret-during-withdrawal'), StackTrace.current);
      await mutation;
      await settle(container);
      expect(container.read(privacyControllerProvider).hasError, true);
      fixture.failWithdrawal = false;
      container
          .read(diagnosticControllerProvider.notifier)
          .capture('dart', StateError('secret-after-failure'), StackTrace.current);
      await settle(container);
      expect(reports, isEmpty);
      container.read(diagnosticControllerProvider.notifier).retry();
      await settle(container);
      expect(fixture.state.purposeRecords.single.decision, false);
      expect(container.read(diagnosticControllerProvider).granted, false);
    });
  }

  test('general privacy grant revalidates diagnostics without changing session', () async {
    final clock = FakeClock(), network = SessionNetwork(), fixture = PrivacyFixture()..state = authority(grant: false);
    final reports = <(String, DiagnosticReport)>[];
    final container = ProviderContainer(
      overrides: [
        sessionStoreProvider.overrideWithValue(MemorySessionStore()),
        clockProvider.overrideWithValue(clock),
        publicPrivacyPolicyProvider('https://learn.example').overrideWith((ref) async => policy),
        apiFactoryProvider.overrideWithValue(
          (url, {accessToken, mode = ConnectionMode.selfHosted}) => MutablePrivacyApi(
            network,
            baseUrl: url,
            accessToken: accessToken,
            mode: mode,
            reports: reports,
            subject: accessToken ?? '',
            fixture: fixture,
          ),
        ),
      ],
    );
    addTearDown(() => disposeSessionContainer(container));
    final diagnostic = container.listen(diagnosticControllerProvider, (_, _) {});
    final privacy = container.listen(privacyControllerProvider, (_, _) {});
    addTearDown(diagnostic.close);
    addTearDown(privacy.close);
    await container.read(sessionProvider.notifier).connect(opaque(clock, workspace: true));
    await settle(container);
    expect(container.read(diagnosticControllerProvider).granted, false);
    final session = container.read(sessionProvider);
    await container.read(privacyControllerProvider.notifier).submit('diagnostics', 'd1', true);
    await settle(container);
    expect(container.read(sessionProvider), same(session));
    expect(container.read(diagnosticControllerProvider).granted, true);
    container.read(diagnosticControllerProvider.notifier).capture('dart', StateError('sanitized'), StackTrace.current);
    await settle(container);
    expect(reports, hasLength(1));
    await container.read(privacyControllerProvider.notifier).submit('diagnostics', 'd1', false);
    await settle(container);
    expect(container.read(diagnosticControllerProvider).granted, false);
    container
        .read(diagnosticControllerProvider.notifier)
        .capture('dart', StateError('after-revoke'), StackTrace.current);
    await settle(container);
    expect(reports, hasLength(1));
  });

  test('failed withdrawals remain denied for both A and B across account switching', () async {
    final clock = FakeClock(), network = SessionNetwork(), fixture = PrivacyFixture()..failWithdrawal = true;
    final reports = <(String, DiagnosticReport)>[];
    final container = ProviderContainer(
      overrides: [
        sessionStoreProvider.overrideWithValue(MemorySessionStore()),
        clockProvider.overrideWithValue(clock),
        apiFactoryProvider.overrideWithValue(
          (url, {accessToken, mode = ConnectionMode.selfHosted}) => MutablePrivacyApi(
            network,
            baseUrl: url,
            accessToken: accessToken,
            mode: mode,
            reports: reports,
            subject: accessToken ?? '',
            fixture: fixture,
          ),
        ),
      ],
    );
    addTearDown(() => disposeSessionContainer(container));
    final subscription = container.listen(diagnosticControllerProvider, (_, _) {});
    addTearDown(subscription.close);
    final sessions = container.read(sessionProvider.notifier);
    for (final account in ['a', 'b']) {
      await sessions.connect(opaque(clock, account: account, workspace: true));
      await settle(container);
      await container.read(diagnosticControllerProvider.notifier).setGranted(false);
      await settle(container);
    }
    await sessions.connect(opaque(clock, workspace: true));
    await settle(container);
    expect(container.read(diagnosticControllerProvider).failed, true);
    container.read(diagnosticControllerProvider.notifier).capture('dart', StateError('secret'), StackTrace.current);
    await settle(container);
    expect(reports, isEmpty);
  });

  test('failed withdrawal closes admission synchronously and explicit retry commits before reactivation', () async {
    final clock = FakeClock(), network = SessionNetwork(), fixture = PrivacyFixture();
    final reports = <(String, DiagnosticReport)>[];
    final container = ProviderContainer(
      overrides: [
        sessionStoreProvider.overrideWithValue(MemorySessionStore()),
        clockProvider.overrideWithValue(clock),
        apiFactoryProvider.overrideWithValue(
          (url, {accessToken, mode = ConnectionMode.selfHosted}) => MutablePrivacyApi(
            network,
            baseUrl: url,
            accessToken: accessToken,
            mode: mode,
            reports: reports,
            subject: accessToken ?? '',
            fixture: fixture,
          ),
        ),
      ],
    );
    addTearDown(() => disposeSessionContainer(container));
    final subscription = container.listen(diagnosticControllerProvider, (_, _) {});
    addTearDown(subscription.close);
    await container.read(sessionProvider.notifier).connect(opaque(clock, workspace: true));
    await settle(container);
    expect(container.read(diagnosticControllerProvider).granted, true);
    fixture.failWithdrawal = true;
    final controller = container.read(diagnosticControllerProvider.notifier);
    final withdrawing = controller.setGranted(false);
    controller.capture('dart', StateError('secret-after-click'), StackTrace.current);
    await withdrawing;
    await settle(container);
    expect(reports, isEmpty);
    expect(container.read(diagnosticControllerProvider).failed, true);
    fixture.failWithdrawal = false;
    controller.retry();
    await settle(container);
    expect(container.read(diagnosticControllerProvider).granted, false);
    controller.capture('dart', StateError('secret-after-retry'), StackTrace.current);
    await settle(container);
    expect(reports, isEmpty);
  });

  for (final action in ['account', 'server', 'logout', 'refresh', 'erase']) {
    test('real session barrier closes reporting for $action', () async {
      final clock = FakeClock(), network = SessionNetwork();
      network.rotate = (refresh) async => credential('refreshed', tenant: refresh.contains('workspace') ? 'one' : null);
      final session = opaque(clock, workspace: true);
      final reports = <(String, DiagnosticReport)>[];
      final container = ProviderContainer(
        overrides: [
          sessionStoreProvider.overrideWithValue(MemorySessionStore()),
          clockProvider.overrideWithValue(clock),
          apiFactoryProvider.overrideWithValue(
            (url, {accessToken, mode = ConnectionMode.selfHosted}) => DiagnosticSessionApi(
              network,
              baseUrl: url,
              accessToken: accessToken,
              mode: mode,
              reports: reports,
              subject: '$url/$accessToken',
            ),
          ),
        ],
      );
      addTearDown(() => disposeSessionContainer(container));
      final subscription = container.listen(diagnosticControllerProvider, (_, _) {});
      addTearDown(subscription.close);
      final sessions = container.read(sessionProvider.notifier);
      await sessions.connect(session);
      await settle(container);
      expect(container.read(diagnosticControllerProvider).granted, true);
      container.read(diagnosticControllerProvider.notifier).capture('dart', StateError('secret-A'), StackTrace.current);
      await settle(container);
      expect(reports.length, 1);
      if (action == 'logout') {
        await sessions.logout();
      } else if (action == 'refresh') {
        await sessions.refreshSession();
      } else if (action == 'erase') {
        await sessions.eraseScope(AccountScope.fromSession(session), (_) async {});
      } else {
        final b = opaque(clock, account: action == 'account' ? 'b' : 'a', workspace: true);
        final target = Session(
          mode: b.mode,
          baseUrl: action == 'server' ? 'https://other.example' : b.baseUrl,
          serverInfo: b.serverInfo,
          accountCredentials: b.accountCredentials,
          workspaceCredentials: b.workspaceCredentials,
        );
        await sessions.connect(target);
      }
      await settle(container);
      container.read(diagnosticControllerProvider.notifier).capture('dart', StateError('secret'), StackTrace.current);
      await settle(container);
      if (action == 'logout' || action == 'erase') {
        expect(reports.length, 1);
      } else {
        expect(reports.length, 2);
        if (action == 'account') expect(reports.last.$1, contains('workspace-b'));
        if (action == 'server') expect(reports.last.$1, startsWith('https://other.example/'));
        if (action == 'refresh') expect(reports.last.$1, contains('refreshed'));
      }
      expect(reports.every((r) => !r.$2.toJson().toString().contains('secret')), true);
    });
  }
  test('A policy response arriving after B activation cannot authorize old scope', () async {
    final clock = FakeClock(), network = SessionNetwork(), late = Completer<PrivacyState>();
    final reports = <(String, DiagnosticReport)>[];
    final container = ProviderContainer(
      overrides: [
        sessionStoreProvider.overrideWithValue(MemorySessionStore()),
        clockProvider.overrideWithValue(clock),
        apiFactoryProvider.overrideWithValue(
          (url, {accessToken, mode = ConnectionMode.selfHosted}) => DiagnosticSessionApi(
            network,
            baseUrl: url,
            accessToken: accessToken,
            mode: mode,
            reports: reports,
            subject: accessToken ?? '',
            pending: accessToken?.contains('workspace-a') == true ? late : null,
          ),
        ),
      ],
    );
    addTearDown(() => disposeSessionContainer(container));
    final subscription = container.listen(diagnosticControllerProvider, (_, _) {});
    addTearDown(subscription.close);
    final sessions = container.read(sessionProvider.notifier);
    await sessions.connect(opaque(clock, workspace: true));
    await settle(container);
    expect(container.read(diagnosticControllerProvider).loading, true);
    await sessions.connect(opaque(clock, account: 'b', workspace: true));
    await settle(container);
    late.complete(authority(revision: 999));
    await settle(container);
    expect(container.read(diagnosticControllerProvider).authority?.revision, 4);
    container.read(diagnosticControllerProvider.notifier).capture('dart', StateError('secret'), StackTrace.current);
    await settle(container);
    expect(reports.single.$1, contains('workspace-b'));
    expect(reports.single.$2.privacyRevision, 4);
  });
}
