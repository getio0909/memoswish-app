import 'package:flutter/material.dart';

import '../../../domain/entities/card.dart';
import '../../layout/reading_layout.dart';
import 'code_block.dart';
import 'rendering_budget.dart';

final _fence = RegExp(
  r'^ {0,3}(?:`{3,}|~{3,})(?:shell|sh|bash)[ \t]*\r?\n([^\r\n]*)',
  multiLine: true,
  caseSensitive: false,
);

Iterable<String> shellExamples(CardFace face) sync* {
  for (final block in face.blocks) {
    if (block is CodeBlock && isShellLanguage(block.language)) {
      final end = block.source.indexOf('\n');
      yield block.source.substring(0, end < 0 ? block.source.length : end);
    } else if (block is TextBlock && RenderingBudget.markdown(block.text)) {
      for (final match in _fence.allMatches(block.text)) {
        yield match[1]!;
      }
    }
  }
}

// 只在引号和反斜杠转义之外断词，保留词内的全部字符。
List<String> commandTokens(String source) {
  final tokens = <String>[];
  var start = -1;
  var quote = '';
  var escaped = false;
  for (var i = 0; i < source.length; i++) {
    final ch = source[i];
    if (!escaped && quote.isEmpty && ch.trim().isEmpty) {
      if (start >= 0) tokens.add(source.substring(start, i));
      start = -1;
      continue;
    }
    if (start < 0) start = i;
    if (escaped) {
      escaped = false;
    } else if (ch == r'\' && quote != "'") {
      escaped = true;
    } else if (ch == quote) {
      quote = '';
    } else if (quote.isEmpty && (ch == '"' || ch == "'")) {
      quote = ch;
    }
  }
  if (start >= 0) tokens.add(source.substring(start));
  return tokens;
}

String? commandTitle(LearnCard card) {
  final title = card.front.title.trim();
  final explicit = RegExp(r'^(`+)([^\n]*?)\1$').firstMatch(title);
  if (explicit != null && explicit[2]!.trim().isNotEmpty) return explicit[2]!.trim();
  final tokens = commandTokens(title);
  if (tokens.isEmpty) return null;
  for (final example in shellExamples(card.back)) {
    final other = commandTokens(example);
    if (other.length >= tokens.length && Iterable<int>.generate(tokens.length).every((i) => tokens[i] == other[i])) {
      return title;
    }
  }
  return null;
}

bool _simpleExplanation(String text) =>
    text.trim().isNotEmpty &&
    RenderingBudget.markdown(text) &&
    !RegExp(r'[\r\n`*_~<>\[\]\\]|^\s*(?:#|>|[-+]|\d+[.)])\s').hasMatch(text);

/// 普通说明和紧随的命令合并成一行示例，其余内容保持作者顺序。
Iterable<Widget> commandBackContent(CardFace face, Color accent) sync* {
  final blocks = face.blocks;
  final first = blocks.firstOrNull;
  final firstIsCode = first is CodeBlock && isShellLanguage(first.language);
  if (!firstIsCode && face.title.isNotEmpty) yield Text(face.title, style: ReadingLayout.explanation);
  if (face.subtitle?.isNotEmpty == true) yield Text(face.subtitle!);
  for (var i = 0; i < blocks.length; i++) {
    final block = blocks[i];
    final next = blocks.elementAtOrNull(i + 1);
    if (block is TextBlock && _simpleExplanation(block.text) && next is CodeBlock && isShellLanguage(next.language)) {
      yield CommandExampleRow(explanation: block, block: next, accent: accent);
      i++;
    } else if (block is CodeBlock && isShellLanguage(block.language)) {
      yield CommandExampleRow(title: i == 0 ? face.title : '', block: block, accent: accent);
    } else {
      yield ContentBlockView(block: block, accent: accent, textAlign: TextAlign.start);
    }
  }
}

class CommandExampleRow extends StatelessWidget {
  const CommandExampleRow({super.key, this.title = '', this.explanation, required this.block, required this.accent});
  final String title;
  final TextBlock? explanation;
  final CodeBlock block;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final style = ReadingLayout.explanation.copyWith(color: Theme.of(context).colorScheme.onSurface);
    final explanation = this.explanation;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (explanation != null)
          LiteMarkdown(explanation.text, paragraphStyle: style, textAlign: TextAlign.start)
        else if (title.isNotEmpty)
          Text(title, style: style),
        if (explanation != null || title.isNotEmpty) const SizedBox(height: 4),
        CodeBlockView(block: block, accent: accent),
      ],
    );
  }
}
