import 'package:flutter/material.dart';

import 'motion.dart';

/// Flutter 的旧下拉路由没有动画开关，减少动态效果时使用可关闭动画的菜单。
class MotionDropdown<T> extends StatelessWidget {
  const MotionDropdown({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
    this.isExpanded = false,
    this.hint,
    this.itemHeight = kMinInteractiveDimension,
    this.decoration,
  });

  final T? value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;
  final bool isExpanded;
  final Widget? hint;
  final double? itemHeight;
  final InputDecoration? decoration;

  @override
  Widget build(BuildContext context) {
    final decoration = this.decoration;
    if (!reduceMotionOf(context)) {
      return decoration == null
          ? DropdownButton<T>(
              value: value,
              items: items,
              onChanged: onChanged,
              isExpanded: isExpanded,
              hint: hint,
              itemHeight: itemHeight,
            )
          : DropdownButtonFormField<T>(
              initialValue: value,
              items: items,
              onChanged: onChanged,
              isExpanded: isExpanded,
              decoration: decoration,
            );
    }
    final selected = items.where((item) => item.value == value).firstOrNull?.child;
    final enabled = onChanged != null && items.isNotEmpty;
    final anchor = Row(
      mainAxisSize: isExpanded || decoration != null ? MainAxisSize.max : MainAxisSize.min,
      children: [
        // 展开模式下占满宽度，箭头固定在右侧，不会压到左侧的标签或提示上。
        if (isExpanded || decoration != null)
          Expanded(child: selected ?? hint ?? const SizedBox.shrink())
        else
          Flexible(child: selected ?? hint ?? const SizedBox.shrink()),
        const Icon(Icons.arrow_drop_down),
      ],
    );
    return PopupMenuButton<T>(
      enabled: enabled,
      popUpAnimationStyle: AnimationStyle.noAnimation,
      position: PopupMenuPosition.under,
      onSelected: onChanged,
      itemBuilder: (_) => [
        for (final item in items)
          CheckedPopupMenuItem<T>(
            value: item.value,
            checked: item.value == value,
            enabled: item.enabled,
            child: item.child,
          ),
      ],
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: kMinInteractiveDimension, minWidth: kMinInteractiveDimension),
        child: decoration == null
            ? anchor
            : InputDecorator(
                decoration: decoration.copyWith(enabled: enabled),
                isEmpty: selected == null,
                child: anchor,
              ),
      ),
    );
  }
}
