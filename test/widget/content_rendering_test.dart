import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:memoswish/domain/entities/card.dart';
import 'package:memoswish/presentation/feed/widgets/bounded_markdown.dart';
import 'package:memoswish/presentation/feed/widgets/code_block.dart';
import 'package:memoswish/presentation/feed/widgets/rendering_budget.dart';
import 'package:memoswish/presentation/feed/widgets/syntax_highlighting.dart';
import 'package:memoswish/presentation/privacy/privacy_controller.dart';
import 'package:memoswish/presentation/theme.dart';

import '../support/markdown_samples.dart';

void main() {
  for (final entry in hostileMarkdown.entries) {
    test('Markdown preflight rejects ${entry.key}', () {
      expect(RenderingBudget.markdown(entry.value), false);
    });
  }

  Future<void> pump(WidgetTester tester, Widget child, {Future<bool> Function(Uri)? launch}) => tester.pumpWidget(
    ProviderScope(
      overrides: [if (launch != null) policyLauncherProvider.overrideWithValue(launch)],
      child: MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    ),
  );

  test('ordinary sibling blocks and multiline inline Markdown remain within budget', () {
    expect(hostileMarkdown['reviewer 7987-unit reproduction']!.length, 7987);
    expect(RenderingBudget.markdown('> ' * 32 + 'x'), true);
    expect(RenderingBudget.markdown('- item\n' * 100), true);
    expect(RenderingBudget.markdown('`' * 33), false);
    expect(RenderingBudget.markdown('**bold** and *italic* [link](https://example.com)\ncontinued\n\n' * 50), true);
  });

  testWidgets('actual AST depth is bounded before recursive widget building', (tester) async {
    const source = 'COMPLETE SOURCE';
    await pump(
      tester,
      BoundedMarkdownBody(
        data: source,
        fallback: const PlainSource(source),
        imageBuilder: (_, _, alt) => Text(alt ?? ''),
        blockSyntaxes: [_DeepSyntax()],
      ),
    );
    expect(find.text(source), findsOneWidget);
    expect(find.byType(PlainSource), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final error in <Object>[
    const FormatException('parser failure'),
    StateError('build failure'),
    const StackOverflowError(),
    'failure',
  ]) {
    for (final parsing in [true, false]) {
      testWidgets('${error.runtimeType} during ${parsing ? 'parse' : 'build'} falls back to full source', (
        tester,
      ) async {
        const source = '[link](https://example.com) COMPLETE SOURCE';
        await pump(
          tester,
          BoundedMarkdownBody(
            data: source,
            fallback: const PlainSource(source),
            imageBuilder: (_, _, alt) => Text(alt ?? ''),
            blockSyntaxes: parsing ? [_ThrowingSyntax(error)] : null,
            builders: parsing ? {} : {'p': _ThrowingBuilder(error)},
          ),
        );
        expect(find.text(source), findsOneWidget);
        expect(tester.takeException(), isNull);
        await pump(tester, const LiteMarkdown('**Recovered**'));
        expect(find.byType(PlainSource), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('Markdown renders headings, list, quote, fence and horizontally scrolling tables', (tester) async {
    await pump(
      tester,
      const LiteMarkdown(
        '# Heading\n\n**bold** and *italic* and `code`\n\n- item\n\n> quote\n\n```dart\nfinal answer = 42;\n```\n\n| A | B |\n| --- | --- |\n| C | D |',
      ),
    );
    expect(find.byType(BoundedMarkdownBody), findsOneWidget);
    expect(find.byType(CodeBlockView), findsOneWidget);
    expect(find.byType(Table), findsOneWidget);
    expect(
      find.byWidgetPredicate((widget) => widget is SingleChildScrollView && widget.scrollDirection == Axis.horizontal),
      findsWidgets,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('mounted code updates surface and cached tokens for both brightness values', (tester) async {
    const source = '/* comment */\nfinal answer = 42;\nprint("中文");';
    const block = CodeBlock(language: 'dart', source: source, highlightLines: [2]);
    Future<void> show(Brightness brightness) => tester.pumpWidget(
      MaterialApp(
        theme: buildMemoswishTheme(brightness: brightness),
        themeAnimationDuration: Duration.zero,
        home: const Scaffold(
          body: CodeBlockView(key: ValueKey('mounted-code'), block: block, accent: Colors.cyan),
        ),
      ),
    );
    Color surface() {
      final panel = tester.widget<DecoratedBox>(
        find.descendant(of: find.byType(CodeBlockView), matching: find.byType(DecoratedBox)).first,
      );
      return (panel.decoration as BoxDecoration).color!;
    }

    Text line(int n) =>
        tester.widget<Text>(find.descendant(of: find.byKey(ValueKey('code-line-$n')), matching: find.byType(Text)));
    await show(Brightness.light);
    final mounted = tester.state(find.byType(CodeBlockView));
    final lightSurface = surface();
    final lightTokens = line(2).textSpan! as TextSpan;
    expect(lightSurface.computeLuminance(), greaterThan(0.8));
    expect(lightTokens.toPlainText(), '2  final answer = 42;');
    expect(find.text('dart'), findsOneWidget);
    final highlight = tester.widget<Container>(find.byKey(const ValueKey('code-line-2'))).color!;
    void contrast(Text text, Color background) {
      void check(InlineSpan node, TextStyle inherited) {
        if (node is! TextSpan) return;
        final style = inherited.merge(node.style);
        if (node.text?.isNotEmpty == true) {
          expect(contrastRatio(style.color!, style.backgroundColor ?? background), greaterThanOrEqualTo(4.5));
        }
        for (final child in node.children ?? <InlineSpan>[]) {
          check(child, style);
        }
      }

      check(text.textSpan!, text.style!);
    }

    contrast(line(1), lightSurface);
    contrast(line(2), highlight);
    final label = tester.widget<Text>(find.text('dart'));
    expect(contrastRatio(label.style!.color!, lightSurface), greaterThanOrEqualTo(4.5));
    await show(Brightness.dark);
    expect(tester.state(find.byType(CodeBlockView)), same(mounted));
    expect(surface().computeLuminance(), lessThan(0.05));
    expect(line(2).textSpan!.toPlainText(), lightTokens.toPlainText());
    List<Color?> tokenColors(TextSpan span) =>
        (span.children!.last as TextSpan).children!.whereType<TextSpan>().map((token) => token.style?.color).toList();
    expect(tokenColors(line(2).textSpan! as TextSpan), isNot(tokenColors(lightTokens)));
    contrast(line(1), surface());
    contrast(line(2), tester.widget<Container>(find.byKey(const ValueKey('code-line-2'))).color!);
    final darkLabel = tester.widget<Text>(find.text('dart'));
    expect(contrastRatio(darkLabel.style!.color!, surface()), greaterThanOrEqualTo(4.5));
    await show(Brightness.light);
    expect(surface(), lightSurface);
    expect(line(2).textSpan!.toPlainText(), '2  final answer = 42;');
  });

  test('all paired code theme token styles meet AA on normal and highlighted lines', () {
    for (final brightness in Brightness.values) {
      final theme = codeTheme(brightness);
      final surface = theme['root']!.backgroundColor!;
      for (final entry in theme.entries) {
        final color = entry.value.color;
        if (color == null) continue;
        for (final background in [surface, codeHighlightSurface(brightness)]) {
          expect(
            contrastRatio(color, entry.value.backgroundColor ?? background),
            greaterThanOrEqualTo(4.5),
            reason: '$brightness ${entry.key}',
          );
        }
      }
    }
  });

  test('highlighter preserves CRLF, Unicode and multiline token colors', () {
    const source = '/* 跨行\r\ncomment */\r\nfinal n = 42;';
    final lines = highlightedCodeLines(source, 'dart')!;
    expect(lines.map((line) => line.toPlainText()).join('\n'), source);
    final keyword = lines.last.children!.whereType<TextSpan>().where((span) => span.toPlainText().contains('final'));
    expect(keyword, isNotEmpty);
    expect(highlightedCodeLines(source, 'unknown'), isNull);
    expect(highlightedCodeLines('x' * (RenderingBudget.codeUnits + 1), 'dart'), isNull);
    expect(highlightedCodeLines('x' * (RenderingBudget.codeLineUnits + 1), 'dart'), isNull);
  });

  testWidgets('display and inline math render and malformed math preserves source', (tester) async {
    for (final display in [false, true]) {
      await pump(
        tester,
        ContentBlockView(
          block: MathBlock(latex: r'\frac{a}{b}', display: display),
          accent: Colors.cyan,
        ),
      );
      final math = tester.widget<Math>(find.byType(Math));
      expect(math.parseError, isNull);
      expect(math.textScaleFactor, 1);
    }
    for (final latex in [r'\unknowncommand{x}', '{{', '{' * 100, 'x' * (RenderingBudget.mathUnits + 1)]) {
      await pump(
        tester,
        ContentBlockView(
          block: MathBlock(latex: latex),
          accent: Colors.cyan,
        ),
      );
      expect(find.text(latex), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('budget fallback preserves full Markdown and code without truncation', (tester) async {
    final source = '${'x' * (RenderingBudget.markdownUnits + 1)} END';
    await pump(tester, LiteMarkdown(source));
    expect(find.byType(BoundedMarkdownBody), findsNothing);
    expect(find.text(source), findsOneWidget);
    await pump(
      tester,
      CodeBlockView(
        block: CodeBlock(language: 'dart', source: source),
        accent: Colors.red,
      ),
    );
    expect(find.text(source), findsOneWidget);
    expect(RenderingBudget.math('${'{' * 33}x${'}' * 33}'), false);
  });

  testWidgets('typed links reject forbidden URLs and launcher failures show localized feedback', (tester) async {
    final launched = <Uri>[];
    Future<bool> launch(Uri uri) async {
      launched.add(uri);
      return false;
    }

    for (final url in [
      'javascript:alert(1)',
      'data:text/plain,x',
      'file:///tmp/private',
      '//example.com',
      'https://user:pass@example.com',
      'http://example.com',
      'https://',
      ' https://example.com',
    ]) {
      await pump(
        tester,
        ContentBlockView(
          block: LinkBlock(url: url, title: 'Open'),
          accent: Colors.blue,
        ),
        launch: launch,
      );
      await tester.tap(find.text('Open'));
      await tester.pump();
      expect(launched, isEmpty);
    }
    await pump(
      tester,
      const ContentBlockView(
        block: LinkBlock(url: 'https://example.com/lesson', title: 'Open'),
        accent: Colors.blue,
      ),
      launch: launch,
    );
    await tester.tap(find.text('Open'));
    await tester.pump();
    expect(launched, [Uri.parse('https://example.com/lesson')]);
    expect(find.textContaining('无法打开链接'), findsWidgets);
  });

  testWidgets('Markdown image URLs never create remote or local image providers', (tester) async {
    await pump(tester, const LiteMarkdown('![remote](https://example.com/a.png)\n\n![local](file:///tmp/a.png)'));
    expect(find.byType(Image), findsNothing);
    expect(find.textContaining('remote'), findsOneWidget);
    expect(find.textContaining('local'), findsOneWidget);
  });

  testWidgets('ragged tables retain extra cells and budget fallback retains every row', (tester) async {
    await pump(
      tester,
      const ContentBlockView(
        block: TableBlock(
          header: ['A'],
          rows: [
            ['one', 'extra'],
          ],
        ),
        accent: Colors.cyan,
      ),
    );
    expect(find.text('extra'), findsOneWidget);
    final block = TableBlock(
      header: const ['header'],
      rows: List.generate(RenderingBudget.tableCells + 1, (i) => ['$i']),
    );
    await pump(tester, ContentBlockView(block: block, accent: Colors.cyan));
    expect(find.text(contentBlockSource(block)), findsOneWidget);
  });
  testWidgets('long code reflows and wide tables scroll at 200 percent narrow width', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await pump(
      tester,
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(2)),
        child: Column(
          children: [
            CodeBlockView(
              block: CodeBlock(language: 'unknown', source: 'x' * 300, highlightLines: const [-1, 0, 1, 999]),
              accent: Colors.cyan,
            ),
            const ContentBlockView(
              block: TableBlock(
                header: ['A', 'B', 'C', 'D'],
                rows: [
                  ['一', '二', '三', '四'],
                ],
              ),
              accent: Colors.cyan,
            ),
          ],
        ),
      ),
    );
    final horizontal = find.byWidgetPredicate(
      (widget) => widget is Scrollable && widget.axisDirection == AxisDirection.right,
    );
    expect(horizontal, findsOneWidget);
    expect(tester.state<ScrollableState>(horizontal).position.maxScrollExtent, greaterThan(0));
    final line = find.byKey(const ValueKey('code-line-1'));
    expect(tester.widget<Container>(line).color, isNotNull);
    final text = find.descendant(of: line, matching: find.byType(RichText));
    final paragraph = tester.renderObject<RenderParagraph>(text);
    final boxes = paragraph.getBoxesForSelection(const TextSelection(baseOffset: 3, extentOffset: 303));
    expect(boxes.length, greaterThan(1));
    expect(boxes.every((box) => box.right <= paragraph.size.width), isTrue);
    final sourceSemantics = find.byWidgetPredicate(
      (widget) => widget is Semantics && widget.properties.label == 'x' * 300,
    );
    expect(sourceSemantics, findsOneWidget);
    await tester.ensureVisible(horizontal);
    await tester.drag(horizontal, const Offset(-200, 0));
    await tester.pumpAndSettle();
    expect(tester.state<ScrollableState>(horizontal.first).position.pixels, greaterThan(0));
    expect(tester.takeException(), isNull);
  });
  test('bounded parser and highlighting measurements preserve boundary source', () {
    final markdown = List.filled(
      128,
      '# Title\n**bold** and [link](https://example.com)\n\n',
    ).join().padRight(RenderingBudget.markdownUnits);
    final code = '${List.filled(128, 'final answer = 42; // Unicode 中文'.padRight(63)).join('\n')}\n';
    final math = List.filled(100, r'\frac{x}{y}').join('+').padRight(RenderingBudget.mathUnits);
    final watch = Stopwatch()..start();
    expect(md.Document().parseLines(markdown.split('\n')), isNotEmpty);
    final markdownUs = watch.elapsedMicroseconds;
    watch.reset();
    final lines = highlightedCodeLines(code, 'dart')!;
    expect(lines.map((line) => line.toPlainText()).join('\n'), code);
    final codeUs = watch.elapsedMicroseconds;
    watch.reset();
    expect(Math.tex(math).parseError, isNull);
    final mathUs = watch.elapsedMicroseconds;
    watch.stop();
    debugPrint(
      'Rendering sample units markdown=${markdown.length} code=${code.length} math=${math.length}; microseconds markdown=$markdownUs code=$codeUs math=$mathUs',
    );
    expect([markdownUs, codeUs, mathUs].every((time) => time < 2000000), true);
  });

  testWidgets('math uses nonlinear TextScaler once', (tester) async {
    await pump(
      tester,
      const MediaQuery(
        data: MediaQueryData(textScaler: _NonlinearScaler()),
        child: ContentBlockView(
          block: MathBlock(latex: 'x^2', display: true),
          accent: Colors.cyan,
        ),
      ),
    );
    final math = tester.widget<Math>(find.byType(Math));
    expect(math.textStyle!.fontSize, closeTo(35.2, 0.001));
    expect(math.textScaleFactor, 1);
    expect(tester.takeException(), isNull);
  });
}

class _ThrowingSyntax extends md.BlockSyntax {
  _ThrowingSyntax(this.error);
  final Object error;

  @override
  RegExp get pattern => RegExp('^');

  @override
  md.Node? parse(md.BlockParser parser) => throw error;
}

class _DeepSyntax extends md.BlockSyntax {
  @override
  RegExp get pattern => RegExp('^');

  @override
  md.Node parse(md.BlockParser parser) {
    parser.advance();
    md.Node node = md.Text('hidden');
    for (var i = 0; i <= RenderingBudget.nesting; i++) {
      node = md.Element('blockquote', [node]);
    }
    return node;
  }
}

class _ThrowingBuilder extends MarkdownElementBuilder {
  _ThrowingBuilder(this.error);
  final Object error;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) => throw error;
}

class _NonlinearScaler extends TextScaler {
  const _NonlinearScaler();
  @override
  double scale(double fontSize) => fontSize >= 20 ? fontSize * 1.6 : fontSize * 2;
  @override
  double get textScaleFactor => 2;
}
