import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/presentation/providers.dart';

import '../support/fakes.dart';
import '../support/session_fakes.dart';

Future<Object?> observe(Future<void> command) async {
  try {
    await command;
    return null;
  } catch (error) {
    return error;
  }
}

void main() {
  for (final everywhere in [false, true]) {
    for (final persistent in [false, true]) {
      test('queued cancellation retries compensation everywhere=$everywhere persistent=$persistent', () async {
        final clock = FakeClock();
        final store = MemorySessionStore();
        final network = SessionNetwork();
        final entered = Completer<void>();
        final release = Completer<void>();
        var revoked = false;
        final container = ProviderContainer(
          overrides: [
            clockProvider.overrideWithValue(clock),
            sessionStoreProvider.overrideWithValue(store),
            apiFactoryProvider.overrideWithValue(
              (baseUrl, {accessToken, mode = ConnectionMode.selfHosted}) => RetriedRevocationApi(
                network,
                persistent,
                () => revoked = true,
                baseUrl: baseUrl,
                accessToken: accessToken,
                mode: mode,
              ),
            ),
          ],
        );
        addTearDown(container.dispose);
        container.read(sessionResourcesProvider).register(() {
          if (!entered.isCompleted) entered.complete();
          return release.future;
        });
        final controller = container.read(sessionProvider.notifier);
        final preceding = controller.logout();
        await entered.future;
        var valid = true;
        final connecting = observe(controller.connect(opaque(clock, account: 'b'), stillValid: () => valid));
        valid = false;
        final logout = observe(controller.logout(everywhere: everywhere));
        release.complete();
        await preceding;
        expect(await connecting, isA<NetworkException>());
        expect(await logout, persistent ? isA<NetworkException>() : isNull);
        expect(network.revocations, [('Bearer access-root-b', false), ('Bearer access-root-b', everywhere)]);
        expect(revoked, !persistent);
        expect(store.session, isNull);
        expect(container.read(sessionProvider), isNull);
        expect(container.read(sessionNoticeProvider), persistent ? isA<SessionRevocationException>() : isNull);
      });
    }
  }
}

class RetriedRevocationApi extends SessionApi {
  RetriedRevocationApi(
    super.network,
    this.persistent,
    this.revoked, {
    required super.baseUrl,
    super.accessToken,
    super.mode,
  });
  final bool persistent;
  final void Function() revoked;
  @override
  Future<void> revokeSession({bool everywhere = false}) async {
    network.revocationError = network.revocations.isEmpty || persistent ? const NetworkException('Offline') : null;
    await super.revokeSession(everywhere: everywhere);
    revoked();
  }
}
