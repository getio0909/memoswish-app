import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/bootstrap.dart';
import 'package:memoswish/core/config.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('legacy cutoff blocks startup before native identity or credential restoration', () async {
    const legacy = bool.hasEnvironment('LEARNTOK_LEGACY_VERIFY_UNTIL');
    var nativeCalls = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('com.memoswish.app/edition'),
      (_) async {
        nativeCalls++;
        return <String, String>{};
      },
    );
    if (legacy) {
      await expectLater(
        prepareMemoswish(),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'replacement diagnostic',
            contains('LEARNTOK_LEGACY_VERIFY_UNTIL is unsupported. Use MEMOSWISH_LEGACY_VERIFY_UNTIL'),
          ),
        ),
      );
      expect(nativeCalls, 0);
    } else {
      expect(AppConfig.validateEnvironment, returnsNormally);
    }
  });
}
