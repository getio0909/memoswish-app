import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/presentation/accessibility/motion.dart';
import 'package:memoswish/presentation/content/card_editor.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';

void main() {
  test('a card deleted elsewhere is named as deleted, not as a mistake in the form', () {
    final s = lookupAppLocalizations(const Locale('en'));
    expect(
      contentErrorText(s, const ApiException(statusCode: 404, code: 'not_found', message: 'resource not found')),
      s.contentGone,
    );
    expect(
      contentErrorText(s, const ApiException(statusCode: 400, code: 'bad_request', message: 'invalid')),
      s.contentError,
    );
  });

  testWidgets('a short message can stay clear of the buttons at the bottom', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () =>
                    ScaffoldMessenger.of(context).showMotionSnackBar(const SnackBar(content: Text('Added')), above: 56),
                child: const Text('Show'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Show'));
    await tester.pumpAndSettle();
    final message = tester.getRect(find.ancestor(of: find.text('Added'), matching: find.byType(Material)).first);
    expect(message.bottom, lessThanOrEqualTo(600 - 56));
  });
}
