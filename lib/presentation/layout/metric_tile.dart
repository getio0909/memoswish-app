import 'package:flutter/material.dart';

import 'paper.dart';
import 'rolling_number.dart';
import 'setting_row.dart';

/// 账本里的一行：左边名称，右边数字，写在同一条蓝线上。用于「我的」和学习统计。
class MetricRow extends StatelessWidget {
  const MetricRow({
    super.key,
    required this.label,
    required this.value,
    this.semanticsLabel,
    this.highlighted = false,
    this.inset = 0,
  });

  final String label;
  final String value;
  final String? semanticsLabel;

  /// 需要学习者处理的数字用红字。
  final bool highlighted;

  /// 卡片内左右的留白；蓝线仍画满整行。
  final double inset;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Semantics(
      container: true,
      label: semanticsLabel,
      excludeSemantics: semanticsLabel != null,
      child: RowLine(
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Padding(
            padding: EdgeInsets.fromLTRB(inset, 6, inset, 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              spacing: 16,
              children: [
                Expanded(
                  child: Text(label, style: theme.textTheme.bodyLarge?.copyWith(color: scheme.onSurface)),
                ),
                RollingNumber(value, style: written(28, color: highlighted ? scheme.primary : scheme.onSurface)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
