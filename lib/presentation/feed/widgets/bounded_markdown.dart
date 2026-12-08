import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as md;

import 'rendering_budget.dart';

// Markdown 解析器规范化换行；保留源码行尾以还原围栏内容。
class _SourceLine extends md.Line {
  _SourceLine(super.content, this.ending, {super.tabRemaining});
  final String ending;

  static List<md.Line> split(String text) {
    final lines = <md.Line>[];
    var start = 0;
    for (final match in RegExp(r'\r\n|[\r\n]').allMatches(text)) {
      lines.add(_SourceLine(text.substring(start, match.start), match[0]!));
      start = match.end;
    }
    if (start < text.length) lines.add(_SourceLine(text.substring(start), ''));
    return lines;
  }
}

List<md.Line> _inheritLineEndings(List<md.Line> children, List<md.Line> source, int start) => [
  for (final (i, child) in children.indexed)
    if (source[start + i] case _SourceLine(:final ending))
      _SourceLine(child.content, ending, tabRemaining: child.tabRemaining)
    else
      child,
];

class _SourceBlockquote extends md.BlockquoteSyntax {
  @override
  List<md.Line> parseChildLines(md.BlockParser parser) {
    final first = parser.lines.indexOf(parser.current);
    final children = super.parseChildLines(parser);
    // 引用解析器逐行去掉引用标记，原行与子行一一对应。
    return _inheritLineEndings(children, parser.lines, first);
  }
}

class _SourceFootnote extends md.FootnoteDefSyntax {
  @override
  List<md.Line> parseChildLines(md.BlockParser parser) {
    if (parser.isDone) return super.parseChildLines(parser);
    final first = parser.lines.indexOf(parser.current);
    return _inheritLineEndings(super.parseChildLines(parser), parser.lines, first);
  }
}

class _ListSource {
  _ListSource(this.parent, this.syntax) : nextLine = parent.lines.indexOf(parent.current);

  final md.BlockParser parent;
  final md.ListSyntax syntax;
  final _items = Expando<bool>();
  int nextLine;

  static final _itemMarker = RegExp(r'^ {0,3}(?:[0-9]{1,9}[.)]|[*+-])(?:[ \t]|$)');
  static final _taskMarker = RegExp(r'^ {0,3}\[[ xX]\][ \t]');

  void inherit(md.BlockParser parser, Expando<List<md.Line>> discarded) {
    if (!identical(parser.parentSyntax, syntax) || identical(parent, parser) || _items[parser] == true) return;
    _items[parser] = true;
    final source = parent.lines;
    final end = parent.isDone ? source.length : source.indexOf(parent.current);
    final children = parser.lines;
    // 上游会移除空列表头及项间空行，保留的首个空行仍是原始对象。
    final firstChild = children.first;
    while (nextLine < end) {
      final line = source[nextLine];
      if (identical(line, firstChild) || line.content.trimLeft() == firstChild.content.trimLeft()) break;
      final marker = _itemMarker.matchAsPrefix(line.content);
      final emptyMarker =
          marker != null && md.Line(line.content.substring(marker.end).replaceFirst(_taskMarker, '')).isBlankLine;
      if (!line.isBlankLine && !emptyMarker) break;
      nextLine++;
    }
    if (nextLine + children.length > end) return;
    children.setAll(0, _inheritLineEndings(children, source, nextLine));
    nextLine += children.length;
    final blanks = <md.Line>[];
    while (nextLine < end && source[nextLine].isBlankLine) {
      blanks.add(source[nextLine++]);
    }
    // 只为抵达列表项末尾的未闭合围栏恢复被外层列表移除的空行。
    if (nextLine == end) blanks.addAll(discarded[parent] ?? []);
    discarded[parser] = blanks;
  }
}

class _SourceList extends md.UnorderedListWithCheckboxSyntax {
  _SourceList(this.fence);
  final _SourceFence fence;

  @override
  md.Node parse(md.BlockParser parser) {
    final previous = fence.listSource;
    fence.listSource = _ListSource(parser, this);
    try {
      return super.parse(parser);
    } finally {
      fence.listSource = previous;
    }
  }
}

class _SourceFence extends md.FencedCodeBlockSyntax {
  _ListSource? listSource;
  final _discarded = Expando<List<md.Line>>();
  String? _verbatim;

  @override
  bool canParse(md.BlockParser parser) {
    listSource?.inherit(parser, _discarded);
    return super.canParse(parser);
  }

  @override
  md.Node parse(md.BlockParser parser) {
    final node = super.parse(parser) as md.Element;
    if (_verbatim case final source?) node.attributes['data-source'] = source;
    return node;
  }

  @override
  List<md.Line> parseChildLines(md.BlockParser parser, [String openingMarker = '', int indent = 0]) {
    final first = parser.lines.indexOf(parser.current) + 1;
    final children = super.parseChildLines(parser, openingMarker, indent);
    _verbatim = null;
    final text = StringBuffer();
    for (final (i, child) in children.indexed) {
      final line = parser.lines[first + i];
      if (line is! _SourceLine) return children;
      text.write(child.content);
      text.write(line.ending);
    }
    // 已闭合围栏的下一行不属于代码；未闭合时保留解析器剥离的空白。
    final last = first + children.length;
    if (parser.isDone && (last == parser.lines.length || parser.lines[last].isBlankLine)) {
      for (final line in [...parser.lines.skip(last), ...?_discarded[parser]]) {
        if (line is! _SourceLine) continue;
        var offset = 0;
        while (offset < indent && offset < line.content.length && line.content[offset] == ' ') {
          offset++;
        }
        text.write(line.content.substring(offset));
        text.write(line.ending);
      }
    }
    _verbatim = text.toString();
    return children;
  }
}

List<md.Node>? boundedMarkdownNodes(
  String source, {
  Iterable<md.BlockSyntax>? blockSyntaxes,
  bool markCodeSpacing = false,
}) {
  if (!RenderingBudget.markdown(source)) return null;
  final gfm = md.ExtensionSet.gitHubFlavored;
  final fence = _SourceFence();
  final nodes = md.Document(
    blockSyntaxes: blockSyntaxes,
    extensionSet: md.ExtensionSet([
      for (final syntax in gfm.blockSyntaxes)
        switch (syntax) {
          md.FencedCodeBlockSyntax() => fence,
          md.UnorderedListWithCheckboxSyntax() => _SourceList(fence),
          md.FootnoteDefSyntax() => _SourceFootnote(),
          _ => syntax,
        },
      _SourceBlockquote(),
    ], gfm.inlineSyntaxes),
    encodeHtml: false,
  ).parseLineList(_SourceLine.split(source));
  // 解析后的实际树用显式栈核验，构建器不会递归遍历超预算的混合结构。
  final pending = [(nodes, 0)];
  while (pending.isNotEmpty) {
    final (siblings, depth) = pending.removeLast();
    for (final (index, node) in siblings.indexed) {
      if (node is! md.Element) continue;
      if (depth >= RenderingBudget.nesting) return null;
      // 围栏后仍有同层内容时，补足示例组之间的间距。
      if (markCodeSpacing && node.tag == 'pre' && index + 1 < siblings.length) {
        node.attributes['data-code-spacing'] = '';
      }
      if (node.children case final children?) pending.add((children, depth + 1));
    }
  }
  return nodes;
}

/// 复用公开解析器和构建器，将整个同步富文本管线置于同一回退边界内。
class BoundedMarkdownBody extends MarkdownBody {
  const BoundedMarkdownBody({
    super.key,
    required super.data,
    required this.fallback,
    super.styleSheet,
    super.onTapLink,
    required super.imageBuilder,
    super.builders,
    super.blockSyntaxes,
    this.markCodeSpacing = false,
  }) : super(fitContent: false);

  final Widget fallback;
  final bool markCodeSpacing;

  @override
  State<MarkdownWidget> createState() => _BoundedMarkdownBodyState();
}

class _BoundedMarkdownBodyState extends State<BoundedMarkdownBody> implements MarkdownBuilderDelegate {
  final _recognizers = <TapGestureRecognizer>[];

  void _clearRecognizers() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();
  }

  @override
  void dispose() {
    _clearRecognizers();
    super.dispose();
  }

  @override
  GestureRecognizer createLink(String text, String? href, String title) {
    final recognizer = TapGestureRecognizer()..onTap = () => widget.onTapLink?.call(text, href, title);
    _recognizers.add(recognizer);
    return recognizer;
  }

  @override
  TextSpan formatText(MarkdownStyleSheet styleSheet, String code) => TextSpan(text: code, style: styleSheet.code);

  @override
  Widget build(BuildContext context) {
    _clearRecognizers();
    try {
      final nodes = boundedMarkdownNodes(
        widget.data,
        blockSyntaxes: widget.blockSyntaxes,
        markCodeSpacing: widget.markCodeSpacing,
      );
      if (nodes == null) return widget.fallback;
      final children = MarkdownBuilder(
        delegate: this,
        selectable: widget.selectable,
        styleSheet: MarkdownStyleSheet.fromTheme(Theme.of(context)).merge(widget.styleSheet),
        imageDirectory: widget.imageDirectory,
        imageBuilder: widget.imageBuilder,
        checkboxBuilder: widget.checkboxBuilder,
        bulletBuilder: widget.bulletBuilder,
        builders: widget.builders,
        paddingBuilders: widget.paddingBuilders,
        listItemCrossAxisAlignment: widget.listItemCrossAxisAlignment,
        fitContent: widget.fitContent,
      ).build(nodes);
      return widget.build(context, children);
    } catch (_) {
      // Error（含栈溢出）、Exception 及其他抛出值均回退，且释放半途创建的链接手势。
      _clearRecognizers();
      return widget.fallback;
    }
  }
}
