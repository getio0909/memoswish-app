import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/settings/usage_screen.dart';

Widget _app(Widget child) => MaterialApp(
  locale: const Locale('en'),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: child),
);

void main() {
  test('usage parsing tolerates older servers and skips malformed metrics', () {
    final parsed = parseUsage({
      'plan': 'self-hosted',
      'period': '2026-12',
      'metrics': [
        {'metric': 'tts_chars', 'used': 1200, 'held': 30, 'limit': 5000},
        {'metric': 'mcp_calls', 'used': 4, 'limit': null},
        {'metric': 'card_writes', 'used': -1, 'limit': 10},
        'not a metric',
      ],
    });
    expect(parsed.period, '2026-12');
    expect(parsed.metrics.map((m) => m.metric), ['tts_chars', 'mcp_calls']);
    expect(parsed.metrics.first.held, 30);
    expect(parsed.metrics.last.held, 0);
    expect(parsed.metrics.last.limit, isNull);
    expect(parseUsage(const {}).metrics, isEmpty);
  });

  testWidgets('usage panel shows each metric with its limit and recovers from a failed load', (tester) async {
    var fail = true;
    await tester.pumpWidget(
      _app(
        UsagePanel(
          load: () async {
            if (fail) throw StateError('offline');
            return {
              'period': '2026-12',
              'metrics': [
                {'metric': 'tts_chars', 'used': 1200, 'held': 30, 'limit': 5000},
                {'metric': 'mcp_calls', 'used': 4, 'limit': null},
              ],
            };
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    final s = await AppLocalizations.delegate.load(const Locale('en'));
    expect(find.text(s.usageUnavailable), findsOneWidget);

    fail = false;
    await tester.tap(find.text(s.retry));
    await tester.pumpAndSettle();
    expect(find.text(s.usagePeriod('December 2026')), findsOneWidget);
    expect(find.text(s.usageTtsChars), findsOneWidget);
    expect(find.text(s.usageOf('1,200', '5,000')), findsOneWidget);
    expect(find.text(s.usageHeld('30')), findsOneWidget);
    expect(find.text(s.usageNoLimit('4')), findsOneWidget);
  });
}
