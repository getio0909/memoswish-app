import 'package:flutter/material.dart';

import 'labeled_field.dart';
import 'reading_layout.dart';

/// 一组相关内容共用的圆角底板。标题放在底板上方，[footnote] 是底板下方的小字说明。
///
/// [SettingRow] 等行自带上方细线，用 [SectionCard.rows] 排列；第一行的细线与底板边框重合，不用区分首行。
class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    this.title,
    this.footnote,
    this.error,
    this.padding,
    this.spacing = ReadingLayout.gap,
    required this.children,
  });

  const SectionCard.rows({super.key, this.title, this.footnote, this.error, required this.children})
    : padding = EdgeInsets.zero,
      spacing = 0;

  final String? title;
  final String? footnote;

  /// 这一组还缺什么；出现时取代 [footnote]。
  final String? error;
  final EdgeInsetsGeometry? padding;
  final double spacing;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title case final title?)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Semantics(header: true, child: Text(title, style: ReadingLayout.groupHeading(context))),
          ),
        Material(
          color: scheme.surfaceContainerLowest,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(ReadingLayout.groupRadius),
            side: BorderSide(color: scheme.outlineVariant),
          ),
          child: Padding(
            padding: padding ?? const EdgeInsets.symmetric(vertical: ReadingLayout.gap),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: spacing, children: children),
          ),
        ),
        if (error ?? footnote case final note?)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: FieldNote(note, error: error != null),
          ),
      ],
    );
  }
}
