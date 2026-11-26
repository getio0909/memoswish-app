import 'package:flutter_test/flutter_test.dart';

import '../support/legacy_environment.dart';

void main() {
  for (final suffix in ['E2E_URL', 'E2E_TOKEN', 'AUDIO_OUTPUT_PROFILE']) {
    for (final value in ['', 'PRIVATE_SENTINEL']) {
      for (final coexist in [false, true]) {
        test('runtime input $suffix rejects legacy with empty=${value.isEmpty} and coexist=$coexist', () {
          expect(
            () => rejectLegacyEnvironment({
              'LEARNTOK_$suffix': value,
              if (coexist) 'MEMOSWISH_$suffix': 'PRIVATE_SENTINEL',
            }),
            throwsA(
              isA<StateError>()
                  .having((error) => error.message, 'old name', contains('LEARNTOK_$suffix'))
                  .having((error) => error.message, 'replacement name', contains('MEMOSWISH_$suffix'))
                  .having((error) => error.message, 'private value', isNot(contains('PRIVATE_SENTINEL'))),
            ),
          );
        });
      }
    }
  }
  test('new-only runtime inputs remain usable', () {
    expect(() => rejectLegacyEnvironment({'MEMOSWISH_E2E_URL': 'http://127.0.0.1:8787'}), returnsNormally);
  });
}
