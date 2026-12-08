import 'package:flutter/material.dart';
import 'package:markdown/markdown.dart' as md;

import '../../../domain/entities/card.dart';
import '../../audio/pronunciation.dart';
import '../../layout/reading_layout.dart';
import 'bounded_markdown.dart';
import 'code_block.dart';
import 'rendering_budget.dart';

Iterable<String> shellExamples(CardFace face) => face.blocks.expand(shellExamplesInBlock);

Iterable<String> shellExamplesInBlock(ContentBlock block) sync* {
  if (block is CodeBlock && isShellLanguage(block.language)) {
    final end = block.source.indexOf('\n');
    yield block.source.substring(0, end < 0 ? block.source.length : end);
  } else if (block is TextBlock && (block.text.contains('```') || block.text.contains('~~~'))) {
    List<md.Node>? nodes;
    try {
      nodes = boundedMarkdownNodes(block.text);
    } catch (_) {
      // 与 Markdown 正文一致，解析失败时按原文处理。
      return;
    }
    if (nodes != null) yield* _markdownShellExamples(nodes);
  }
}

Iterable<String> _markdownShellExamples(List<md.Node> nodes) sync* {
  for (final node in nodes.whereType<md.Element>()) {
    final children = node.children ?? const <md.Node>[];
    if (node.tag == 'pre') {
      final code = children.whereType<md.Element>().firstOrNull;
      final language = code?.attributes['class']?.replaceFirst('language-', '') ?? '';
      if (isShellLanguage(language)) {
        final source = node.attributes['data-source'] ?? node.textContent;
        yield source.split(RegExp(r'\r\n?|\n')).first;
      }
    } else {
      yield* _markdownShellExamples(children);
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

// 单词标题在缺少对应 Shell 示例时，仅识别已知的专用命令名。
const _standaloneCommands = {'rpmkeys', 'zypper', 'nala'};

String? commandTitle(LearnCard card) => commandPrompt(card.front.title, card.back);

String? commandPrompt(String prompt, CardFace back) {
  final title = prompt.trim();
  final explicit = RegExp(r'^(`+)([^\n]*?)\1$').firstMatch(title);
  if (explicit != null && explicit[2]!.trim().isNotEmpty) return explicit[2]!.trim();
  if (_standaloneCommands.contains(title)) return title;
  final tokens = commandTokens(title);
  if (tokens.isEmpty) return null;
  for (final example in shellExamples(back)) {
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
Iterable<Widget> commandBackContent(
  CardFace face,
  Color accent, {
  bool pronunciation = false,
  bool study = false,
}) sync* {
  final blocks = face.blocks;
  final first = blocks.firstOrNull;
  final firstIsCode = first is CodeBlock && isShellLanguage(first.language);
  if (!firstIsCode && face.title.isNotEmpty || pronunciation && face.titleLang != null) {
    yield PronunciationRow(
      value: pronunciation
          ? PronunciationText.of(face.title, face.titleLang, audio: face.titlePronunciationAudio)
          : null,
      child: Text(face.title, style: ReadingLayout.explanation),
    );
  }
  if (face.subtitle?.isNotEmpty == true) yield Text(face.subtitle!);
  for (var i = 0; i < blocks.length; i++) {
    final block = blocks[i];
    final next = blocks.elementAtOrNull(i + 1);
    final embeddedExamples = study && block is TextBlock && shellExamplesInBlock(block).isNotEmpty;
    if (block is TextBlock &&
        next is CodeBlock &&
        isShellLanguage(next.language) &&
        (study
            ? block.text.trim().isNotEmpty && RenderingBudget.markdown(block.text) && !embeddedExamples
            : _simpleExplanation(block.text))) {
      yield CommandExampleRow(
        explanation: block,
        block: next,
        accent: accent,
        pronunciation: pronunciation,
        study: study,
      );
      i++;
    } else if (block is CodeBlock && isShellLanguage(block.language)) {
      yield CommandExampleRow(
        title: i == 0 && (!pronunciation || face.titleLang == null) ? face.title : '',
        block: block,
        accent: accent,
        study: study,
      );
    } else {
      yield PronunciationRow(
        value: pronunciation ? PronunciationText.block(block) : null,
        child: ContentBlockView(
          block: block,
          accent: accent,
          textAlign: TextAlign.start,
          studyExamples: embeddedExamples,
        ),
      );
    }
  }
}

class CommandExampleRow extends StatelessWidget {
  const CommandExampleRow({
    super.key,
    this.title = '',
    this.explanation,
    required this.block,
    required this.accent,
    this.pronunciation = false,
    this.study = false,
  });
  final String title;
  final TextBlock? explanation;
  final bool pronunciation;
  final bool study;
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
          PronunciationRow(
            value: pronunciation ? PronunciationText.block(explanation) : null,
            child: LiteMarkdown(explanation.text, paragraphStyle: style, textAlign: TextAlign.start),
          )
        else if (title.isNotEmpty)
          Text(title, style: style),
        if (explanation != null || title.isNotEmpty) SizedBox(height: study ? ReadingLayout.descriptionGap : 4),
        CodeBlockView(block: block, accent: accent, exampleStrip: study),
      ],
    );
  }
}
