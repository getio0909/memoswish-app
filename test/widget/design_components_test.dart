import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/presentation/accessibility/motion.dart';
import 'package:memoswish/presentation/feed/widgets/feed_end_card.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/layout/rolling_number.dart';
import 'package:memoswish/presentation/theme.dart';

void main() {
  const style = TextStyle(fontSize: 24);

  Widget number(String text, {bool reduceMotion = false}) => MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: reduceMotion),
      child: Scaffold(
        body: Center(child: RollingNumber(text, style: style)),
      ),
    ),
  );

  testWidgets('a changed count rolls, announces its final value and settles as plain text', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(number('12'));
    expect(find.text('12'), findsOneWidget);

    await tester.pumpWidget(number('19'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('19'), findsNothing);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('9'), findsOneWidget);
    expect(find.bySemanticsLabel('19'), findsOneWidget);

    await tester.pumpAndSettle();
    expect(find.text('19'), findsOneWidget);
    expect(find.text('2'), findsNothing);
    semantics.dispose();
  });

  testWidgets('Reduce Motion shows the new count at once', (tester) async {
    await tester.pumpWidget(number('12', reduceMotion: true));
    await tester.pumpWidget(number('19', reduceMotion: true));
    expect(find.text('19'), findsOneWidget);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('messages show their tone as an icon and keep their action', (tester) async {
    var undone = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildMemoswishTheme(brightness: Brightness.light),
        home: const Scaffold(),
      ),
    );
    final messenger = tester.state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger));
    messenger.showMotionSnackBar(
      SnackBar(
        content: const Text('Saved'),
        action: SnackBarAction(label: 'Undo', onPressed: () => undone++),
      ),
      tone: MessageTone.success,
    );
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.check_circle), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(undone, 1);
    expect(find.text('Saved'), findsNothing);

    messenger.showMotionSnackBar(const SnackBar(content: Text('Offline')), tone: MessageTone.error);
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.error), findsOneWidget);
  });

  testWidgets('the end card scrolls to its actions in short landscape at 200%', (tester) async {
    var reloads = 0;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: Center(
            child: SizedBox(
              width: 568,
              height: 180,
              child: Material(
                child: FeedEndCard(onRefresh: () => reloads++, onPrevious: () {}),
              ),
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    final reload = find.byKey(const ValueKey('reshuffle-feed-button'));
    await tester.ensureVisible(reload);
    await tester.pumpAndSettle();
    await tester.tap(reload);
    expect(reloads, 1);
  });

  testWidgets('the end of the saved cards says that answers upload later', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: Locale('en'),
        home: Material(child: FeedEndCard(offline: true, onRefresh: null, onPrevious: null)),
      ),
    );
    expect(find.textContaining('cards saved on this phone'), findsOneWidget);
  });

  for (final brightness in Brightness.values) {
    test('${brightness.name} text and fills keep their contrast', () {
      final c = buildMemoswishTheme(brightness: brightness).colorScheme;
      for (final (name, foreground, background, minimum) in [
        ('primary', c.primary, c.surface, 4.5),
        ('secondary', c.secondary, c.surface, 4.5),
        ('tertiary', c.tertiary, c.surface, 4.5),
        ('error', c.error, c.surface, 4.5),
        ('metadata', c.onSurfaceVariant, c.surfaceContainerHigh, 4.5),
        ('primary fill', c.onPrimary, c.primary, 4.5),
        ('secondary fill', c.onSecondaryContainer, c.secondaryContainer, 4.5),
        ('due fill', c.onPrimaryContainer, c.primaryContainer, 4.5),
        ('caught-up fill', c.onTertiaryContainer, c.tertiaryContainer, 4.5),
        ('tooltip', c.onInverseSurface, c.inverseSurface, 4.5),
        ('boundary', c.outline, c.surfaceContainerLowest, 3.0),
      ]) {
        expect(contrastRatio(foreground, background), greaterThanOrEqualTo(minimum), reason: name);
      }
    });
  }

  for (final brightness in Brightness.values) {
    testWidgets('the status bar can be read on a $brightness page with a title bar', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildMemoswishTheme(brightness: brightness),
          home: Scaffold(appBar: AppBar(title: const Text('Settings'))),
        ),
      );
      expect(SystemChrome.latestStyle?.statusBarIconBrightness, isNot(brightness));
    });
  }
}
