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
        const fallback = 'http://learn.example:8787';
        final configured = cloud ? AppConfig.cloudUrl : AppConfig.serverUrlOverride;
        final url = configured.isEmpty ? fallback : configured;
        final store = MemorySessionStore();
        await store.saveLastServerUrl(fallback);
        final http = FakeHttp()
          ..body = {...loadFixture('server-info.json'), 'protocol_version': '2.10.0', 'mode': 'multi_tenant'};
        final container = ProviderContainer(
          overrides: [
            sessionStoreProvider.overrideWithValue(store),
            editionProvider.overrideWithValue(EditionConfiguration.commercial),
            if (cloud && configured.isEmpty) officialCloudUrlProvider.overrideWithValue(fallback),
            apiFactoryProvider.overrideWithValue(
              (url, {accessToken, mode = ConnectionMode.selfHosted}) => MemoswishApi(
                baseUrl: url,
                accessToken: accessToken,
                mode: mode,
                dio: Dio()..httpClientAdapter = http,
              ),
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
          expect(tester.widget<TextField>(find.byKey(const ValueKey('server-url-field'))).controller!.text, url);
          final button = find.byKey(const ValueKey('connect-button'));
          await tester.ensureVisible(button);
          await tester.tap(button);
        }
        await tester.pumpAndSettle();
        final submit = find.byKey(const ValueKey('auth-submit-button'));
        await tester.ensureVisible(submit);
        await tester.enterText(find.byKey(const ValueKey('password-field')), 'sentinel');
        await tester.ensureVisible(submit);
        await tester.tap(submit);
        await tester.pumpAndSettle();
        expect(
          find.text(locale == 'en' ? 'Use HTTPS to send credentials to a remote server.' : '连接远程服务器时，请使用 HTTPS 传输凭据。'),
          findsOneWidget,
        );
        expect(http.requests.single.uri.toString(), '$url/v1/server-info');
        expect(http.requests.single.headers.containsKey('Authorization'), isFalse);
        expect(store.session, isNull);
      });
    }
  }
}
