import 'package:flutter/material.dart';

import '../accessibility/motion.dart';
import '../l10n/app_localizations.dart';
import '../l10n/localization.dart';

/// 只有不能轻易挽回的操作才先确认。按钮写明会做什么，焦点先落在取消上。
/// 文字用函数给出，对话框打开时切换语言也会跟着变。[instead] 是更稳妥的另一步，点了就放弃当前操作。
Future<bool> confirmAction(
  BuildContext context, {
  required String Function(AppLocalizations s) title,
  required String Function(AppLocalizations s) message,
  required String Function(AppLocalizations s) action,
  String Function(AppLocalizations s)? cancel,
  bool danger = true,
  Key? actionKey,
  Key? cancelKey,
  ({String Function(AppLocalizations s) label, VoidCallback open})? instead,
}) async =>
    await showDialog<bool>(
      context: context,
      animationStyle: motionStyleOf(context),
      builder: (dialog) {
        final scheme = Theme.of(dialog).colorScheme;
        final s = stringsOf(dialog);
        return AlertDialog(
          scrollable: true,
          title: Text(title(s)),
          content: instead == null
              ? Text(message(s))
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 16,
                  children: [
                    Text(message(s)),
                    OutlinedButton(
                      key: const ValueKey('confirm-instead'),
                      onPressed: () {
                        Navigator.pop(dialog, false);
                        instead.open();
                      },
                      child: Text(instead.label(s)),
                    ),
                  ],
                ),
          actions: [
            TextButton(
              key: cancelKey,
              style: TextButton.styleFrom(foregroundColor: scheme.onSurface),
              autofocus: true,
              onPressed: () => Navigator.pop(dialog, false),
              child: Text(cancel == null ? s.cancelAction : cancel(s)),
            ),
            FilledButton(
              key: actionKey,
              style: danger
                  ? FilledButton.styleFrom(backgroundColor: scheme.error, foregroundColor: scheme.onError)
                  : null,
              onPressed: () => Navigator.pop(dialog, true),
              child: Text(action(s)),
            ),
          ],
        );
      },
    ) ??
    false;

/// 有没保存的内容时，离开前问一句。
Future<bool> confirmDiscard(BuildContext context) => confirmAction(
  context,
  title: (s) => s.unsavedTitle,
  message: (s) => s.unsavedMessage,
  action: (s) => s.unsavedDiscard,
  cancel: (s) => s.unsavedKeep,
);

/// 填了一半时返回，先问一句再丢弃；没有改动时直接返回。
class UnsavedGuard extends StatelessWidget {
  const UnsavedGuard({super.key, required this.dirty, required this.child});

  /// 返回时才读取，输入框每次变化不必重建整页。
  final bool Function() dirty;
  final Widget child;

  @override
  Widget build(BuildContext context) => PopScope<Object?>(
    canPop: false,
    onPopInvokedWithResult: (popped, _) async {
      if (popped) return;
      final navigator = Navigator.of(context);
      if (!dirty() || await confirmDiscard(context)) {
        if (navigator.mounted) navigator.pop();
      }
    },
    child: child,
  );
}
