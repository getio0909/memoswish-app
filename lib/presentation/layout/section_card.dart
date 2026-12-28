import 'package:flutter/material.dart';

import 'labeled_field.dart';
import 'paper.dart';
import 'reading_layout.dart';

/// 一组相关内容：标题写在红线上，下面逐行排开，不再另加底板。[footnote] 是这一组下方的小字说明。
class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    this.title,
    this.footnote,
    this.error,
    this.spacing = ReadingLayout.gap,
    required this.children,
  }) : _rows = false;

  /// [SettingRow] 等行自带下方的蓝线，紧挨着排列。
  const SectionCard.rows({super.key, this.title, this.footnote, this.error, required this.children})
    : _rows = true,
      spacing = 0;

  final String? title;
  final String? footnote;

  /// 这一组还缺什么；出现时取代 [footnote]。
  final String? error;
  final double spacing;
  final List<Widget> children;
  final bool _rows;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (title case final title?) ...[
        const SizedBox(height: 8),
        Semantics(header: true, child: Text(title, style: ReadingLayout.sectionTitle(context))),
        const SizedBox(height: 2),
        const HeadLine(),
      ],
      Padding(
        padding: EdgeInsets.only(top: _rows || title == null ? 0 : 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: spacing, children: children),
      ),
      if (error ?? footnote case final note?)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: FieldNote(note, error: error != null),
        ),
    ],
  );
}
