import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/presentation/diagnostics/diagnostic_control.dart';
import 'package:memoswish/presentation/diagnostics/diagnostic_controller.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/layout/setting_row.dart';

import 'diagnostic_reporter_test.dart' show policy, authority;

class AuthorizedDiagnostics extends DiagnosticController {
  bool? selection;
  @override
  DiagnosticStatus build() => DiagnosticStatus(policy: policy, authority: authority());
  @override
  Future<void> setGranted(bool granted) async => selection = granted;
}

void main() {
  testWidgets('diagnostic labels and switch semantics follow locale without rebuilding authorization', (tester) async {
    final controller = AuthorizedDiagnostics();
    final container = ProviderContainer(overrides: [diagnosticControllerProvider.overrideWith(() => controller)]);
    addTearDown(container.dispose);
    final semantics = tester.ensureSemantics();
    for (final locale in ['zh', 'en']) {
      final strings = lookupAppLocalizations(Locale(locale));
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            locale: Locale(locale),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const Scaffold(body: SingleChildScrollView(child: DiagnosticControl())),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(strings.diagnosticTitle), findsOneWidget);
      expect(find.textContaining(strings.diagnosticDescription), findsOneWidget);
      final control = find.byKey(const ValueKey('diagnostic-consent'));
      expect(
        tester.getSemantics(find.byType(SwitchListTile)).label,
        '${strings.diagnosticTitle}\n${strings.diagnosticDescription}\n${strings.diagnosticPolicy('d1')}',
      );
      expect(tester.widget<SettingSwitch>(control).value, true);
      await tester.tap(control);
      expect(controller.selection, false);
      expect(container.read(diagnosticControllerProvider.notifier), same(controller));
    }
    semantics.dispose();
  });
}
