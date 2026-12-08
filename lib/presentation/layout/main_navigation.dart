import 'package:flutter/material.dart';

import '../accessibility/motion.dart';
import '../l10n/localization.dart';

enum MainDestination { study, community, profile }

class MainNavigation extends StatelessWidget {
  const MainNavigation({super.key, required this.selected, required this.onSelected, this.backgroundColor});

  final MainDestination selected;
  final ValueChanged<MainDestination> onSelected;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final scale = MediaQuery.textScalerOf(context).scale(12);
    return NavigationBar(
      key: const ValueKey('main-navigation'),
      selectedIndex: selected.index,
      onDestinationSelected: (index) => onSelected(MainDestination.values[index]),
      backgroundColor: backgroundColor ?? Theme.of(context).colorScheme.surface,
      height: 64 + (scale - 12).clamp(0, double.infinity),
      animationDuration: reduceMotionOf(context) ? Duration.zero : null,
      destinations: [
        for (final (icon, label) in [
          (Icons.style_outlined, s.navStudy),
          (Icons.public, s.communityTitle),
          (Icons.person_outline, s.navProfile),
        ])
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 4, vertical: backgroundColor == null ? 0 : 4),
            child: NavigationDestination(icon: Icon(icon), label: label),
          ),
      ],
    );
  }
}
