import 'package:flutter/material.dart';
import 'package:re_highlight/languages/bash.dart';
import 'package:re_highlight/languages/dart.dart';
import 'package:re_highlight/languages/javascript.dart';
import 'package:re_highlight/languages/json.dart';
import 'package:re_highlight/languages/python.dart';
import 'package:re_highlight/languages/rust.dart';
import 'package:re_highlight/re_highlight.dart';
import 'package:re_highlight/styles/github-dark.dart';
import 'package:re_highlight/styles/github.dart';

import '../../theme.dart';

import 'rendering_budget.dart';

final _highlight = Highlight()
  ..registerLanguage('bash', langBash)
  ..registerLanguage('dart', langDart)
  ..registerLanguage('javascript', langJavascript)
  ..registerLanguage('json', langJson)
  ..registerLanguage('python', langPython)
  ..registerLanguage('rust', langRust);

/// 整段解析后按行拆分样式，保留跨行 token、CRLF 和原文。
/// 复用上游配对主题并对普通行、强调行及 token 自带底色修正对比度。
Map<String, TextStyle> codeTheme(Brightness brightness) {
  final theme = brightness == Brightness.dark ? githubDarkTheme : githubTheme;
  final surface = theme['root']!.backgroundColor!;
  final highlighted = codeHighlightSurface(brightness);
  return theme.map((name, style) {
    final background = style.backgroundColor;
    var color = style.color;
    if (color != null) {
      color = readableAccent(color, background ?? surface);
      color = readableAccent(color, background ?? highlighted);
    }
    return MapEntry(name, style.copyWith(color: color));
  });
}

Color codeHighlightSurface(Brightness brightness) =>
    brightness == Brightness.dark ? const Color(0xFF20262E) : const Color(0xFFEEF1F4);

List<TextSpan>? highlightedCodeLines(String source, String language, {Brightness brightness = Brightness.dark}) {
  if (!RenderingBudget.code(source)) return null;
  final normalized = switch (language.toLowerCase()) {
    'js' => 'javascript',
    'py' => 'python',
    'sh' || 'shell' => 'bash',
    final name => name,
  };
  if (!{'bash', 'dart', 'javascript', 'json', 'python', 'rust'}.contains(normalized)) return null;
  try {
    final result = _highlight.highlight(code: source, language: normalized);
    if (result.errorRaised != null) return null;
    final renderer = TextSpanRenderer(null, codeTheme(brightness));
    result.render(renderer);
    final span = renderer.span;
    if (span == null || span.toPlainText() != source) return null;
    final lines = <List<InlineSpan>>[[]];
    void split(TextSpan node, TextStyle? inherited) {
      final style = inherited?.merge(node.style) ?? node.style;
      final parts = (node.text ?? '').split('\n');
      for (var i = 0; i < parts.length; i++) {
        if (i > 0) lines.add([]);
        lines.last.add(TextSpan(text: parts[i], style: style));
      }
      for (final child in node.children ?? const <InlineSpan>[]) {
        split(child as TextSpan, style);
      }
    }

    split(span, null);
    return [for (final line in lines) TextSpan(children: line)];
  } catch (_) {
    return null;
  }
}
