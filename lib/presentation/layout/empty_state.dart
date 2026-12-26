import 'package:flutter/material.dart';

import 'reading_layout.dart';
import 'status_badge.dart';

/// 列表为空时居中显示的图标和一句话；有下一步可做时附一个按钮。
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.message, this.action, this.onAction});

  final IconData icon;
  final String message;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 24),
    child: Column(
      spacing: 16,
      children: [
        StatusBadge(icon),
        Text(message, style: ReadingLayout.description, textAlign: TextAlign.center),
        if (action case final action?) OutlinedButton(onPressed: onAction, child: Text(action)),
      ],
    ),
  );
}
