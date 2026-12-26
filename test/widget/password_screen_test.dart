import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/presentation/account/password_screen.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/providers.dart';

import '../support/fakes.dart';

class FormApi extends MemoswishApi {
  FormApi(this.requests, this.release) : super(baseUrl: 'https://learn.invalid');
  final List<bool> requests;
  final Completer<void> release;
  @override
  Future<PasswordRequestAccepted> requestPasswordVerification(
    PasswordVerificationRequest request, {
    bool resend = false,
  }) async {
    requests.add(resend);
    await release.future;
    return const PasswordRequestAccepted(accepted: true);
  }

  @override
  Future<PasswordRequestAccepted> requestPasswordReset(PasswordEmailRequest request) async =>
      const PasswordRequestAccepted(accepted: true);

  @override
  Future<void> verifyPasswordEmail(PasswordChallengeRequest request) async =>
      throw const ApiException(statusCode: 401, code: 'invalid', message: 'token-sentinel');
}

void main() {
  testWidgets('password ARB locale changes preserve entered email and expose labelled actions', (tester) async {
    final semantics = tester.ensureSemantics();
    try {
      Widget app(Locale locale) => ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(MemorySessionStore()),
          clockProvider.overrideWithValue(FakeClock()),
        ],
        child: MaterialApp(
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const PasswordScreen(baseUrl: 'https://learn.invalid'),
        ),
      );
      await tester.pumpWidget(app(const Locale('en')));
      await tester.pumpAndSettle();
      expect(find.text('Forgot password'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('password-email')), 'retained@example.invalid');
      expect(find.bySemanticsLabel('Send me a code'), findsOneWidget);
      await tester.pumpWidget(app(const Locale('zh')));
      await tester.pumpAndSettle();
      expect(find.text('忘记密码'), findsOneWidget);
      expect(find.text('retained@example.invalid'), findsOneWidget);
      expect(find.bySemanticsLabel('发送验证码'), findsOneWidget);
      expect(tester.takeException(), isNull);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('a server that cannot send email never asks for a code before signing in', (tester) async {
    ServerInfo info(String protocol, List<String> features) =>
        ServerInfo.fromJson({...loadFixture('server-info.json'), 'protocol_version': protocol, 'features': features});
    for (final (server, form) in [
      (info('2.42.0', const []), false),
      (info('2.42.0', const ['password-email-v1']), true),
      (info('2.41.0', const []), true),
    ]) {
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            sessionStoreProvider.overrideWithValue(MemorySessionStore()),
            clockProvider.overrideWithValue(FakeClock()),
          ],
          child: MaterialApp(
            locale: const Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: PasswordScreen(baseUrl: 'https://learn.invalid', sendsEmail: server.sendsPasswordEmail),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('password-reset-send')), form ? findsOneWidget : findsNothing);
      expect(find.textContaining('can’t send email'), form ? findsNothing : findsOneWidget);
    }
  });

  testWidgets('asking for a reset code says that only a verified email gets one', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(MemorySessionStore()),
          clockProvider.overrideWithValue(FakeClock()),
          apiFactoryProvider.overrideWithValue(
            (_, {accessToken, mode = ConnectionMode.selfHosted}) => FormApi([], Completer<void>()),
          ),
        ],
        child: const MaterialApp(
          locale: Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: PasswordScreen(baseUrl: 'https://learn.invalid', sendsEmail: true),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Only an email you verified earlier gets a code'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('password-email')), 'learner@example.invalid');
    await tester.tap(find.byKey(const ValueKey('password-reset-send')));
    await tester.pumpAndSettle();
    final notice = tester.widget<Text>(find.byKey(const ValueKey('password-notice'))).data!;
    expect(notice, contains('If nothing comes, it was never verified'));
  });

  testWidgets('password form handles loading, explicit resend, expiry and large text without leaking credentials', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final requests = <bool>[];
    final release = Completer<void>();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(MemorySessionStore()),
          clockProvider.overrideWithValue(FakeClock()),
          apiFactoryProvider.overrideWithValue(
            (url, {accessToken, mode = ConnectionMode.selfHosted}) => FormApi(requests, release),
          ),
        ],
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: const PasswordScreen(baseUrl: 'https://learn.invalid'),
        ),
      ),
    );
    await tester.enterText(find.byKey(const ValueKey('password-email')), 'user@example.invalid');
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('password-current')),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(find.byKey(const ValueKey('password-current')), 'password-sentinel');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('password-verify-send')),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.byKey(const ValueKey('password-verify-send')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('password-verify-send')));
    await tester.pump();
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    release.complete();
    await tester.pumpAndSettle();
    expect(requests, [false]);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('password-verify-send')),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.byKey(const ValueKey('password-verify-send')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('password-verify-send')));
    await tester.pumpAndSettle();
    expect(requests, [false, true]);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('password-verify-code')),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(find.byKey(const ValueKey('password-verify-code')), 'token-sentinel');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('password-verify-confirm')),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.byKey(const ValueKey('password-verify-confirm')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('password-verify-confirm')));
    await tester.pumpAndSettle();
    final notice = tester.widget<Text>(find.byKey(const ValueKey('password-notice')));
    expect(notice.data, isNot(contains('sentinel')));
    expect(tester.takeException(), isNull);
  });
}
