import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/presentation/privacy/privacy_controller.dart';
import 'package:memoswish/presentation/providers.dart';

import '../data/auth_account_api_test.dart' show FakeHttp;
import '../support/fakes.dart';
import '../support/session_fakes.dart';

void main() {
  for (final manualRefresh in [false, true]) {
    test(
      'fixed legacy cutoff blocks ${manualRefresh ? 'manual renewal' : 'protected HTTP'} without touching a newer session',
      () async {
        final clock = FakeClock();
        final info = ServerInfo.fromJson({
          ...loadFixture('server-info.json'),
          'mode': 'multi_tenant',
          'opaque_sessions': false,
        });
        final legacy = Session(
          mode: ConnectionMode.selfHosted,
          baseUrl: 'https://learn.example',
          serverInfo: info,
          accessToken: 'legacy-sentinel',
          user: const UserProfile(userId: 'a', tenantId: 'one', displayName: 'A', role: 'member'),
        );
        final http = FakeHttp()..body = loadFixture('feed-page.json');
        final container = ProviderContainer(
          overrides: [
            studyAccessProvider.overrideWithValue(StudyAccess.confirmed),
            sessionStoreProvider.overrideWithValue(MemorySessionStore(session: legacy)),
            clockProvider.overrideWithValue(clock),
            legacyCutoffProvider.overrideWithValue(clock.nowUtc().millisecondsSinceEpoch ~/ 1000 + 1),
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
        final sessions = container.read(sessionProvider.notifier);
        final oldApi = container.read(apiProvider)!;
        if (!manualRefresh) {
          expect((await oldApi.feed()).items, isNotEmpty);
          expect(http.requests.length, 1);
        }
        clock.advance(const Duration(seconds: 1));
        if (manualRefresh) {
          await sessions.refreshSession();
        } else {
          await expectLater(oldApi.feed(), throwsA(isA<LegacyServerException>()));
        }
        expect(container.read(sessionProvider), isNull);
        await sessions.logout(reason: const LegacyServerException('Deadline reached'));
        final b = opaque(clock, account: 'b');
        await sessions.connect(b);
        await expectLater(oldApi.feed(), throwsA(isA<LegacyServerException>()));
        expect(container.read(sessionProvider), same(b));
        expect(http.requests.length, manualRefresh ? 0 : 1);
      },
    );
  }
}
