import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/presentation/feed/widgets/card_pile.dart';
import 'package:memoswish/presentation/feed/widgets/tiktok_viewport.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/layout/paper.dart';

void main() {
  late PageController pages;
  late int current;

  Future<void> open(WidgetTester tester, {int start = 0}) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(360, 700);
    addTearDown(tester.view.reset);
    current = start;
    pages = PageController(initialPage: start);
    addTearDown(pages.dispose);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: StatefulBuilder(
          builder: (context, setState) => TikTokViewport(
            controller: pages,
            pile: true,
            itemCount: 3,
            currentIndex: current,
            onSwipeStarted: () {},
            onSettled: (index, _) => setState(() => current = index),
            itemBuilder: (_, index) => Column(
              key: ValueKey(index),
              children: [
                PileFixed(child: Text('header $index')),
                Expanded(
                  child: PileCard(
                    child: PaperCard(child: Center(child: Text('card $index'))),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('swiping lifts the top card off while the header and the next card stay put', (tester) async {
    await open(tester);
    final header = tester.getTopLeft(find.text('header 0'));
    final card = tester.getCenter(find.text('card 0'));
    final finger = await tester.startGesture(const Offset(300, 500));
    await finger.moveBy(const Offset(0, -30));
    await finger.moveBy(const Offset(0, -200));
    await tester.pump();
    expect(tester.getTopLeft(find.text('header 0')).dy, closeTo(header.dy, .5));
    expect(tester.getCenter(find.text('card 0')).dy, lessThan(card.dy - 150));
    // 下面的一张已经在原位等着。
    expect(tester.getCenter(find.text('card 1')).dy, closeTo(card.dy, 1));
    await finger.up();
    await tester.pumpAndSettle();
    expect(current, 1);
    expect(tester.getCenter(find.text('card 1')), offsetMoreOrLessEquals(card, epsilon: .01));
    expect(tester.getTopLeft(find.text('header 1')).dy, closeTo(header.dy, .01));
  });

  testWidgets('swiping back lays the previous card on top again', (tester) async {
    await open(tester, start: 1);
    final card = tester.getCenter(find.text('card 1'));
    final finger = await tester.startGesture(const Offset(60, 200));
    await finger.moveBy(const Offset(0, 30));
    await finger.moveBy(const Offset(0, 200));
    await tester.pump();
    expect(tester.getCenter(find.text('card 1')).dy, closeTo(card.dy, 1));
    expect(tester.getCenter(find.text('card 0')).dy, lessThan(card.dy));
    await finger.up();
    await tester.pumpAndSettle();
    expect(current, 0);
    expect(tester.getCenter(find.text('card 0')), offsetMoreOrLessEquals(card, epsilon: .01));
  });

  testWidgets('the ribbon drops in when a card is saved and leaves when it is not', (tester) async {
    Future<void> show({required bool saved, bool animate = true}) => tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SavedRibbon(saved: saved, animate: animate),
        ),
      ),
    );
    Offset offset() => tester.widget<AnimatedSlide>(find.byType(AnimatedSlide)).offset;
    await show(saved: false);
    expect(offset(), const Offset(0, -1));
    await show(saved: true);
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pumpAndSettle();
    expect(offset(), Offset.zero);
    await show(saved: false, animate: false);
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('blue rules fill only the empty rest of a card', (tester) async {
    Future<Size> show(double content) async {
      await tester.pumpWidget(
        Align(
          alignment: Alignment.topLeft,
          child: SingleChildScrollView(
            child: MaterialApp(
              home: Align(
                alignment: Alignment.topLeft,
                heightFactor: 1,
                child: RuledRest(minHeight: 300, child: SizedBox(width: 100, height: content)),
              ),
            ),
          ),
        ),
      );
      return tester.getSize(find.byType(RuledRest));
    }

    expect(await show(80), const Size(100, 300));
    expect(
      find.byType(RuledRest),
      paints
        ..line()
        ..line(),
    );
    expect(await show(300), const Size(100, 300));
    expect(find.byType(RuledRest), paintsNothing);
  });
}
