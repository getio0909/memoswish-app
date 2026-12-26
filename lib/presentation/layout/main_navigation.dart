import 'package:flutter/material.dart';

import '../accessibility/motion.dart';
import '../l10n/localization.dart';

enum MainDestination { study, community, profile }

class MainNavigation extends StatelessWidget {
  const MainNavigation({super.key, required this.selected, required this.onSelected});

  final MainDestination selected;
  final ValueChanged<MainDestination> onSelected;

  @override
  Widget build(BuildContext context) {
    // 键盘盖住底栏时不再占位，否则搜索结果与键盘之间会空出一条。
    // 键盘属于上层面板时底栏保持原样，免得后面的页面跟着变高。
    if (MediaQuery.viewInsetsOf(context).bottom > 0 && (ModalRoute.isCurrentOf(context) ?? true)) {
      return const SizedBox.shrink();
    }
    final s = stringsOf(context);
    final theme = Theme.of(context);
    final scale = MediaQuery.textScalerOf(context).scale(12);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: theme.colorScheme.outlineVariant)),
      ),
      position: DecorationPosition.foreground,
      child: NavigationBar(
        key: const ValueKey('main-navigation'),
        selectedIndex: selected.index,
        onDestinationSelected: (index) => onSelected(MainDestination.values[index]),
        backgroundColor: theme.colorScheme.surface,
        // 选中项同时改变图标填充、字重和颜色，不单靠颜色区分。
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return theme.textTheme.labelMedium?.copyWith(
            letterSpacing: 0,
            color: selected ? theme.colorScheme.primary : theme.colorScheme.onSurfaceVariant,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
          );
        }),
        height: 64 + (scale - 12).clamp(0, double.infinity),
        animationDuration: reduceMotionOf(context) ? Duration.zero : null,
        destinations: [
          for (final (icon, selectedIcon, label) in [
            (Icons.style_outlined, Icons.style, s.navStudy),
            (Icons.groups_outlined, Icons.groups, s.communityTitle),
            (Icons.person_outline, Icons.person, s.navProfile),
          ])
            Padding(
              padding: const EdgeInsets.all(4),
              child: NavigationDestination(icon: Icon(icon), selectedIcon: Icon(selectedIcon), label: label),
            ),
        ],
      ),
    );
  }
}
