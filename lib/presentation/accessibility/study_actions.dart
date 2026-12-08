import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../layout/reading_layout.dart';

/// 卡片交互入口共用回调，未提供的功能保持禁用。
enum StudyAction { previous, next, flip, favorite, explanation, hide, reader }

class StudyIntent extends Intent {
  const StudyIntent(this.action);
  final StudyAction action;
}

/// 快捷键限定于当前路由与卡片，避开输入法、文本编辑和按键重复。
class StudyActionScope extends StatefulWidget {
  const StudyActionScope({super.key, required this.callbacks, required this.child, this.enabled = true});
  final Map<StudyAction, VoidCallback?> callbacks;
  final Widget child;
  final bool enabled;

  @override
  State<StudyActionScope> createState() => _StudyActionScopeState();
}

class _StudyActionScopeState extends State<StudyActionScope> {
  final _focus = FocusNode(debugLabel: 'Study actions');

  @override
  void didUpdateWidget(covariant StudyActionScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.enabled && widget.enabled) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.enabled && ModalRoute.of(context)?.isCurrent != false) _focus.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Shortcuts(
    shortcuts: const {
      SingleActivator(LogicalKeyboardKey.arrowUp, alt: true, includeRepeats: false): StudyIntent(StudyAction.previous),
      SingleActivator(LogicalKeyboardKey.arrowDown, alt: true, includeRepeats: false): StudyIntent(StudyAction.next),
      SingleActivator(LogicalKeyboardKey.keyF, alt: true, includeRepeats: false): StudyIntent(StudyAction.flip),
      SingleActivator(LogicalKeyboardKey.keyS, alt: true, includeRepeats: false): StudyIntent(StudyAction.favorite),
      SingleActivator(LogicalKeyboardKey.keyE, alt: true, includeRepeats: false): StudyIntent(StudyAction.explanation),
      SingleActivator(LogicalKeyboardKey.keyH, alt: true, includeRepeats: false): StudyIntent(StudyAction.hide),
      SingleActivator(LogicalKeyboardKey.keyR, alt: true, includeRepeats: false): StudyIntent(StudyAction.reader),
    },
    child: Actions(
      actions: {
        StudyIntent: CallbackAction<StudyIntent>(
          onInvoke: (intent) {
            final focus = FocusManager.instance.primaryFocus?.context;
            final editing = focus?.findAncestorWidgetOfExactType<EditableText>() != null;
            if (widget.enabled && !editing && ModalRoute.of(context)?.isCurrent != false) {
              widget.callbacks[intent.action]?.call();
            }
            return null;
          },
        ),
      },
      child: FocusTraversalGroup(
        child: Focus(focusNode: _focus, autofocus: widget.enabled, child: widget.child),
      ),
    ),
  );
}

/// Material 操作按钮统一提供标签、焦点和标准语义激活。
class StudyActionButton extends StatelessWidget {
  const StudyActionButton({super.key, required this.label, required this.icon, this.onPressed, this.selected});
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool? selected;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    child: IconButton(
      constraints: const BoxConstraints(minWidth: ReadingLayout.touchTarget, minHeight: ReadingLayout.touchTarget),
      tooltip: label,
      onPressed: onPressed,
      icon: Icon(icon, size: ReadingLayout.actionIcon, semanticLabel: label),
    ),
  );
}
