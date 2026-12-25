import 'package:flutter/material.dart';

import '../../accessibility/motion.dart';
import '../../l10n/localization.dart';
import '../../layout/reading_layout.dart';

/// 浮在题面底部的撤销入口，只在上一张的答案还没离开手机时出现。
class UndoAnswerButton extends StatelessWidget {
  const UndoAnswerButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: reduceMotionOf(context) ? 1 : 0, end: 1),
      duration: reduceMotionOf(context) ? Duration.zero : const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(offset: Offset(0, 12 * (1 - value)), child: child),
      ),
      child: FilledButton.icon(
        key: const ValueKey('undo-answer'),
        style: ReadingLayout.buttonStyle.merge(
          FilledButton.styleFrom(
            backgroundColor: scheme.inverseSurface,
            foregroundColor: scheme.onInverseSurface,
            elevation: 3,
          ),
        ),
        onPressed: onPressed,
        icon: const Icon(Icons.undo, size: 20),
        label: Text(stringsOf(context).undoAnswer),
      ),
    );
  }
}
