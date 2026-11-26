import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/presentation/brand_mark.dart';
import 'package:memoswish/presentation/theme.dart';

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('brand mark renders on ${brightness.name} theme', (tester) async {
      final theme = buildMemoswishTheme(brightness: brightness);
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Center(
            child: RepaintBoundary(
              key: const ValueKey('brand-golden'),
              child: ColoredBox(
                color: theme.colorScheme.surface,
                child: const Padding(padding: EdgeInsets.all(12), child: BrandMark(size: 72)),
              ),
            ),
          ),
        ),
      );
      await tester.runAsync(() async {
        await precacheImage(
          const AssetImage('assets/brand/icon.png', package: 'memoswish'),
          tester.element(find.byType(BrandMark)),
        );
      });
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(BrandMark)), const Size(72, 72));
      final image = tester.widget<Image>(find.descendant(of: find.byType(BrandMark), matching: find.byType(Image)));
      expect((image.image as AssetImage).package, 'memoswish');
      final decoration =
          tester
                  .widget<DecoratedBox>(
                    find.descendant(of: find.byType(BrandMark), matching: find.byType(DecoratedBox)),
                  )
                  .decoration
              as BoxDecoration;
      expect((decoration.border! as Border).top.color, theme.colorScheme.outlineVariant);
      await expectLater(
        find.byKey(const ValueKey('brand-golden')),
        matchesGoldenFile('goldens/brand_${brightness.name}.png'),
      );
    });
  }
}
