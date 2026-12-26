/// 内容块渲染组件：文本（轻量 Markdown）、代码、公式、引用、列表、表格、图片与链接。
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:markdown/markdown.dart' as md;

import '../../../domain/entities/card.dart';
import '../../accessibility/motion.dart';
import '../../l10n/localization.dart';
import '../../layout/reading_layout.dart';
import '../../privacy/privacy_controller.dart';
import '../../providers.dart';
import '../../theme.dart';
import 'bounded_markdown.dart';
import 'rendering_budget.dart';
import 'syntax_highlighting.dart';

/// 单一内容块渲染器：根据 [ContentBlock] 子类型分发渲染。
class ContentBlockView extends StatelessWidget {
  /// 构造内容块视图。
  const ContentBlockView({
    super.key,
    required this.block,
    required this.accent,
    this.textAlign = TextAlign.center,
    this.studyExamples = false,
  });

  /// 内容块模型。
  final ContentBlock block;

  /// 卡片强调色。
  final Color accent;

  /// 文本块对齐方式。
  final TextAlign textAlign;
  final bool studyExamples;

  @override
  Widget build(BuildContext context) {
    return switch (block) {
      final TextBlock b => LiteMarkdown(b.text, textAlign: textAlign, studyExamples: studyExamples),
      final CodeBlock b => CodeBlockView(block: b, accent: accent),
      final MathBlock b => _MathBlockView(block: b, accent: accent),
      final QuoteBlock b => _QuoteBlockView(block: b, accent: accent),
      final ListBlock b => _ListBlockView(block: b, accent: accent),
      final TableBlock b => _TableBlockView(block: b, accent: accent),
      final ImageBlock b => _ImageBlockView(block: b, accent: accent),
      final LinkBlock b => _LinkBlockView(block: b, accent: accent),
      UnknownContentBlock() => const SizedBox.shrink(),
    };
  }
}

bool isShellLanguage(String language) => const {'shell', 'sh', 'bash'}.contains(language.toLowerCase());

/// 等宽代码块换行显示，保留行号、强调行及原样复制。
class CodeBlockView extends StatefulWidget {
  const CodeBlockView({
    super.key,
    required this.block,
    required this.accent,
    this.copyable = false,
    this.exampleStrip = false,
  });
  final CodeBlock block;
  final bool copyable;
  final bool exampleStrip;
  final Color accent;

  @override
  State<CodeBlockView> createState() => _CodeBlockViewState();
}

class _CodeBlockViewState extends State<CodeBlockView> {
  List<TextSpan>? _lines;
  Brightness? _brightness;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_brightness != Theme.of(context).brightness) _highlight();
  }

  @override
  void didUpdateWidget(covariant CodeBlockView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.block.source != widget.block.source || oldWidget.block.language != widget.block.language) {
      _highlight();
    }
  }

  void _highlight() {
    _brightness = Theme.of(context).brightness;
    _lines = highlightedCodeLines(widget.block.source, widget.block.language, brightness: _brightness!);
  }

  @override
  Widget build(BuildContext context) {
    final block = widget.block;
    final brightness = Theme.of(context).brightness;
    final palette = codeTheme(brightness);
    final colors = Theme.of(context).colorScheme;
    final surface = widget.exampleStrip
        ? brightness == Brightness.dark
              ? colors.surfaceContainerHigh
              : colors.surfaceContainerLow
        : palette['root']!.backgroundColor!;
    final border = widget.exampleStrip ? colors.outlineVariant : null;
    final foreground = palette['root']!.color!;
    final shell = isShellLanguage(block.language);
    final copyable = shell || widget.copyable;
    if (!RenderingBudget.code(block.source)) {
      final fallback = PlainSource(block.source, budgetExceeded: true);
      return copyable
          ? CopyableCode(content: fallback, source: block.source, surface: surface, border: border)
          : fallback;
    }
    final display = block.source.replaceFirst(RegExp(r'\r?\n$'), '');
    if (shell && !display.contains('\n')) {
      return CopyableCode(
        source: block.source,
        border: border,
        surface: block.highlightLines.contains(1) ? codeHighlightSurface(brightness) : surface,
        content: Text.rich(
          display.endsWith('\r') || block.source.endsWith('\r\n')
              ? TextSpan(text: display)
              : _lines?.first ?? TextSpan(text: display),
          style: ReadingLayout.stripCode.copyWith(color: foreground),
          textDirection: TextDirection.ltr,
          semanticsLabel: block.source,
        ),
      );
    }
    final lines = block.source.split('\n');
    final highlight = block.highlightLines.toSet();
    final numbered = DecoratedBox(
      decoration: BoxDecoration(color: surface, borderRadius: BorderRadius.circular(12)),
      child: Semantics(
        label: block.source,
        excludeSemantics: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(block.language, style: TextStyle(color: readableAccent(widget.accent, surface))),
            ),
            for (var i = 0; i < lines.length; i++)
              Container(
                key: ValueKey('code-line-${i + 1}'),
                color: highlight.contains(i + 1) ? codeHighlightSurface(brightness) : null,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 1),
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: '${i + 1}  '),
                      _lines?[i] ?? TextSpan(text: lines[i]),
                    ],
                  ),
                  textDirection: TextDirection.ltr,
                  style: TextStyle(fontFamily: 'monospace', fontSize: 13, color: foreground, height: 1.4),
                ),
              ),
          ],
        ),
      ),
    );
    return copyable
        ? CopyableCode(content: numbered, source: block.source, surface: surface, border: border)
        : numbered;
  }
}

class CopyableCode extends StatelessWidget {
  const CopyableCode({super.key, required this.content, required this.source, required this.surface, this.border});
  final Widget content;
  final String source;
  final Color surface;
  final Color? border;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: surface,
      borderRadius: BorderRadius.circular(8),
      border: border == null ? null : Border.all(color: border!),
    ),
    padding: EdgeInsetsDirectional.only(start: border == null ? 10 : 11),
    child: Row(
      children: [
        Expanded(
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: border == null ? 0 : 8),
            child: content,
          ),
        ),
        const SizedBox(width: ReadingLayout.gap),
        Padding(
          padding: EdgeInsets.symmetric(vertical: border == null ? 0 : 1),
          child: Tooltip(
            message: stringsOf(context).cardCopyExact(source.trim()),
            excludeFromSemantics: true,
            child: IconButton(
              constraints: const BoxConstraints.tightFor(
                width: ReadingLayout.touchTarget,
                height: ReadingLayout.touchTarget,
              ),

              icon: Icon(
                Icons.content_copy,
                semanticLabel: stringsOf(context).cardCopyExact(source.trim()),
                size: ReadingLayout.actionIcon,
                color: readableAccent(Theme.of(context).colorScheme.onSurfaceVariant, surface),
              ),
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: source));
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showMotionSnackBar(
                    SnackBar(content: Text(stringsOf(context).cardCopied)),
                    tone: MessageTone.success,
                  );
                }
              },
            ),
          ),
        ),
      ],
    ),
  );
}

/// 公式语义读取原文，按 TextScaler 缩放基准字号并关闭依赖的重复缩放。
class _MathBlockView extends StatelessWidget {
  const _MathBlockView({required this.block, required this.accent});
  final MathBlock block;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    Widget fallback() => PlainSource(block.latex, message: stringsOf(context).mathFallback);
    if (!RenderingBudget.math(block.latex)) return fallback();
    return Semantics(
      label: block.latex,
      excludeSemantics: true,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Math.tex(
            block.latex,
            mathStyle: block.display ? MathStyle.display : MathStyle.text,
            textStyle: TextStyle(
              fontSize: MediaQuery.textScalerOf(context).scale(block.display ? 22 : 16),
              color: accent,
            ),
            textScaleFactor: 1,
            settings: const TexParserSettings(maxExpand: 100),
            onErrorFallback: (_) => fallback(),
          ),
        ),
      ),
    );
  }
}

/// 引用 / 名言块视图。
class _QuoteBlockView extends StatelessWidget {
  const _QuoteBlockView({required this.block, required this.accent});

  final QuoteBlock block;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.05),
        borderRadius: const BorderRadius.horizontal(right: Radius.circular(10)),
        border: Border(left: BorderSide(color: accent, width: 3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LiteMarkdown(block.text, fontSize: 15, textAlign: TextAlign.start),
          if (block.source != null && block.source!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              '— ${block.source}',
              style: TextStyle(fontSize: 12, color: accent, fontStyle: FontStyle.italic),
            ),
          ],
        ],
      ),
    );
  }
}

/// 有序 / 无序列表块视图。
class _ListBlockView extends StatelessWidget {
  const _ListBlockView({required this.block, required this.accent});

  final ListBlock block;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < block.items.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  block.ordered ? '${i + 1}. ' : '• ',
                  style: TextStyle(color: accent, fontWeight: FontWeight.w700, fontSize: 15),
                ),
                Expanded(child: LiteMarkdown(block.items[i], fontSize: 15, textAlign: TextAlign.start)),
              ],
            ),
          ),
      ],
    );
  }
}

/// 表格块视图。
class _TableBlockView extends StatelessWidget {
  const _TableBlockView({required this.block, required this.accent});

  final TableBlock block;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final colCount = [block.header.length, ...block.rows.map((row) => row.length)].fold(0, (a, b) => a > b ? a : b);
    if (colCount * (block.rows.length + 1) > RenderingBudget.tableCells) {
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: PlainSource(contentBlockSource(block), budgetExceeded: true),
      );
    }
    if (colCount == 0) {
      return const SizedBox.shrink();
    }
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Theme.of(context).colorScheme.outline),
      ),
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Table(
          defaultColumnWidth: const FixedColumnWidth(180),
          border: TableBorder.symmetric(inside: BorderSide(color: Theme.of(context).colorScheme.outlineVariant)),
          children: [
            if (block.header.isNotEmpty)
              TableRow(
                decoration: BoxDecoration(color: accent.withValues(alpha: 0.16)),
                children: [
                  for (var c = 0; c < colCount; c++)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      child: Text(
                        c < block.header.length ? block.header[c] : '',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                    ),
                ],
              ),
            for (final row in block.rows)
              TableRow(
                children: [
                  for (var c = 0; c < colCount; c++)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      child: Text(
                        c < row.length ? row[c] : '',
                        style: TextStyle(fontSize: 13, color: Theme.of(context).colorScheme.onSurfaceVariant),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// 图片内容块视图（本地缓存文件存在时渲染图片，同时显示替代文本说明）。
class _ImageBlockView extends ConsumerWidget {
  const _ImageBlockView({required this.block, required this.accent});

  final ImageBlock block;
  final Color accent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final label = block.alt.isNotEmpty ? block.alt : block.asset.key;
    String? cachedPath;
    try {
      cachedPath = ref.watch(assetRepositoryProvider).cachedPath(block.asset.sha256);
    } catch (_) {
      cachedPath = null;
    }
    final file = cachedPath != null && File(cachedPath).existsSync() ? File(cachedPath) : null;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (file != null) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.file(
                file,
                key: ValueKey('image-file-${block.asset.sha256}'),
                width: double.infinity,
                height: 140,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
            const SizedBox(height: 8),
          ],
          Row(
            children: [
              Icon(Icons.image_outlined, size: 18, color: accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(fontSize: 13, color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 外部内容和政策共用严格 HTTPS 验证及可注入浏览器端口。
Future<void> openContentLink(BuildContext context, WidgetRef ref, String raw) async {
  final destination = policyDestination(raw);
  var opened = false;
  try {
    if (destination != null) opened = await ref.read(policyLauncherProvider)(destination);
  } catch (_) {
    opened = false;
  }
  if (!opened && context.mounted) {
    ScaffoldMessenger.of(context)
        .showMotionSnackBar(SnackBar(content: Text(stringsOf(context).contentLinkFailed)), tone: MessageTone.error);
  }
}

class _LinkBlockView extends ConsumerWidget {
  const _LinkBlockView({required this.block, required this.accent});
  final LinkBlock block;
  final Color accent;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Align(
    alignment: Alignment.centerLeft,
    child: TextButton.icon(
      onPressed: () => openContentLink(context, ref, block.url),
      icon: Icon(Icons.link, color: accent),
      label: Text(block.title?.isNotEmpty == true ? block.title! : block.url),
    ),
  );
}

/// 原文始终完整可达，可在阅读页的 SelectionArea 内选取。
class PlainSource extends StatelessWidget {
  const PlainSource(this.source, {super.key, this.budgetExceeded = false, this.message});
  final String source;
  final bool budgetExceeded;
  final String? message;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (message != null || budgetExceeded) Text(message ?? stringsOf(context).renderFallback),
      Text(source, style: const TextStyle(fontFamily: 'monospace', height: 1.5)),
    ],
  );
}

/// Markdown 使用受控图片、链接、代码与可横向滚动的表格。
class LiteMarkdown extends ConsumerWidget {
  const LiteMarkdown(
    this.source, {
    super.key,
    this.fontSize = 16,
    this.textAlign = TextAlign.center,
    this.paragraphStyle,
    this.studyExamples = false,
  });
  final String source;
  final double fontSize;
  final TextAlign textAlign;
  final TextStyle? paragraphStyle;
  final bool studyExamples;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!RenderingBudget.markdown(source)) return PlainSource(source, budgetExceeded: true);
    return BoundedMarkdownBody(
      data: source,
      fallback: PlainSource(source, budgetExceeded: true),
      onTapLink: (_, href, _) {
        if (href != null) openContentLink(context, ref, href);
      },
      imageBuilder: (_, _, alt) => Text(stringsOf(context).inlineImage(alt ?? '')),
      markCodeSpacing: studyExamples,
      builders: {'pre': _FencedCodeBuilder(studyExamples: studyExamples)},
      styleSheet: MarkdownStyleSheet.fromTheme(Theme.of(context)).copyWith(
        p:
            paragraphStyle ??
            (studyExamples
                ? ReadingLayout.explanation.copyWith(color: Theme.of(context).colorScheme.onSurface)
                : null) ??
            TextStyle(fontSize: fontSize, color: Theme.of(context).colorScheme.onSurfaceVariant, height: 1.5),
        textAlign: textAlign == TextAlign.center ? WrapAlignment.center : WrapAlignment.start,
        blockSpacing: studyExamples ? ReadingLayout.descriptionGap : null,
        codeblockDecoration: studyExamples ? const BoxDecoration() : null,
        tableColumnWidth: const FixedColumnWidth(180),
        code: TextStyle(fontFamily: 'monospace', color: Theme.of(context).colorScheme.secondary),
      ),
    );
  }
}

class _FencedCodeBuilder extends MarkdownElementBuilder {
  _FencedCodeBuilder({required this.studyExamples});

  final bool studyExamples;

  @override
  bool isBlockElement() => true;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final code = element.children?.whereType<md.Element>().firstOrNull;
    final language = code?.attributes['class']?.replaceFirst('language-', '') ?? '';
    final shell = isShellLanguage(language);
    final exampleStrip = studyExamples && shell;
    final strip = CodeBlockView(
      exampleStrip: exampleStrip,
      block: CodeBlock(
        language: language,
        source: shell ? element.attributes['data-source'] ?? element.textContent : element.textContent,
      ),
      accent: Theme.of(context).colorScheme.secondary,
    );
    if (!exampleStrip || !element.attributes.containsKey('data-code-spacing')) return strip;
    return Padding(
      padding: const EdgeInsets.only(bottom: ReadingLayout.sectionGap - ReadingLayout.descriptionGap),
      child: strip,
    );
  }
}

/// 统一原文访问，包含未知块和不规则表格中的全部字段。
String contentBlockSource(ContentBlock block) => switch (block) {
  TextBlock(:final text) => text,
  CodeBlock(:final source) => source,
  MathBlock(:final latex) => latex,
  QuoteBlock(:final text, :final source) => source == null ? text : '$text\n— $source',
  ListBlock(:final items) => items.join('\n'),
  TableBlock(:final header, :final rows) => [header.join('\t'), ...rows.map((row) => row.join('\t'))].join('\n'),
  LinkBlock(:final url, :final title) => title == null ? url : '$title\n$url',
  ImageBlock(:final alt) => alt,
  UnknownContentBlock() => jsonEncode(block.toJson()),
};
