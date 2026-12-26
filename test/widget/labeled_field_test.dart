import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/layout/labeled_field.dart';
import 'package:memoswish/presentation/theme.dart';

void main() {
  test('no box in the app uses a label that floats when tapped', () {
    final offenders = [
      for (final file in Directory('lib').listSync(recursive: true).whereType<File>())
        if (file.path.endsWith('.dart') &&
            RegExp(r'\b(labelText|helperText|errorText):|\bfloatingLabel').hasMatch(file.readAsStringSync()))
          file.path,
    ];
    expect(offenders, isEmpty, reason: 'Use LabeledField, or hintText in a search box.');
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('the label stays put when the box is tapped, filled and refused, scale=$scale', (tester) async {
      final semantics = tester.ensureSemantics();
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      String? error;
      late StateSetter update;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildMemoswishTheme(brightness: Brightness.light),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                update = setState;
                return LabeledField(
                  label: 'Public name',
                  helper: 'People see this next to your decks.',
                  error: error,
                  child: TextField(
                    controller: controller,
                    decoration: const InputDecoration(hintText: 'Paper Kite'),
                  ),
                );
              },
            ),
          ),
        ),
      );
      final label = find.text('Public name');
      final box = find.byType(EditableText);
      final before = (tester.getRect(label), tester.getRect(box));
      final style = tester.renderObject<RenderBox>(label).size;
      void unmoved() {
        expect((tester.getRect(label), tester.getRect(box)), before);
        expect(tester.renderObject<RenderBox>(label).size, style);
      }

      expect(tester.getSize(find.byType(TextField)).height, greaterThanOrEqualTo(48));
      // 点名称也能开始填写。
      await tester.tap(label);
      await tester.pumpAndSettle();
      expect(tester.widget<EditableText>(box).focusNode.hasFocus, isTrue);
      unmoved();
      await tester.enterText(box, 'Mia');
      await tester.pumpAndSettle();
      unmoved();
      // 名称、框和框下的说明左边对齐。
      final left = tester.getTopLeft(find.byType(TextField)).dx;
      expect(tester.getTopLeft(label).dx, left);
      expect(tester.getTopLeft(find.text('People see this next to your decks.')).dx, left);
      update(() => error = 'That name is taken.');
      await tester.pumpAndSettle();
      unmoved();
      expect(tester.getTopLeft(find.text('That name is taken.')).dx, left);
      expect(find.text('People see this next to your decks.'), findsNothing);
      final node = tester.getSemantics(find.byType(TextField));
      expect(node.label, contains('Public name'));
      semantics.dispose();
    });
  }

  testWidgets('the Next key on a password goes to the next box, not to the show button', (tester) async {
    final password = TextEditingController();
    addTearDown(password.dispose);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Column(
            children: [
              PasswordField(
                fieldKey: const ValueKey('password'),
                label: 'Password',
                controller: password,
                textInputAction: TextInputAction.next,
              ),
              const LabeledField(
                label: 'Name',
                child: TextField(key: ValueKey('name')),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.showKeyboard(find.byKey(const ValueKey('password')));
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pumpAndSettle();
    final name = tester.state<EditableTextState>(
      find.descendant(of: find.byKey(const ValueKey('name')), matching: find.byType(EditableText)),
    );
    expect(name.widget.focusNode.hasPrimaryFocus, isTrue);
    expect(tester.testTextInput.isVisible, isTrue);
  });
}
