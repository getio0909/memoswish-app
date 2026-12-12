import 'dart:async';
import 'dart:typed_data';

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

const _public = 'https://example.com/memoswish';
const _custom = 'https://example.com/private';

void main() {
  test('public build address requires an explicit HTTPS base and preserves its prefix', () {
    expect(parsePublicServerUrl(''), isNull);
    expect(parsePublicServerUrl('HTTPS://EXAMPLE.COM/memoswish/'), _public);
    for (final value in [
      'example.com',
      'http://example.com',
      'https:///path',
      'https://example.com:65536',
      'https://user@example.com',
      'https://example.com/?key=value',
      'https://example.com/#section',
      'https://example.com/a/%2e%2e/b',
      'https://example.com/a%2fb',
      'https://exa mple.com',
    ]) {
      expect(parsePublicServerUrl(value), isNull, reason: value);
    }
  });

  testWidgets('onboarding uses the build-time default and leaves fresh manual input empty', (tester) async {
    final store = MemorySessionStore();
    final http = FakeHttp();
    final url = parsePublicServerUrl(const String.fromEnvironment('MEMOSWISH_DEFAULT_SERVER_URL'));
    final c = await _show(tester, store, http, useBuildDefault: true);
    expect(c.read(publicServerUrlProvider), url);
    final field = find.byKey(const ValueKey('server-url-field'));
    if (url != null) {
      expect(field, findsNothing);
      final strings = lookupAppLocalizations(const Locale('en'));
      await tester.tap(find.text(strings.useOwnServer));
      await tester.pumpAndSettle();
    }
    expect(tester.widget<TextField>(field).controller!.text, isEmpty);
    expect(store.lastServerUrl(), isNull);
    expect(http.requests, isEmpty);
  });

  for (final locale in ['en', 'zh']) {
    for (final configured in [false, true]) {
      testWidgets('custom server and offline preview in $locale, public default=$configured', (tester) async {
        final strings = lookupAppLocalizations(Locale(locale));
        final store = MemorySessionStore();
        await store.saveLastServerUrl(_custom);
        final http = FakeHttp();
        await _show(tester, store, http, locale: locale, publicUrl: configured ? _public : null);
        final urlField = find.byKey(const ValueKey('server-url-field'));
        if (configured) {
          expect(find.bySemanticsLabel(strings.usePublicServer(strings.appName)), findsOneWidget);
          expect(urlField, findsNothing);
          await tester.tap(find.bySemanticsLabel(strings.useOwnServer));
          await tester.pumpAndSettle();
        } else {
          expect(find.text(strings.usePublicServer(strings.appName)), findsNothing);
        }
        expect(tester.widget<TextField>(urlField).controller!.text, _custom);
        expect(find.widgetWithText(TextButton, strings.selectDemo), findsOneWidget);
        expect(http.requests, isEmpty);
      });
    }
  }

  testWidgets('a late public discovery cannot replace the selected custom server', (tester) async {
    final strings = lookupAppLocalizations(const Locale('en'));
    final http = _DelayedDiscovery();
    final store = MemorySessionStore();
    await store.saveLastServerUrl(_custom);
    final container = await _show(tester, store, http, publicUrl: _public);
    await tester.tap(find.text(strings.usePublicServer(strings.appName)));
    await tester.pumpAndSettle();
    expect(http.started, isTrue);
    await tester.tap(find.text(strings.useOwnServer));
    await tester.pump();
    http.release.complete();
    await tester.pumpAndSettle();
    expect(container.read(connectControllerProvider).pendingBaseUrl, isNull);
    expect(tester.widget<TextField>(find.byKey(const ValueKey('server-url-field'))).controller!.text, _custom);
    expect(find.byKey(const ValueKey('password-field')), findsNothing);
    expect(http.requests, hasLength(1));
    expect(store.session, isNull);
  });

  for (final (open, hosted) in [(false, false), (false, true), (true, false), (true, true)]) {
    testWidgets('public discovery and account submission preserve the prefix, open=$open hosted=$hosted', (
      tester,
    ) async {
      final strings = lookupAppLocalizations(const Locale('en'));
      final store = MemorySessionStore();
      await store.saveLastServerUrl(_custom);
      final http = _AccountHttp(open: open, hosted: hosted);
      final container = await _show(tester, store, http, publicUrl: _public);
      await tester.tap(find.text(strings.usePublicServer(strings.appName)));
      await tester.pumpAndSettle();
      expect(http.requests.map((r) => r.uri.toString()), ['$_public/v1/server-info', '$_public/v1/privacy/policy']);
      expect(http.requests.every((r) => !r.headers.containsKey('Authorization')), isTrue);
      expect(store.lastServerUrl(), _custom);
      final toggle = find.byKey(const ValueKey('toggle-register-button'));
      expect(toggle, open ? findsOneWidget : findsNothing);
      if (open) {
        await tester.ensureVisible(toggle);
        await tester.tap(toggle);
        await tester.pumpAndSettle();
        if (hosted) {
          await container.read(connectControllerProvider.notifier).register(email: '', password: '', displayName: '');
          expect(http.requests, hasLength(2));
          for (final name in [
            'registration-notice',
            'registration-terms',
            'registration-adult',
            'registration-region',
          ]) {
            final control = find.byKey(ValueKey(name));
            await tester.ensureVisible(control);
            await tester.tap(control);
            await tester.pumpAndSettle();
          }
          await tester.tap(find.text('example-region').last);
          await tester.pumpAndSettle();
        }
        await tester.enterText(find.byKey(const ValueKey('display-name-field')), 'Learner');
      } else {
        await container.read(connectControllerProvider.notifier).register(email: '', password: '', displayName: '');
        expect(http.requests, hasLength(2));
      }
      await tester.enterText(find.byKey(const ValueKey('email-field')), 'learner@example.com');
      await tester.enterText(find.byKey(const ValueKey('password-field')), 'synthetic-password');
      final submit = find.byKey(const ValueKey('auth-submit-button'));
      // 输入后光标保持可见的滚动会与 ensureVisible 冲突；先结束编辑，等同用户点空白处收起键盘。
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(
        http.requests.last.uri.toString(),
        open ? '$_public/v1/auth/sessions/register' : '$_public/v1/auth/sessions',
      );
      final submitted = http.requests.last.data as Map<String, dynamic>;
      if (open && hosted) {
        expect(submitted['consent'], {
          'notice_version': 'notice-v1',
          'terms_version': 'terms-v1',
          'adult_region': 'example-region',
        });
      } else {
        expect(submitted.containsKey('consent'), isFalse);
      }
      expect(http.requests.last.followRedirects, isFalse);
      expect(store.session?.baseUrl, _public);
      expect(store.session?.mode, ConnectionMode.selfHosted);
    });
  }
}

Future<ProviderContainer> _show(
  WidgetTester tester,
  MemorySessionStore store,
  FakeHttp http, {
  String? publicUrl,
  bool useBuildDefault = false,
  String locale = 'en',
}) async {
  final c = ProviderContainer(
    overrides: [
      sessionStoreProvider.overrideWithValue(store),
      if (!useBuildDefault) publicServerUrlProvider.overrideWithValue(publicUrl),
      apiFactoryProvider.overrideWithValue(
        (url, {accessToken, mode = ConnectionMode.selfHosted}) =>
            MemoswishApi(baseUrl: url, accessToken: accessToken, mode: mode, dio: Dio()..httpClientAdapter = http),
      ),
    ],
  );
  addTearDown(c.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: c,
      child: MaterialApp(
        locale: Locale(locale),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const ConnectScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return c;
}

class _AccountHttp extends FakeHttp {
  _AccountHttp({required this.open, required this.hosted});
  final bool open;
  final bool hosted;

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) {
    body = switch (options.uri.path) {
      '/memoswish/v1/server-info' => {
        ...loadFixture('server-info.json'),
        'mode': 'multi_tenant',
        'registration_open': open,
      },
      '/memoswish/v1/privacy/policy' => {...loadFixture('privacy-policy.json'), 'hosted': hosted},
      '/memoswish/v1/auth/sessions' ||
      '/memoswish/v1/auth/sessions/register' => loadFixture('session-response.json')..remove('workspace'),
      _ => throw StateError('Unexpected request path'),
    };
    return super.fetch(options, requestStream, cancelFuture);
  }
}

class _DelayedDiscovery extends FakeHttp {
  final release = Completer<void>();
  bool started = false;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    started = true;
    await release.future;
    body = {...loadFixture('server-info.json'), 'mode': 'multi_tenant'};
    return super.fetch(options, requestStream, cancelFuture);
  }
}
