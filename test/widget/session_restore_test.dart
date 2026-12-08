import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/app.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/data/storage/prefs_stores.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/l10n/localization.dart';
import 'package:memoswish/presentation/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fakes.dart';

String testError(Object error) => localizedError(lookupAppLocalizations(const Locale('zh')), error);

void main() {
  for (final version in ['1.1.0', '3.0.0']) {
    for (final authenticated in [false, true]) {
      testWidgets(
        'restoring $version ${authenticated ? 'authenticated' : 'single-user'} session rejects it before API access',
        (tester) async {
          final json = loadFixture('server-info.json');
          json['protocol_version'] = version;
          if (authenticated) json['mode'] = 'multi_tenant';
          final session = Session(
            mode: ConnectionMode.selfHosted,
            baseUrl: 'http://127.0.0.1:8787',
            serverInfo: ServerInfo.fromJson(json),
            accessToken: authenticated ? 'saved-token' : null,
          );
          SharedPreferences.setMockInitialValues({PrefsKeys.session: jsonEncode(session.toJson())});
          final prefs = await SharedPreferences.getInstance();
          var apiCalls = 0;
          final container = ProviderContainer(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              apiFactoryProvider.overrideWithValue((url, {accessToken, mode = ConnectionMode.selfHosted}) {
                apiCalls++;
                throw StateError('Incompatible sessions must never create an API client');
              }),
            ],
          );
          addTearDown(container.dispose);
          expect(container.read(sessionProvider), isNull);
          expect(container.read(apiProvider), isNull);
          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: const MaterialApp(home: RootGate()),
            ),
          );
          await tester.pump();
          expect(find.text(testError(const IncompatibleServerException('protocol mismatch'))), findsOneWidget);
          expect(find.byKey(const ValueKey('connect-button')), findsOneWidget);
          expect(prefs.containsKey(PrefsKeys.session), isFalse);
          expect(apiCalls, 0);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  test('compatible persisted session restores without network and remains saved', () async {
    final session = Session(
      mode: ConnectionMode.selfHosted,
      baseUrl: 'http://127.0.0.1:8787',
      serverInfo: ServerInfo.fromJson(loadFixture('server-info.json')),
    );
    SharedPreferences.setMockInitialValues({PrefsKeys.session: jsonEncode(session.toJson())});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(overrides: [sharedPreferencesProvider.overrideWithValue(prefs)]);
    addTearDown(container.dispose);
    expect(container.read(sessionProvider)?.serverInfo.protocolMajor, 2);
    expect(prefs.containsKey(PrefsKeys.session), isTrue);
  });
}
