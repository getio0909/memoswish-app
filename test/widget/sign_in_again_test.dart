import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/presentation/connect/connect_controller.dart';
import 'package:memoswish/presentation/connect/connect_screen.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/providers.dart';

import '../support/fakes.dart';
import '../support/session_fakes.dart';

class _Expired extends SessionNotice {
  @override
  MemoswishException? build() => const ReauthenticationException('Account session expired');
}

class _Unconfirmed extends SessionNotice {
  @override
  MemoswishException? build() => const SessionRevocationException('Remote revocation unconfirmed');
}

void main() {
  testWidgets('an unconfirmed sign-out is explained apart from the server address box', (tester) async {
    final store = MemorySessionStore();
    await store.saveLastServerUrl('https://learn.example');
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(store),
          sessionNoticeProvider.overrideWith(_Unconfirmed.new),
        ],
        child: const MaterialApp(
          locale: Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: ConnectScreen(),
        ),
      ),
    );
    await tester.pump();
    final notice = find.byKey(const ValueKey('connect-error'));
    expect(notice, findsOneWidget);
    expect(find.descendant(of: notice, matching: find.textContaining('signed out on this device')), findsOneWidget);
    expect(find.textContaining('signed out on this device'), findsOneWidget);
  });

  testWidgets('an expired sign-in returns to the form of the same server and explains itself', (tester) async {
    final clock = FakeClock();
    final network = SessionNetwork();
    final store = MemorySessionStore();
    await store.saveLastServerUrl('https://learn.example');
    final container = ProviderContainer(
      overrides: [
        sessionStoreProvider.overrideWithValue(store),
        clockProvider.overrideWithValue(clock),
        sessionNoticeProvider.overrideWith(_Expired.new),
        apiFactoryProvider.overrideWithValue(
          (url, {accessToken, mode = ConnectionMode.selfHosted}) =>
              SessionApi(network, baseUrl: url, accessToken: accessToken, mode: mode),
        ),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          locale: Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: ConnectScreen(),
        ),
      ),
    );
    await settleUntil(tester, () => find.byKey(const ValueKey('email-field')).evaluate().isNotEmpty);
    expect(find.byKey(const ValueKey('email-field')), findsOneWidget);
    expect(find.byKey(const ValueKey('server-url-field')), findsNothing);
    expect(find.textContaining('Please sign in again.'), findsOneWidget);
    // 没有政策页面的服务器不显示打不开的链接。
    expect(find.byKey(const ValueKey('privacy-policy-link')), findsNothing);
    expect(find.byKey(const ValueKey('privacy-terms-link')), findsNothing);
  });

  testWidgets('an expired sign-in to your own server never moves on to the public server', (tester) async {
    final store = MemorySessionStore();
    await store.saveLastServerUrl('https://own.example');
    final opened = <String>[];
    final container = ProviderContainer(
      overrides: [
        sessionStoreProvider.overrideWithValue(store),
        publicServerUrlProvider.overrideWithValue('https://public.example'),
        sessionNoticeProvider.overrideWith(_Expired.new),
        authRepositoryProvider.overrideWithValue(_Unreachable(opened)),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          locale: Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: ConnectScreen(),
        ),
      ),
    );
    final address = find.byKey(const ValueKey('server-url-field'));
    await settleUntil(tester, () => opened.isNotEmpty && address.evaluate().isNotEmpty);
    // 连不上时停在原来的地址上，可以直接重试。
    expect(find.descendant(of: address, matching: find.text('https://own.example')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('connect-button')));
    await tester.tap(find.byKey(const ValueKey('connect-button')));
    await settleUntil(tester, () => opened.length > 1);
    expect(opened.toSet(), {'https://own.example'});
  });
}

class _Unreachable extends Fake implements AuthRepository {
  _Unreachable(this.opened);
  final List<String> opened;
  @override
  Future<ServerInfo> fetchServerInfo(String baseUrl) async {
    opened.add(baseUrl);
    throw const NetworkException('Connection refused');
  }
}
