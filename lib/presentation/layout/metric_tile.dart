import 'package:flutter/material.dart';

import 'reading_layout.dart';
import 'rolling_number.dart';

/// 数字在上、名称在下的统计格，用于「我的」和学习统计。
class MetricTile extends StatelessWidget {
  const MetricTile({
    super.key,
    required this.label,
    required this.value,
    this.semanticsLabel,
    this.highlighted = false,
    this.outlined = false,
  });

  final String label;
  final String value;
  final String? semanticsLabel;

  /// 需要学习者处理的数字使用主色。
  final bool highlighted;

  /// 直接放在页面底色上时使用卡片底色和描边。
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Semantics(
      label: semanticsLabel,
      excludeSemantics: semanticsLabel != null,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: highlighted
              ? scheme.primaryContainer
              : outlined
              ? scheme.surfaceContainerLowest
              : scheme.surfaceContainerLow,
          border: outlined ? Border.all(color: scheme.outlineVariant) : null,
          borderRadius: BorderRadius.circular(ReadingLayout.fieldRadius),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: RollingNumber(
                value,
                style: TextStyle(
                  fontSize: 24,
                  height: 1.2,
                  fontWeight: FontWeight.w700,
                  color: highlighted ? scheme.onPrimaryContainer : scheme.onSurface,
                ),
              ),
            ),
            Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: highlighted ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
