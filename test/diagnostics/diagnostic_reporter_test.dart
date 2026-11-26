import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/data/diagnostics/dio_diagnostic_transport.dart';
import 'package:memoswish/domain/diagnostics/diagnostic_transport.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/engine/diagnostics/diagnostic_reporter.dart';
import 'package:memoswish/presentation/diagnostics/diagnostic_hooks.dart';

import '../support/fakes.dart';
import '../support/repository_http.dart';

const policy = PrivacyPolicy(
  noticeVersion: 'n1',
  termsVersion: 't1',
  allowedRegions: ['example'],
  purposeVersions: {'diagnostics': 'd1'},
);
PrivacyRecord record(String kind, String version, {bool decision = true, String value = ''}) => PrivacyRecord(
  kind: kind,
  version: version,
  decision: decision,
  value: value,
  recordedAt: 1,
  evidence: 'self_assertion',
);
PrivacyState authority({bool grant = true, int revision = 4}) => PrivacyState(
  revision: revision,
  accountRecords: [
    record('notice', 'n1'),
    record('terms', 't1'),
    record('age', 'n1', value: 'example'),
  ],
  purposeRecords: [record('diagnostics', 'd1', decision: grant)],
);

class Transport implements DiagnosticTransport {
  final reports = <DiagnosticReport>[];
  Completer<void>? barrier;
  bool cancelled = false, fail = false;
  void Function()? duringSend;
  @override
  Future<void> send(DiagnosticReport report) async {
    reports.add(report);
    duringSend?.call();
    await barrier?.future;
    if (fail) throw StateError('receiver secret');
  }

  @override
  void cancel() {
    cancelled = true;
  }
}

class Secret {
  @override
  String toString() => throw StateError('Must not format secret object');
}

class OpenDiagnosticResponse implements HttpClientAdapter {
  OpenDiagnosticResponse(this.status) {
    source = StreamController<Uint8List>(sync: true, onCancel: () => cancelled = true);
  }
  final int status;
  late final StreamController<Uint8List> source;
  final fetched = Completer<void>();
  final releaseHeaders = Completer<void>();
  bool holdHeaders = false, cancelled = false, closed = false, requestCancelled = false;
  int bytesRead = 0;
  RequestOptions? request;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    request = options;
    unawaited(cancelFuture?.then((_) => requestCancelled = true));
    final response = ResponseBody(
      source.stream.map((chunk) {
        bytesRead += chunk.length;
        return chunk;
      }),
      status,
      onClose: () => closed = true,
    );
    fetched.complete();
    if (holdHeaders) await releaseHeaders.future;
    return response;
  }

  @override
  void close({bool force = false}) {
    unawaited(source.close());
  }
}

DiagnosticReport diagnosticReport() => DiagnosticReport(
  reportId: '1' * 32,
  privacyRevision: 4,
  capturedAtMs: 0,
  purposeVersion: 'd1',
  build: '1.0.0',
  platform: 'linux',
  category: 'dart',
  code: 'unhandled_error',
);

Future<void> flush() async {
  for (var i = 0; i < 30; i++) {
    await Future<void>.value();
  }
}

void main() {
  test('explicit build injection takes precedence over Flutter metadata', () async {
    final transport = Transport();
    final reporter = DiagnosticReporter(
      transport: transport,
      clock: FakeClock(),
      newId: () => '0' * 32,
      platform: 'linux',
      build: '9.8.7',
    )..authorize(policy, authority());
    reporter.capture('dart', Secret(), StackTrace.current);
    await flush();
    expect(transport.reports.single.build, '9.8.7');
    await reporter.retire();
  });
  test('default deny, current subject policy and eligibility are required', () async {
    final transport = Transport();
    final reporter = DiagnosticReporter(
      transport: transport,
      clock: FakeClock(),
      newId: () => '0' * 32,
      platform: 'linux',
    );
    reporter.capture('dart', Secret(), StackTrace.fromString('https://secret:password@example.invalid/path?token=秘密'));
    expect(transport.reports, isEmpty);
    for (final state in [
      const PrivacyState(),
      authority(grant: false),
      PrivacyState(accountRecords: authority().accountRecords, purposeRecords: [record('diagnostics', 'old')]),
      PrivacyState(
        accountRecords: [
          record('notice', 'n1'),
          record('terms', 't1'),
          record('age', 'n1', value: 'underage'),
        ],
        purposeRecords: authority().purposeRecords,
      ),
    ]) {
      reporter.authorize(policy, state);
      reporter.capture('flutter', Secret(), StackTrace.current);
      expect(transport.reports, isEmpty);
    }
    reporter.authorize(policy, authority());
    reporter.capture('flutter', Secret(), StackTrace.fromString('/synthetic-user/private/秘密'));
    await flush();
    expect(transport.reports, hasLength(1));
    final encoded = jsonEncode(transport.reports.single.toJson());
    expect(encoded, contains('framework_error'));
    for (final secret in ['秘密', 'password', 'example.invalid', '/home', 'receiver secret']) {
      expect(encoded, isNot(contains(secret)));
    }
  });
  test('storm includes in-flight in ten report capacity and retirement discards late work', () async {
    final transport = Transport()..barrier = Completer<void>();
    var id = 0;
    final reporter = DiagnosticReporter(
      transport: transport,
      clock: FakeClock(),
      newId: () => (++id).toRadixString(16).padLeft(32, '0'),
      platform: 'linux',
    )..authorize(policy, authority());
    for (var i = 0; i < 1000; i++) {
      reporter.capture('dart', Secret(), StackTrace.current);
    }
    expect(reporter.pendingCount, 10);
    expect(transport.reports.length, 1);
    await reporter.retire();
    expect(reporter.pendingCount, 0);
    expect(transport.cancelled, true);
    reporter.authorize(policy, authority());
    reporter.capture('dart', Secret(), StackTrace.current);
    transport.barrier!.complete();
    await flush();
    expect(transport.reports.length, 1);
    expect(reporter.enabled, false);
  });
  test('reporting failures neither recursively capture nor retry forever', () async {
    final transport = Transport()..fail = true;
    final reporter = DiagnosticReporter(
      transport: transport,
      clock: FakeClock(),
      newId: () => '1' * 32,
      platform: 'linux',
    )..authorize(policy, authority());
    transport.duringSend = () => reporter.capture('dart', Secret(), StackTrace.current);
    reporter.capture('dart', Secret(), StackTrace.current);
    await flush();
    expect(transport.reports.length, 1);
    expect(reporter.pendingCount, 0);
    expect(reporter.enabled, false);
    expect(transport.cancelled, true);
  });
  test('denied authorization cancels in-flight delivery before late completion', () async {
    final transport = Transport()..barrier = Completer<void>();
    final reporter = DiagnosticReporter(
      transport: transport,
      clock: FakeClock(),
      newId: () => '1' * 32,
      platform: 'linux',
    )..authorize(policy, authority());
    reporter.capture('dart', Secret(), StackTrace.current);
    reporter.authorize(policy, authority(grant: false));
    expect(transport.cancelled, true);
    expect(reporter.enabled, false);
    expect(reporter.pendingCount, 0);
    transport.barrier!.complete();
    await flush();
    reporter.capture('dart', Secret(), StackTrace.current);
    expect(transport.reports, hasLength(1));
  });
  for (final status in [200, 503]) {
    test('diagnostic $status completion closes upstream and stops consuming later bytes', () async {
      final http = OpenDiagnosticResponse(status);
      final api = MemoswishApi(baseUrl: 'https://server.example', dio: Dio()..httpClientAdapter = http);
      addTearDown(api.close);
      final cancel = CancelToken();
      final sending = api.sendDiagnostic(diagnosticReport(), cancel);
      if (status == 200) {
        await sending;
      } else {
        await expectLater(sending, throwsA(isA<RequestException>()));
      }
      final before = http.bytesRead;
      for (var i = 0; i < 32; i++) {
        http.source.add(Uint8List(64 * 1024));
      }
      expect(http.bytesRead, before);
      expect(cancel.isCancelled, true);
      expect(http.cancelled, true);
      expect(http.closed, true);
      await http.source.close();
    });
  }
  test('retirement cancels a diagnostic request waiting for headers', () async {
    final http = OpenDiagnosticResponse(200)..holdHeaders = true;
    final api = MemoswishApi(baseUrl: 'https://server.example', dio: Dio()..httpClientAdapter = http);
    addTearDown(api.close);
    final transport = DioDiagnosticTransport(api);
    final sending = expectLater(transport.send(diagnosticReport()), throwsA(isA<RequestException>()));
    await http.fetched.future;
    transport.cancel();
    expect(http.request!.cancelToken!.isCancelled, true);
    http.releaseHeaders.complete();
    await sending;
    await flush();
    expect(http.requestCancelled, true);
    http.source.add(Uint8List(64 * 1024));
    expect(http.bytesRead, 0);
    unawaited(http.source.close());
  });
  test('diagnostic pre-request failures still cancel the request token', () async {
    final api = MemoswishApi(baseUrl: 'https://server.example')..beforeRequest = () => throw StateError('Retired');
    addTearDown(api.close);
    final cancel = CancelToken();
    await expectLater(api.sendDiagnostic(diagnosticReport(), cancel), throwsA(isA<RequestException>()));
    expect(cancel.isCancelled, true);
  });
  test('official hooks preserve original Flutter and root handler behavior when reporter throws', () {
    final oldFlutter = FlutterError.onError, oldRoot = PlatformDispatcher.instance.onError;
    var flutterCalls = 0, rootCalls = 0;
    FlutterError.onError = (_) {
      flutterCalls++;
    };
    PlatformDispatcher.instance.onError = (_, _) {
      rootCalls++;
      return false;
    };
    final hooks = DiagnosticHooks((_, _, _) => throw StateError('reporter failed'))..install();
    FlutterError.onError!(FlutterErrorDetails(exception: Secret()));
    expect(PlatformDispatcher.instance.onError!(Secret(), StackTrace.current), false);
    expect(flutterCalls, 1);
    expect(rootCalls, 1);
    hooks.dispose();
    FlutterError.onError!(FlutterErrorDetails(exception: Secret()));
    expect(flutterCalls, 2);
    FlutterError.onError = oldFlutter;
    PlatformDispatcher.instance.onError = oldRoot;
  });
  test('Dio sends bounded same-origin sanitized request without redirects and supports cancellation', () async {
    final http = RepositoryHttp()..body = {'report_id': '1' * 32, 'duplicate': false};
    final api = MemoswishApi(
      baseUrl: 'https://server.example',
      accessToken: 'bearer-sentinel',
      dio: Dio()..httpClientAdapter = http,
    );
    final transport = DioDiagnosticTransport(api);
    final report = DiagnosticReport(
      reportId: '1' * 32,
      privacyRevision: 4,
      capturedAtMs: 0,
      purposeVersion: 'd1',
      build: '1.0.0',
      platform: 'linux',
      category: 'dart',
      code: 'unhandled_error',
    );
    await transport.send(report);
    final request = http.requests.single;
    expect(request.uri.toString(), 'https://server.example/v1/diagnostics/reports');
    expect(request.followRedirects, false);
    expect(request.headers['Authorization'], 'Bearer bearer-sentinel');
    final firstToken = request.cancelToken!;
    expect(firstToken.isCancelled, true);
    await transport.send(report);
    expect(http.requests, hasLength(2));
    expect(http.requests.last.cancelToken, isNot(same(firstToken)));
    expect(http.requests.last.cancelToken!.isCancelled, true);
    transport.cancel();
    await expectLater(transport.send(report), throwsA(isA<Exception>()));
    expect(http.requests.length, 2);
    api.close();
  });
}
