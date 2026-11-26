import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as md;

import 'rendering_budget.dart';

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
  }) : super(fitContent: false);

  final Widget fallback;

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
      if (!RenderingBudget.markdown(widget.data)) return widget.fallback;
      final nodes = md.Document(
        blockSyntaxes: widget.blockSyntaxes,
        extensionSet: md.ExtensionSet.gitHubFlavored,
        encodeHtml: false,
      ).parseLines(const LineSplitter().convert(widget.data));
      // 解析后的实际树用显式栈核验，构建器不会递归遍历超预算的混合结构。
      final pending = [for (final node in nodes) (node, 0)];
      while (pending.isNotEmpty) {
        final (node, depth) = pending.removeLast();
        if (node is md.Element) {
          if (depth >= RenderingBudget.nesting) return widget.fallback;
          for (final child in node.children ?? <md.Node>[]) {
            pending.add((child, depth + 1));
          }
        }
      }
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
