import 'package:flutter/material.dart';

import 'paper.dart';

/// 结束页和空页顶部的一小叠卡片，只作装饰。
class StatusBadge extends StatelessWidget {
  const StatusBadge(this.icon, {super.key, this.done = false});

  final IconData icon;

  /// 完成时用绿色，其余用墨色。
  final bool done;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: SizedBox(
          width: 108,
          height: 78,
          child: PaperCard(
            under: 2,
            child: Column(
              children: [
                const SizedBox(height: 14),
                const HeadLine(),
                Expanded(
                  child: Center(child: Icon(icon, size: 34, color: done ? colors.tertiary : colors.onSurface)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
