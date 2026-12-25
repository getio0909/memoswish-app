import 'package:flutter/material.dart';

/// 结束页和空页顶部的圆形图标，只作装饰。
class StatusBadge extends StatelessWidget {
  const StatusBadge(this.icon, {super.key, this.done = false});

  final IconData icon;

  /// 完成时使用绿色，其余使用中性色。
  final bool done;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: done ? colors.tertiaryContainer : colors.secondaryContainer,
          shape: BoxShape.circle,
        ),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Icon(icon, size: 36, color: done ? colors.onTertiaryContainer : colors.onSecondaryContainer),
        ),
      ),
    );
  }
}
