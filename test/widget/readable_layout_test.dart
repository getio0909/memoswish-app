import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/presentation/feed/reader_screen.dart';
import 'package:memoswish/presentation/feed/widgets/card_view.dart';
import 'package:memoswish/presentation/feed/widgets/code_block.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/providers.dart';

import '../support/fakes.dart';
import '../support/markdown_samples.dart';

void main() {
  for (final entry in hostileMarkdown.entries) {
    testWidgets('${entry.key} renders full fallback in compact card and initial rich reader', (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final base = FeedPage.fromJson(loadFixture('feed-page.json')).items.first;
      final item = FeedItem.fromJson({
        ...base.toJson(),
        'card': {
          ...base.card.toJson(),
          'front': {
            'title': 'Front',
            'blocks': [
              {'type': 'text', 'text': entry.value},
            ],
          },
        },
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [assetRepositoryProvider.overrideWithValue(FakeAssetRepository())],
          child: MaterialApp(
            locale: const Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: LearnCardView(
                item: item,
                isActive: true,
                isFavorite: false,
                muted: false,
                buffering: false,
                onDoubleTap: () {},
                onFlip: (_) {},
                onLongPress: () {},
                onToggleMute: () {},
                onReplay: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(PlainSource), findsOneWidget);
      expect(find.text(entry.value), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('More actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, 'Read full content'));
      await tester.pumpAndSettle();
      expect(find.byType(ReaderScreen), findsOneWidget);
      expect(tester.widget<Switch>(find.byType(Switch)).value, false);
      await tester.scrollUntilVisible(
        find.text(entry.value),
        120,
        scrollable: find
            .descendant(of: find.byKey(const ValueKey('reader-scroll')), matching: find.byType(Scrollable))
            .first,
      );
      expect(find.text(entry.value), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  for (final size in [const Size(320, 568), const Size(568, 320), const Size(1024, 768)]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('compact card and full reader at $size scale $scale retain content and controls', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final item = FeedPage.fromJson(loadFixture('feed-page.json')).items.first;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [assetRepositoryProvider.overrideWithValue(FakeAssetRepository())],
            child: MaterialApp(
              locale: const Locale('en'),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale), disableAnimations: true),
                child: child!,
              ),
              home: Scaffold(
                body: LearnCardView(
                  item: item,
                  isActive: true,
                  isFavorite: false,
                  muted: false,
                  buffering: false,
                  onDoubleTap: () {},
                  onFlip: (_) {},
                  onLongPress: () {},
                  onToggleMute: () {},
                  onReplay: () {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.tap(find.byTooltip('More actions'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ListTile, 'Read full content'));
        await tester.pumpAndSettle();
        expect(find.byType(ReaderScreen), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('Back'),
          120,
          scrollable: find
              .descendant(of: find.byKey(const ValueKey('reader-scroll')), matching: find.byType(Scrollable))
              .first,
        );
        await tester.ensureVisible(find.text('Back'));
        await tester.pumpAndSettle();
        final back = tester.getRect(find.text('Back'));
        expect(back.top, greaterThanOrEqualTo(0));
        expect(back.bottom, lessThanOrEqualTo(size.height));
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('long content on both faces remains selectable in offline plain-source reader', (tester) async {
    tester.view.physicalSize = const Size(568, 320);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final base = FeedPage.fromJson(loadFixture('feed-page.json')).items.first.card;
    final long = List.filled(100, '长内容 Long content').join('\n');
    final card = LearnCard.fromJson({
      ...base.toJson(),
      'front': {
        'title': 'Front',
        'blocks': [
          {'type': 'text', 'text': '$long\nFRONT END'},
        ],
      },
      'back': {
        'title': 'Back',
        'blocks': [
          {'type': 'code', 'language': 'unknown', 'source': '$long\nBACK END'},
        ],
      },
    });
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(home: ReaderScreen(card: card)),
      ),
    );
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(find.byType(SelectionArea), findsOneWidget);
    expect(find.text('$long\nFRONT END'), findsOneWidget);
    await tester.dragUntilVisible(
      find.text('$long\nBACK END'),
      find.byKey(const ValueKey('reader-scroll')),
      const Offset(0, -500),
    );
    expect(find.text('$long\nBACK END'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
