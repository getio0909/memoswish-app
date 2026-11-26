import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/config.dart';
import 'package:memoswish/core/edition.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/presentation/connect/connect_controller.dart';
import 'package:memoswish/presentation/connect/connect_screen.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/providers.dart';

import '../data/auth_account_api_test.dart' show FakeHttp;
import '../support/fakes.dart';

void main() {
  for (final cloud in [false, true]) {
    for (final locale in ['en', 'zh']) {
      testWidgets('remote HTTP login shows HTTPS guidance ($locale, cloud=$cloud)', (tester) async {
        await _checkLogin(tester, url: 'http://learn.example:8787', cloud: cloud, locale: locale, allowed: false);
      });
    }

    for (final (transport, url) in [
      ('HTTPS', 'https://learn.example:8787'),
      ('local HTTP', AppConfig.defaultDevServerUrl),
    ]) {
      testWidgets('$transport login reaches the adapter (cloud=$cloud)', (tester) async {
        await _checkLogin(tester, url: url, cloud: cloud, allowed: true);
      });
    }

    final configured = cloud ? AppConfig.cloudUrl : AppConfig.serverUrlOverride;
    if (configured.isNotEmpty) {
      testWidgets('build-time URL follows the credential transport policy (cloud=$cloud)', (tester) async {
        final uri = Uri.parse(normalizeBaseUrl(configured));
        await _checkLogin(
          tester,
          url: configured,
          cloud: cloud,
          allowed: AccountScope.allowsCredentialTransport(uri),
          useBuildSettings: true,
        );
      });
    }
  }
}

Future<void> _checkLogin(
  WidgetTester tester, {
  required String url,
  required bool cloud,
  required bool allowed,
  String locale = 'en',
  bool useBuildSettings = false,
}) async {
  final store = MemorySessionStore();
  if (!cloud) {
    final rememberedUrl = url == AppConfig.defaultDevServerUrl
        ? 'https://remembered.example:8787'
        : AppConfig.defaultDevServerUrl;
    await store.saveLastServerUrl(useBuildSettings ? rememberedUrl : url);
  }
  final http = FakeHttp()
    ..body = {...loadFixture('server-info.json'), 'protocol_version': '2.10.0', 'mode': 'multi_tenant'};
  final container = ProviderContainer(
    overrides: [
      sessionStoreProvider.overrideWithValue(store),
      editionProvider.overrideWithValue(EditionConfiguration.commercial),
      if (cloud && !useBuildSettings) officialCloudUrlProvider.overrideWithValue(url),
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
  if (cloud) {
    container.read(connectControllerProvider.notifier).setMode(ConnectionMode.cloud);
  } else {
    final field = find.byKey(const ValueKey('server-url-field'));
    if (useBuildSettings || AppConfig.serverUrlOverride.isEmpty) {
      expect(tester.widget<TextField>(field).controller!.text, url);
    } else {
      await tester.enterText(field, url);
    }
    final button = find.byKey(const ValueKey('connect-button'));
    await tester.ensureVisible(button);
    await tester.tap(button);
  }
  await tester.pumpAndSettle();

  final baseUrl = normalizeBaseUrl(url);
  expect(http.requests.single.uri.toString(), '$baseUrl/v1/server-info');
  expect(http.requests.single.headers.containsKey('Authorization'), isFalse);
  http.body = loadFixture('session-response.json')..remove('workspace');
  final submit = find.byKey(const ValueKey('auth-submit-button'));
  await tester.ensureVisible(submit);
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
    expect(store.session?.mode, cloud ? ConnectionMode.cloud : ConnectionMode.selfHosted);
  } else {
    expect(guidance, findsOneWidget);
    expect(http.requests, hasLength(1));
    expect(store.session, isNull);
  }
}
