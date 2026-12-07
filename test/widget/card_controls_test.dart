import 'dart:ui' show SemanticsAction, SemanticsActionEvent;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/presentation/feed/widgets/card_view.dart';
import 'package:memoswish/presentation/feed/widgets/code_block.dart';
import 'package:memoswish/presentation/feed/widgets/command_examples.dart';
import 'package:memoswish/presentation/privacy/privacy_controller.dart';

import '../support/fakes.dart';

void main() {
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
              nodeId: tester.getSemantics(finder).id,
              type: SemanticsAction.tap,
            ),
          );
        } else {
          await tester.tap(finder);
        }
        await tester.pumpAndSettle();
      }

      await activate(find.byTooltip('翻转'));
      await activate(find.byTooltip('重点'));
      for (final label in ['上一张', '下一张', 'AI 深度解析', '静音', '重播', '隐藏卡片']) {
        await activate(find.byTooltip('更多操作'));
        final row = find.widgetWithText(ListTile, label);
        expect(tester.getSize(row).height, greaterThanOrEqualTo(48));
        await activate(row);
      }
      await activate(find.text('阅读完整内容'));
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
    final copy = find.byTooltip('复制命令');
    final bounds = tester.getRect(copy);
    await tester.drag(find.byType(SingleChildScrollView), const Offset(-160, 0));
    await tester.pumpAndSettle();
    expect(tester.getRect(copy), bounds);
    expect(bounds.shortestSide, greaterThanOrEqualTo(48));
    await tester.tap(copy);
    await tester.pump();
    expect(find.text('已复制'), findsOneWidget);
    expect(copied, [source]);
    await show(const LiteMarkdown('说明\n\n~~~bash\r\n  echo 1  \r\n~~~'));
    await tester.pumpAndSettle();
    expect(find.text('bash'), findsNothing);
    tester.binding.performSemanticsAction(
      SemanticsActionEvent(viewId: tester.view.viewId, nodeId: tester.getSemantics(copy).id, type: SemanticsAction.tap),
    );
    await tester.pump();
    expect(copied.last, '  echo 1  \r\n');
    await show(const LiteMarkdown('> > ~~~bash\r\n> >   echo quoted  \r\n> > echo next\n> > ~~~'));
    await tester.pumpAndSettle();
    await tester.tap(copy);
    await tester.pump();
    expect(copied.last, '  echo quoted  \r\necho next\n');
    await show(const LiteMarkdown('- \u00a0\r\n-     [ ] \n- [x] > ~~~bash\r\n  > echo listed  \r\n  > ~~~'));
    await tester.pumpAndSettle();
    await tester.tap(copy);
    await tester.pump();
    expect(copied.last, 'echo listed  \r\n');
    await show(const LiteMarkdown('See note[^example].\n\n[^example]: ~~~bash\r\n    echo noted  \r\n    ~~~'));
    await tester.pumpAndSettle();
    await tester.tap(copy);
    await tester.pump();
    expect(copied.last, 'echo noted  \r\n');
    await show(const LiteMarkdown('> ~~~sh\r\n> echo final\r\n>   \r\n'));
    await tester.pumpAndSettle();
    await tester.tap(copy);
    await tester.pump();
    expect(copied.last, 'echo final\r\n  \r\n');
    await show(const LiteMarkdown('~~~sh\necho final'));
    await tester.pumpAndSettle();
    await tester.tap(copy);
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
    await tester.tap(copy);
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

  testWidgets('flipped vocabulary shows the complete multiline answer at normal text size', (tester) async {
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
    expect(front.maxLines, 1);
    expect(front.overflow, TextOverflow.ellipsis);
    await tester.tap(find.byTooltip('翻转'));
    await tester.pumpAndSettle();
    final back = tester.renderObject<RenderParagraph>(find.text(answer));
    expect(back.getBoxesForSelection(const TextSelection(baseOffset: 0, extentOffset: answer.length)), hasLength(2));
    expect(find.text(answer).hitTestable(), findsOneWidget);
  });

  testWidgets('quoted and overwide command tokens stay whole on a narrow large-text card', (tester) async {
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
    expect(tester.widget<Text>(find.text(token)).softWrap, false);
    expect(find.bySemanticsLabel(title), findsOneWidget);
    expect(find.text('#first'), findsOneWidget);
    expect(find.text('+5'), findsOneWidget);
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
    final examples = find.text('用法示例');
    final heading = find.ancestor(of: examples, matching: find.byType(SingleChildScrollView)).first;
    expect(examples.hitTestable(), findsNothing);
    for (final target in [...tokens.map(find.text), examples]) {
      final visible = target.hitTestable(at: const Alignment(-.99, 0));
      for (var i = 0; i < 12 && visible.evaluate().isEmpty; i++) {
        await tester.drag(heading, const Offset(0, -56));
        await tester.pumpAndSettle();
      }
      expect(visible, findsOneWidget);
    }
    await tester.tap(find.text('阅读完整内容'));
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
    final swipeArea = find.byKey(const ValueKey('command-back-swipe-area'));
    await tester.flingFrom(tester.getCenter(swipeArea), const Offset(0, -400), 1500);
    await tester.pumpAndSettle();
    expect(find.text('Next card').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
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
