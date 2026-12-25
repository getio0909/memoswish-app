import 'package:flutter/material.dart';

import 'reading_layout.dart';

/// 一组相关行共用的圆角底板。标题放在底板上方，行间距沿用触达间隔。
class SectionCard extends StatelessWidget {
  const SectionCard({super.key, this.title, this.padding, this.spacing = ReadingLayout.gap, required this.children});

  final String? title;
  final EdgeInsetsGeometry? padding;
  final double spacing;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title case final title?)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Semantics(header: true, child: Text(title, style: ReadingLayout.sectionHeading)),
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
      ],
    );
  }
}
