import 'dart:ui' show SemanticsAction, SemanticsActionEvent;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/presentation/accessibility/study_actions.dart';
import 'package:memoswish/presentation/feed/reader_screen.dart';
import 'package:memoswish/presentation/feed/widgets/card_view.dart';
import 'package:memoswish/presentation/providers.dart';

import '../support/fakes.dart';

void main() {
  testWidgets('shared card buttons and shortcuts invoke captured actions once, reader is offline', (tester) async {
    final calls = <String>[];
    final item = FeedPage.fromJson(loadFixture('feed-page.json')).items.first;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [assetRepositoryProvider.overrideWithValue(FakeAssetRepository())],
        child: MaterialApp(
          home: Scaffold(
            body: LearnCardView(
              item: item,
              isActive: true,
              isFavorite: false,
              muted: false,
              buffering: false,
              onDoubleTap: () => calls.add('favorite'),
              onFlip: (_) => calls.add('flip'),
              onLongPress: () => calls.add('explain'),
              onToggleMute: () => calls.add('mute'),
              onReplay: () => calls.add('replay'),
              onPrevious: () => calls.add('previous'),
              onNext: () => calls.add('next'),
              onHide: () => calls.add('hide'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final pair in [
      (LogicalKeyboardKey.keyF, 'flip'),
      (LogicalKeyboardKey.keyS, 'favorite'),
      (LogicalKeyboardKey.keyE, 'explain'),
      (LogicalKeyboardKey.keyH, 'hide'),
      (LogicalKeyboardKey.arrowUp, 'previous'),
      (LogicalKeyboardKey.arrowDown, 'next'),
    ]) {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyEvent(pair.$1);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      await tester.pumpAndSettle();
      expect(calls.where((call) => call == pair.$2), hasLength(1));
    }
    await tester.tap(find.byTooltip('重点'));
    await tester.pump();
    final burst = tester.widget<Positioned>(find.byKey(const ValueKey('heart-1')));
    final cardSize = tester.getSize(find.byType(LearnCardView));
    expect(burst.left, cardSize.width / 2 - 48);
    expect(burst.top, cardSize.height / 2 - 48);
    await tester.pumpAndSettle();
    expect(calls.where((call) => call == 'favorite'), hasLength(2));
    await tester.tap(find.byTooltip('更多操作'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, '阅读完整内容'));
    await tester.pumpAndSettle();
    expect(find.byType(ReaderScreen), findsOneWidget);
    expect(calls.where((call) => call == 'explain'), hasLength(1));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    expect(calls.where((call) => call == 'favorite'), hasLength(2));
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(ReaderScreen), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('typing, key repeat and modal focus cannot activate card shortcuts', (tester) async {
    var calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StudyActionScope(
            callbacks: {StudyAction.favorite: () => calls++},
            child: const Column(children: [TextField(autofocus: true), Text('Content')]),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 's');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.keyS);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    expect(calls, 0);
  });

  testWidgets('inactive card has no reachable controls or private semantics', (tester) async {
    final handle = tester.ensureSemantics();

    final item = FeedPage.fromJson(loadFixture('feed-page.json')).items.first;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [assetRepositoryProvider.overrideWithValue(FakeAssetRepository())],
        child: MaterialApp(
          home: Scaffold(
            body: LearnCardView(
              item: item,
              isActive: false,
              isFavorite: false,
              muted: false,
              buffering: false,
              onDoubleTap: () => fail('Inactive action'),
              onFlip: (_) => fail('Inactive flip'),
              onLongPress: () => fail('Inactive explanation'),
              onToggleMute: () {},
              onReplay: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(item.card.front.title), findsNothing);
    final focusable = tester
        .widgetList<Focus>(find.byType(Focus))
        .where((focus) => focus.focusNode?.hasPrimaryFocus == true);
    expect(focusable, isEmpty);
    handle.dispose();
  });

  testWidgets('visible controls meet target and label guidelines and semantics activation works', (tester) async {
    final handle = tester.ensureSemantics();

    var calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: StudyActionButton(label: 'Favorite', icon: Icons.favorite, onPressed: () => calls++),
          ),
        ),
      ),
    );
    expect(tester.getSize(find.byType(IconButton)).shortestSide, greaterThanOrEqualTo(48));
    expect((await androidTapTargetGuideline.evaluate(tester)).passed, true);
    expect((await labeledTapTargetGuideline.evaluate(tester)).passed, true);
    final node = tester.getSemantics(find.byType(IconButton));
    tester.binding.performSemanticsAction(
      SemanticsActionEvent(viewId: tester.view.viewId, nodeId: node.id, type: SemanticsAction.tap),
    );
    expect(calls, 1);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(calls, 2);
    handle.dispose();
  });
}
