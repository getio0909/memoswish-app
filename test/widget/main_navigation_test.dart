import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/bootstrap.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/layout/main_navigation.dart';
import 'package:memoswish/presentation/layout/paper.dart';
import 'package:memoswish/presentation/theme.dart';

void main() {
  for (final (width, scale) in [(360.0, 1.0), (320.0, 2.0), (800.0, 1.0)]) {
    for (final language in ['en', 'zh']) {
      testWidgets('tabs share one letter size: $language, $width wide, text x$scale', (tester) async {
        tester.view
          ..physicalSize = Size(width, 640)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            locale: Locale(language),
            theme: buildMemoswishTheme(brightness: Brightness.light),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: Scaffold(
              bottomNavigationBar: MainNavigation(selected: MainDestination.study, onSelected: (_) {}),
            ),
          ),
        );
        final tabs = find.byType(NavigationTab);
        final sizes = <double>{};
        for (final tab in tabs.evaluate()) {
          final label = find.descendant(of: find.byWidget(tab.widget), matching: find.byType(RichText));
          // 画出来的高度与排版高度相同，说明没有再被单独缩小。
          expect(tester.getRect(label).height, closeTo(tester.getSize(label).height, .01));
          expect(
            tester.getRect(find.byWidget(tab.widget)).width - tester.getRect(label).width,
            greaterThanOrEqualTo(17.9),
          );
          sizes.add((tab.widget as NavigationTab).fontSize);
        }
        expect(tabs, findsNWidgets(3));
        expect(sizes, hasLength(1));
      });
    }
  }

  testWidgets('the licence list includes the bundled font', (tester) async {
    registerFontLicence();
    final entries = await tester.runAsync(LicenseRegistry.licenses.toList);
    final font = entries!.singleWhere((entry) => entry.packages.contains(paperFont));
    expect(font.paragraphs.map((p) => p.text).join(' '), contains('SIL OPEN FONT LICENSE'));
  });
}
