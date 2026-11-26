import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/presentation/providers.dart';

import '../support/fakes.dart';
import '../support/session_fakes.dart';

class PasswordApi extends SessionApi {
  PasswordApi(
    super.network,
    this.entered,
    this.release,
    this.calls, {
    required super.baseUrl,
    super.accessToken,
    super.mode,
    this.fail = false,
  });
  final Completer<void> entered;
  final Completer<void> release;
  final List<String> calls;
  final bool fail;
  @override
  Future<void> changePassword(PasswordChangeRequest request) async {
    calls.add(authHeaders['Authorization']!);
    entered.complete();
    await release.future;
    if (fail) throw const NetworkException('Lost response');
  }
}

class FailedClearStore extends MemorySessionStore {
  FailedClearStore({super.session});
  bool failOnce = true;
  @override
  Future<void> clearSession() async {
    if (failOnce) {
      failOnce = false;
      throw StateError('Secure storage unavailable');
    }
    await super.clearSession();
  }
}

void main() {
  for (final outcome in ['success', 'network', 'storage']) {
    final fail = outcome == 'network';
    test('password command owns its original root until response, then queued B survives (failure=$outcome)', () async {
      final clock = FakeClock();
      final a = opaque(clock, workspace: true);
      final b = opaque(clock, account: 'b');
      final store = outcome == 'storage' ? FailedClearStore(session: a) : MemorySessionStore(session: a);
      final network = SessionNetwork();
      final entered = Completer<void>();
      final release = Completer<void>();
      final calls = <String>[];
      final container = ProviderContainer(
        overrides: [
          clockProvider.overrideWithValue(clock),
          sessionStoreProvider.overrideWithValue(store),
          apiFactoryProvider.overrideWithValue(
            (url, {accessToken, mode = ConnectionMode.selfHosted}) => PasswordApi(
              network,
              entered,
              release,
              calls,
              baseUrl: url,
              accessToken: accessToken,
              mode: mode,
              fail: fail,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      final controller = container.read(sessionProvider.notifier);
      final captured = container.read(sessionProvider)!;
      final changing = controller.changePassword(
        captured,
        const PasswordChangeRequest(currentPassword: 'old', newPassword: 'new'),
      );
      final observed = outcome == 'success'
          ? changing
          : expectLater(changing, throwsA(fail ? isA<NetworkException>() : isA<StateError>()));
      await entered.future;
      final connecting = controller.connect(b);
      expect(container.read(sessionProvider), same(captured));
      release.complete();
      await observed;
      await connecting;
      expect(calls, ['Bearer access-root-a']);
      expect(container.read(sessionProvider), same(b));
      expect(store.session, same(b));
      await expectLater(
        controller.changePassword(captured, const PasswordChangeRequest(currentPassword: 'old', newPassword: 'new')),
        throwsA(isA<ReauthenticationException>()),
      );
      expect(calls, hasLength(1));
      if (!fail) {
        expect(store.pendingRevocations.every((s) => s.accountCredentials!.response.account.userId != 'a'), true);
      }
    });
  }
}
