import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/presentation/connect/connect_controller.dart';
import 'package:memoswish/presentation/connect/connect_screen.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/providers.dart';

import '../data/auth_account_api_test.dart' show FakeHttp;
import '../support/fakes.dart';

void main() {
  for (final locale in ['en', 'zh']) {
    testWidgets('remote HTTP login shows HTTPS guidance in $locale', (tester) async {
      await _checkLogin(tester, url: 'http://example.com:8787', locale: locale, allowed: false);
    });
  }

  for (final (transport, url) in [('HTTPS', 'https://example.com:8787'), ('local HTTP', 'http://localhost:8787')]) {
    testWidgets('$transport login reaches the adapter', (tester) async {
      await _checkLogin(tester, url: url, allowed: true);
    });
  }
}

Future<void> _checkLogin(
  WidgetTester tester, {
  required String url,
  required bool allowed,
  String locale = 'en',
}) async {
  final store = MemorySessionStore();
  await store.saveLastServerUrl(url);
  final http = FakeHttp()
    ..body = {...loadFixture('server-info.json'), 'protocol_version': '2.10.0', 'mode': 'multi_tenant'};
  final container = ProviderContainer(
    overrides: [
      sessionStoreProvider.overrideWithValue(store),
      publicServerUrlProvider.overrideWithValue(null),
      apiFactoryProvider.overrideWithValue(
        (url, {accessToken, mode = ConnectionMode.selfHosted}) =>
            MemoswishApi(baseUrl: url, accessToken: accessToken, mode: mode, dio: Dio()..httpClientAdapter = http),
      ),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        locale: Locale(locale),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const ConnectScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  final field = find.byKey(const ValueKey('server-url-field'));
  expect(tester.widget<TextField>(field).controller!.text, url);
  final button = find.byKey(const ValueKey('connect-button'));
  await tester.ensureVisible(button);
  await tester.tap(button);
  await tester.pumpAndSettle();

  final baseUrl = normalizeBaseUrl(url);
  expect(http.requests.single.uri.toString(), '$baseUrl/v1/server-info');
  expect(http.requests.single.headers.containsKey('Authorization'), isFalse);
  http.body = loadFixture('session-response.json')..remove('workspace');
  final submit = find.byKey(const ValueKey('auth-submit-button'));
  await tester.ensureVisible(submit);
  await tester.enterText(find.byKey(const ValueKey('email-field')), 'learner@example.com');
  await tester.enterText(find.byKey(const ValueKey('password-field')), 'sentinel');
  await tester.ensureVisible(submit);
  await tester.tap(submit);
  await tester.pumpAndSettle();

  final guidance = find.text(
    locale == 'en' ? 'Use HTTPS to send credentials to a remote server.' : '连接远程服务器时，请使用 HTTPS 传输凭据。',
  );
  if (allowed) {
    expect(guidance, findsNothing);
    expect(http.requests, hasLength(2));
    final login = http.requests.last;
    expect(login.method, 'POST');
    expect(login.uri.toString(), '$baseUrl/v1/auth/sessions');
    expect(login.data, containsPair('password', 'sentinel'));
    expect(login.followRedirects, isFalse);
    expect(store.session?.baseUrl, baseUrl);
    expect(store.session?.mode, ConnectionMode.selfHosted);
  } else {
    expect(guidance, findsOneWidget);
    expect(http.requests, hasLength(1));
    expect(store.session, isNull);
  }
}
