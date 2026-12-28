import 'package:flutter/material.dart';

import 'reading_layout.dart';

/// 页面顶部的筛选：直接写在页面上的字，选中的加粗并画一条红线，不加框。
class PlainChips extends StatelessWidget {
  const PlainChips({super.key, required this.child});

  final Widget child;

  /// 筛选项的名称。
  static Widget label(BuildContext context, String text, {required bool selected}) =>
      Text(text, style: selected ? ReadingLayout.chosenFilter(context) : null);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Theme(
      data: theme.copyWith(
        // 筛选项底下的一层默认是不透明的白色。
        canvasColor: Colors.transparent,
        chipTheme: theme.chipTheme.copyWith(
          color: const WidgetStatePropertyAll(Colors.transparent),
          side: BorderSide.none,
          padding: const EdgeInsets.symmetric(vertical: 8),
          labelPadding: const EdgeInsetsDirectional.only(start: 4, end: 8),
          labelStyle: theme.chipTheme.labelStyle?.copyWith(
            color: WidgetStateColor.resolveWith(
              (states) => states.contains(WidgetState.selected) ? scheme.onSurface : scheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
      child: child,
    );
  }
}
