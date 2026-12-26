import 'package:flutter/material.dart';

import 'notice.dart';
import 'reading_layout.dart';
import 'screen_list.dart';

/// 填写和确认都用同一种页面：标题说明正在做什么，内容滚动，主要按钮固定在底部，键盘弹出时停在键盘上方。
class FormPage extends StatelessWidget {
  const FormPage({
    super.key,
    required this.title,
    required this.children,
    this.actions,
    this.primary,
    this.secondary,
    this.error,
    this.busy = false,
    this.leading,
    this.scrollKey,
  });

  final String title;
  final List<Widget> children;
  final List<Widget>? actions;
  final Widget? primary;
  final Widget? secondary;

  /// 提交失败的原因，显示在按钮上方，不必滚动就能看到。
  final String? error;
  final bool busy;
  final Widget? leading;
  final Key? scrollKey;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final media = MediaQuery.of(context);
      final keyboard = media.viewInsets.bottom;
      // 横屏或字号很大时，固定按钮会挤掉内容，改为跟在内容后面。
      final pinned =
          constraints.maxHeight - keyboard - media.padding.vertical - kToolbarHeight >=
          320 * (media.textScaler.scale(1) / 1.25).clamp(1, 4);
      final bar = primary == null && error == null
          ? null
          : _Actions(primary: primary, secondary: secondary, error: error, pinned: pinned);
      return Scaffold(
        appBar: ReadingLayout.appBar(context, title: title, leading: leading, actions: actions),
        // 放在底栏的位置，短通知就会浮在按钮上方；键盘弹出时跟着上移。
        bottomNavigationBar: bar == null || !pinned
            ? null
            : Padding(
                padding: EdgeInsets.only(bottom: keyboard),
                child: bar,
              ),
        body: Column(
          children: [
            SizedBox(height: 3, child: busy ? const LinearProgressIndicator(minHeight: 3) : null),
            Expanded(
              child: ScreenList(
                key: scrollKey,
                padding: const EdgeInsets.fromLTRB(16, 9, 16, 24),
                spacing: ReadingLayout.sectionGap,
                children: [...children, if (!pinned) ?bar],
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _Actions extends StatelessWidget {
  const _Actions({required this.primary, required this.secondary, required this.error, required this.pinned});

  final Widget? primary;
  final Widget? secondary;
  final String? error;
  final bool pinned;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final sideBySide = MediaQuery.textScalerOf(context).scale(1) <= 1.2;
    final buttons = [?secondary, ?primary];
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: ReadingLayout.gap,
      children: [
        if (error case final error?) Notice(message: error, tone: NoticeTone.error),
        if (sideBySide && buttons.length > 1)
          Row(
            spacing: ReadingLayout.gap,
            children: [for (final button in buttons) Expanded(child: button)],
          )
        else
          ...buttons.reversed,
      ],
    );
    if (!pinned) return content;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      child: SafeArea(
        top: false,
        child: Align(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: ReadingLayout.maxWidth),
            child: Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 12), child: content),
          ),
        ),
      ),
    );
  }
}
