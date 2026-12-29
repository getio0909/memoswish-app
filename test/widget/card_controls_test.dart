import 'dart:ui' show SemanticsAction, SemanticsActionEvent;

import 'package:flutter/gestures.dart' show kDoubleTapTimeout;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/presentation/accessibility/motion.dart';
import 'package:memoswish/presentation/accessibility/motion_dropdown.dart';
import 'package:memoswish/presentation/feed/widgets/card_view.dart';
import 'package:memoswish/presentation/feed/widgets/code_block.dart';
import 'package:memoswish/presentation/feed/widgets/command_examples.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/layout/paper.dart';
import 'package:memoswish/presentation/privacy/privacy_controller.dart';

import '../support/fakes.dart';

void main() {
  for (final (disableAnimations, reduceMotion, enableWhileOpen) in [
    (true, false, false),
    (false, true, false),
    (true, false, true),
    (false, true, true),
  ]) {
    testWidgets('More respects motion flags: disableAnimations=$disableAnimations '
        'reduceMotion=$reduceMotion enableWhileOpen=$enableWhileOpen', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue = FakeAccessibilityFeatures(
        disableAnimations: !enableWhileOpen && disableAnimations,
        reduceMotion: !enableWhileOpen && reduceMotion,
      );
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: LearnCardView(
                item: testPage(1).items.first,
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
      final more = find.byTooltip('更多操作');
      final context = tester.element(more);
      expect(MediaQuery.disableAnimationsOf(context), !enableWhileOpen && disableAnimations);
      expect(tester.platformDispatcher.accessibilityFeatures.reduceMotion, !enableWhileOpen && reduceMotion);

      await tester.tap(more);
      await tester.pump();
      final heading = find.text('更多操作');
      final route = ModalRoute.of(tester.element(heading))!;
      if (enableWhileOpen) {
        expect(route.transitionDuration, greaterThan(Duration.zero));
        expect(route.reverseTransitionDuration, greaterThan(Duration.zero));
        await tester.pumpAndSettle();
        tester.platformDispatcher.accessibilityFeaturesTestValue = FakeAccessibilityFeatures(
          disableAnimations: disableAnimations,
          reduceMotion: reduceMotion,
        );
        await tester.pump();
      } else {
        expect(route.transitionDuration, Duration.zero);
        expect(route.reverseTransitionDuration, Duration.zero);
      }
      expect(route.animation!.isCompleted, isTrue);
      expect(heading.hitTestable(), findsOneWidget);

      if (enableWhileOpen && reduceMotion) {
        await tester.binding.handlePopRoute();
      } else {
        await tester.tap(find.byType(CloseButton));
      }
      await tester.pump();
      expect(find.byType(BottomSheet, skipOffstage: false), findsNothing);
      expect(more.hitTestable(), findsOneWidget);
    });
  }

  testWidgets('the back can mark a card as forgotten, undo it, and starts clean on the next visit', (tester) async {
    final marks = <bool>[];
    var accepted = true;
    Widget view({required bool active, bool compact = false}) => ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          body: LearnCardView(
            item: testPage(1).items.first,
            isActive: active,
            isFavorite: false,
            muted: false,
            buffering: false,
            compact: compact,
            onDoubleTap: () {},
            onFlip: (_) {},
            onLongPress: () {},
            onRecallFailed: (failed) {
              marks.add(failed);
              return accepted;
            },
            onToggleMute: () {},
            onReplay: () {},
          ),
        ),
      ),
    );
    bool selected() => tester
        .widgetList<Semantics>(
          find.descendant(of: find.byKey(const ValueKey('recall-failed')), matching: find.byType(Semantics)),
        )
        .map((widget) => widget.properties.selected)
        .nonNulls
        .single;

    await tester.pumpWidget(view(active: true));
    expect(find.byKey(const ValueKey('recall-failed')), findsNothing);
    await tester.tap(find.byTooltip('翻转'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('没记住'));
    await tester.pumpAndSettle();
    expect(marks, [true]);
    expect(selected(), isTrue);
    await tester.tap(find.byTooltip('撤销“没记住”'));
    await tester.pumpAndSettle();
    expect(selected(), isFalse);

    // 浏览已经结束时宿主拒绝标记，按钮保持未选中。
    accepted = false;
    await tester.tap(find.text('没记住'));
    await tester.pumpAndSettle();
    expect(marks, [true, false, true]);
    expect(selected(), isFalse);

    accepted = true;
    await tester.tap(find.text('没记住'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(view(active: false));
    await tester.pumpWidget(view(active: true, compact: true));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('翻转'));
    await tester.pumpAndSettle();
    // 横屏时两个回答也直接显示，不藏在菜单里。
    await tester.tap(find.byTooltip('没记住，尽快再复习'));
    await tester.pumpAndSettle();
    expect(marks.last, isTrue);
  });

  testWidgets('both answers on the back move on, and an often forgotten card suggests rewriting it', (tester) async {
    final marks = <bool>[];
    var next = 0, edits = 0, flips = <bool>[];
    final source = testPage(1).items.first;
    Widget view(int lapses) => ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          body: LearnCardView(
            key: ValueKey(lapses),
            item: FeedItem(slot: source.slot, reason: source.reason, card: source.card, lapses: lapses),
            isActive: true,
            isFavorite: false,
            muted: false,
            buffering: false,
            onDoubleTap: () {},
            onFlip: flips.add,
            onLongPress: () {},
            onNext: () => next++,
            onEdit: () => edits++,
            onRecallFailed: (failed) {
              marks.add(failed);
              return true;
            },
            onToggleMute: () {},
            onReplay: () {},
          ),
        ),
      ),
    );
    await tester.pumpWidget(view(4));
    expect(find.text('记住了'), findsNothing);
    await tester.tap(find.byTooltip('翻转'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('often-forgotten')), findsNothing);
    await tester.tap(find.text('记住了'));
    await tester.pumpAndSettle();
    // 记住了与上滑相同，不多报一次信号。
    expect(next, 1);
    expect(marks, isEmpty);
    await tester.tap(find.text('没记住'));
    await tester.pumpAndSettle();
    expect(next, 2);
    expect(marks, [true]);

    await tester.tap(find.byTooltip('更多操作'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('翻回正面'));
    await tester.pumpAndSettle();
    expect(flips, [true, false]);

    await tester.pumpWidget(view(5));
    await tester.tap(find.byTooltip('翻转'));
    await tester.pumpAndSettle();
    expect(find.textContaining('你忘过 5 次'), findsOneWidget);
    await tester.ensureVisible(find.widgetWithText(TextButton, '修改卡片'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, '修改卡片'));
    // 卡片也接受双击，单击要等双击的时限过去。
    await tester.pump(kDoubleTapTimeout);
    expect(edits, 1);
  });

  testWidgets('native Reduce Motion opens dropdowns and pages without transition frames', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(reduceMotion: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    String? selection;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Column(
              children: [
                MotionDropdown<String>(
                  value: 'first',
                  items: const [
                    DropdownMenuItem(value: 'first', child: Text('First option')),
                    DropdownMenuItem(value: 'second', child: Text('Second option')),
                  ],
                  onChanged: (value) => selection = value,
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).push(
                    motionPageRoute<void>(
                      context,
                      builder: (_) => Scaffold(appBar: AppBar(title: const Text('Destination'))),
                    ),
                  ),
                  child: const Text('Open page'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    Future<void> verifyOpen(Finder target) async {
      await tester.pump();
      final route = ModalRoute.of(tester.element(target))!;
      expect(route.transitionDuration, Duration.zero);
      expect(route.reverseTransitionDuration, Duration.zero);
      expect(route.animation!.isCompleted, isTrue);
    }

    await tester.tap(find.text('First option'));
    final second = find.widgetWithText(CheckedPopupMenuItem<String>, 'Second option');
    await verifyOpen(second);
    await tester.tap(second);
    await tester.pump();
    expect(second, findsNothing);
    expect(selection, 'second');

    await tester.tap(find.text('Open page'));
    final destination = find.text('Destination');
    await verifyOpen(destination);
    await tester.tap(find.byType(BackButton));
    await tester.pump();
    expect(destination, findsNothing);
  });

  for (final semantics in [false, true]) {
    testWidgets('portrait study actions activate once with semantics=$semantics', (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final calls = <String>[];
      var current = true;
      final item = testPage(1).items.first;
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: LearnCardView(
                item: item,
                isActive: true,
                isFavorite: true,
                muted: false,
                buffering: false,
                canInteract: () => current,
                onFlip: (_) => calls.add('flip'),
                onDoubleTap: () => calls.add('favorite'),
                onLongPress: () => calls.add('explain'),
                onToggleMute: () => calls.add('mute'),
                onReplay: () => calls.add('replay'),
                onPrevious: () => calls.add('prev'),
                onNext: () => calls.add('next'),
                onHide: () => calls.add('hide'),
                onReaderOpened: () {
                  calls.add('open');
                  return () => calls.add('close');
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> activate(Finder finder) async {
        await tester.ensureVisible(finder);
        if (semantics) {
          tester.binding.performSemanticsAction(
            SemanticsActionEvent(
              viewId: tester.view.viewId,
              nodeId: tester
                  .getSemantics(
                    finder.evaluate().single.widget is Tooltip
                        ? find.descendant(of: finder, matching: find.byType(TextButton))
                        : finder,
                  )
                  .id,
              type: SemanticsAction.tap,
            ),
          );
        } else {
          await tester.tap(finder);
        }
        await tester.pumpAndSettle();
      }

      await activate(find.byTooltip('翻转'));
      await activate(find.byTooltip('收藏'));
      for (final label in ['上一张', '下一张', '要点整理', '静音', '重播', '隐藏卡片']) {
        await activate(find.byTooltip('更多操作'));
        final row = find.widgetWithText(ListTile, label);
        expect(tester.getSize(row).height, greaterThanOrEqualTo(48));
        await activate(row);
      }
      await activate(find.byTooltip('更多操作'));
      await activate(find.widgetWithText(ListTile, '阅读完整内容'));
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(calls, ['flip', 'favorite', 'prev', 'next', 'explain', 'mute', 'replay', 'hide', 'open', 'close']);
      await activate(find.byTooltip('更多操作'));
      current = false;
      await activate(find.widgetWithText(ListTile, '下一张'));
      expect(calls.where((call) => call == 'next'), hasLength(1));
    });
  }
  testWidgets('shell strips keep exact clipboard bytes, fixed copy action and multiline highlights', (tester) async {
    const source = '  echo "a long example with many words and spaces"  \r\n';
    final copied = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied.add((call.arguments as Map)['text'] as String);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
    Future<void> show(Widget child) => tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(width: 210, child: child),
            ),
          ),
        ),
      ),
    );
    await show(
      const CodeBlockView(
        block: CodeBlock(language: 'sh', source: source, highlightLines: [1]),
        accent: Colors.blue,
      ),
    );
    expect(find.text('sh'), findsNothing);
    expect(find.byKey(const ValueKey('code-line-1')), findsNothing);
    final copy = find.byTooltip('复制：${source.trim()}');
    final bounds = tester.getRect(copy);
    expect(find.byType(SingleChildScrollView), findsNothing);
    expect(bounds.right, lessThanOrEqualTo(210));
    expect(bounds.shortestSide, greaterThanOrEqualTo(48));
    await tester.tap(copy);
    await tester.pump();
    expect(find.text('已复制'), findsOneWidget);
    expect(copied, [source]);
    await show(const LiteMarkdown('说明\n\n~~~bash\r\n  echo 1  \r\n~~~'));
    await tester.pumpAndSettle();
    expect(find.text('bash'), findsNothing);
    tester.binding.performSemanticsAction(
      SemanticsActionEvent(
        viewId: tester.view.viewId,
        nodeId: tester.getSemantics(find.byType(IconButton)).id,
        type: SemanticsAction.tap,
      ),
    );
    await tester.pump();
    expect(copied.last, '  echo 1  \r\n');
    await show(const LiteMarkdown('> > ~~~bash\r\n> >   echo quoted  \r\n> > echo next\n> > ~~~'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('复制：echo quoted  \r\necho next'));
    await tester.pump();
    expect(copied.last, '  echo quoted  \r\necho next\n');
    await show(const LiteMarkdown('- \u00a0\r\n-     [ ] \n- [x] > ~~~bash\r\n  > echo listed  \r\n  > ~~~'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('复制：echo listed'));
    await tester.pump();
    expect(copied.last, 'echo listed  \r\n');
    for (final (source, expected) in [
      ('- [ ] \r\n\n  ~~~bash\r\n  echo first  \n  echo second\r\n  ~~~', 'echo first  \necho second\r\n'),
      ('- before\n  ~~~sh\r\n  echo last\n  \t  \r\n', 'echo last\n  \t  \r\n'),
      ('1. outer\n   - [x] inner\r\n     ~~~sh\n     echo inside  \r\n     ~~~', 'echo inside  \r\n'),
    ]) {
      await show(LiteMarkdown(source));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('复制：${expected.trim()}'));
      await tester.pump();
      expect(copied.last, expected);
    }
    await show(const LiteMarkdown('See note[^example].\n\n[^example]: ~~~bash\r\n    echo noted  \r\n    ~~~'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('复制：echo noted'));
    await tester.pump();
    expect(copied.last, 'echo noted  \r\n');
    await show(const LiteMarkdown('> ~~~sh\r\n> echo final\r\n>   \r\n'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('复制：echo final'));
    await tester.pump();
    expect(copied.last, 'echo final\r\n  \r\n');
    await show(const LiteMarkdown('~~~sh\necho final'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('复制：echo final'));
    await tester.pump();
    expect(copied.last, 'echo final');
    await show(
      const CodeBlockView(
        block: CodeBlock(language: 'bash', source: 'echo 1\n  echo 2', highlightLines: [2]),
        accent: Colors.blue,
      ),
    );
    expect(find.text('bash'), findsOneWidget);
    expect(tester.widget<Container>(find.byKey(const ValueKey('code-line-2'))).color, isNotNull);
    await tester.tap(find.byTooltip('复制：echo 1\n  echo 2'));
    await tester.pump();
    expect(copied.last, 'echo 1\n  echo 2');
  });

  testWidgets('paired example activates its Markdown autolink through the content launcher', (tester) async {
    const url = 'https://example.com/docs';
    final launched = <Uri>[];
    const face = CardFace(
      title: 'Examples',
      blocks: [
        TextBlock(text: 'See $url'),
        CodeBlock(language: 'shell', source: 'tool --help'),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          policyLauncherProvider.overrideWithValue((uri) async {
            launched.add(uri);
            return true;
          }),
        ],
        child: MaterialApp(
          home: Scaffold(body: Column(children: commandBackContent(face, Colors.blue).toList())),
        ),
      ),
    );
    final example = find.byType(CommandExampleRow);
    final link = find.descendant(of: example, matching: find.text('See $url', findRichText: true));
    final paragraph = tester.renderObject<RenderParagraph>(link);
    final linkBox = paragraph.getBoxesForSelection(const TextSelection(baseOffset: 4, extentOffset: 5)).single;
    await tester.tapAt(paragraph.localToGlobal(linkBox.toRect().center));
    await tester.pump();
    expect(launched, [Uri.parse(url)]);
  });

  testWidgets('both vocabulary faces show complete multiline text at normal text size', (tester) async {
    const prompt = 'Find the meaning\nUse it in a sentence';
    const answer = 'A fortunate discovery\nmade by chance.';
    final item = FeedItem(
      slot: 0,
      reason: FeedReason.new_,
      card: LearnCard.fromJson({
        ...testCard('vocabulary').toJson(),
        'front': {'title': 'serendipity', 'subtitle': prompt},
        'back': {'title': 'Meaning', 'subtitle': answer},
      }),
    );
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: _cardView(item))));
    final front = tester.renderObject<RenderParagraph>(find.text(prompt));
    expect(front.getBoxesForSelection(const TextSelection(baseOffset: 0, extentOffset: prompt.length)), hasLength(2));
    expect(find.text(prompt).hitTestable(), findsOneWidget);
    await tester.tap(find.byTooltip('翻转'));
    await tester.pumpAndSettle();
    final back = tester.renderObject<RenderParagraph>(find.text(answer));
    expect(back.getBoxesForSelection(const TextSelection(baseOffset: 0, extentOffset: answer.length)), hasLength(2));
    expect(find.text(answer).hitTestable(), findsOneWidget);
    expect(find.text('已到底').hitTestable(), findsOneWidget);
    expect(find.text('已到底 · 上滑下一张'), findsNothing);
  });

  testWidgets('quoted and overwide command tokens reflow on a narrow large-text card', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    addTearDown(tester.view.reset);
    const token = '"a long quoted argument that must stay whole"';
    const title = 'tool $token --first-wide --second-wide --third-wide --fourth-wide escaped\\ space';
    final description = List.filled(15, '这是一个很长的说明。').join();
    final item = FeedItem(
      slot: 0,
      reason: FeedReason.new_,
      card: LearnCard.fromJson({
        ...testCard('narrow').toJson(),
        'front': {'title': title, 'subtitle': description},
        'tags': ['first', 'second', 'three', 'four', 'five', 'six'],
        'back': {
          'title': '说明',
          'blocks': [
            {'type': 'code', 'language': 'bash', 'source': '$title --help'},
          ],
        },
      }),
    );
    const tokens = ['tool', token, '--first-wide', '--second-wide', '--third-wide', '--fourth-wide', r'escaped\ space'];
    expect(commandTokens(title), tokens);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: Scaffold(
            body: PageView(
              scrollDirection: Axis.vertical,
              children: [
                _cardView(item),
                const Center(child: Text('Next card')),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(token), findsOneWidget);
    final tokenRender = tester.renderObject<RenderParagraph>(find.text(token));
    expect(
      tokenRender.getBoxesForSelection(const TextSelection(baseOffset: 0, extentOffset: token.length)),
      hasLength(greaterThan(1)),
    );
    expect(find.bySemanticsLabel(title), findsOneWidget);
    // 红线上面放不下时不显示标签，完整阅读页里仍有。
    expect(find.text('#first'), findsNothing);
    await tester.tap(find.byTooltip('更多操作'));
    await tester.pumpAndSettle();
    for (final label in ['上一张', '下一张']) {
      final row = find.widgetWithText(ListTile, label);
      expect(tester.widget<ListTile>(row).enabled, false);
    }
    Navigator.of(tester.element(find.byType(BottomSheet))).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('翻转'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(title), findsOneWidget);
    final header = find.byKey(const ValueKey('study-back-header'));
    expect(find.descendant(of: header, matching: find.text('用法示例 · 示例 1 / 1')).hitTestable(), findsOneWidget);
    final back = find.byKey(const ValueKey('command-examples'));
    for (final target in tokens.map(find.text)) {
      final visible = target.hitTestable(at: const Alignment(-.99, 0));
      for (var i = 0; i < 12 && visible.evaluate().isEmpty; i++) {
        await tester.drag(back, const Offset(0, -56));
        await tester.pumpAndSettle();
      }
      expect(visible, findsOneWidget);
    }
    final scroll = find.descendant(of: back, matching: find.byType(Scrollable));
    final copy = find.byTooltip('复制：$title --help');
    await tester.scrollUntilVisible(copy, 56, scrollable: scroll);
    await tester.pumpAndSettle();
    expect(copy.hitTestable(), findsOneWidget);
    await tester.tap(find.byTooltip('更多操作'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, '阅读完整内容'));
    await tester.pumpAndSettle();
    final scrollable = find
        .descendant(of: find.byKey(const ValueKey('reader-scroll')), matching: find.byType(Scrollable))
        .first;
    await tester.scrollUntilVisible(find.text('#six'), 200, scrollable: scrollable);
    for (final tag in item.card.tags) {
      expect(find.text('#$tag'), findsOneWidget);
    }
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    final gutter = tester.getRect(back).centerLeft - const Offset(8, 0);
    await tester.flingFrom(gutter, const Offset(0, -400), 1500);
    await tester.pumpAndSettle();
    expect(find.text('Next card').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the reason and card type wrap above the red line at 200% on a narrow phone', (tester) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(320, 720);
    addTearDown(tester.view.reset);
    final item = FeedItem(
      slot: 0,
      reason: FeedReason.surprise,
      deliveryId: 'delivery-formula',
      card: LearnCard.fromJson({...testCard('formula').toJson(), 'template': 'formula'}),
    );
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: Scaffold(body: _cardView(item)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final reason = tester.getRect(find.text('Surprise review'));
    final type = tester.getRect(find.text('Formula'));
    final line = tester.getRect(find.byType(HeadLine).first);
    expect(type.top, greaterThanOrEqualTo(reason.bottom));
    expect(type.bottom, lessThanOrEqualTo(line.top));
  });
}

LearnCardView _cardView(FeedItem item) => LearnCardView(
  item: item,
  isActive: true,
  isFavorite: false,
  muted: false,
  buffering: false,
  onFlip: (_) {},
  onDoubleTap: () {},
  onLongPress: () {},
  onToggleMute: () {},
  onReplay: () {},
);
