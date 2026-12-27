import 'package:flutter/material.dart';

import 'reading_layout.dart';

enum NoticeTone { info, success, warning, error }

/// 页面里的说明或错误，紧挨着它所说的内容；一闪而过的结果用短通知。
class Notice extends StatelessWidget {
  const Notice({
    super.key,
    this.messageKey,
    required this.message,
    this.title,
    this.tone = NoticeTone.info,
    this.action,
    this.actionKey,
    this.onAction,
    this.icon,
    this.onDismiss,
  });

  final Key? messageKey;
  final String message;
  final String? title;
  final NoticeTone tone;
  final String? action;
  final Key? actionKey;
  final VoidCallback? onAction;

  /// 换掉默认的说明图标。
  final IconData? icon;

  /// 不想处理时关掉这条提示。
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final (toneIcon, foreground, background) = switch (tone) {
      NoticeTone.info => (Icons.info_outline, scheme.onSurfaceVariant, scheme.surfaceContainer),
      NoticeTone.success => (Icons.check_circle_outline, scheme.onTertiaryContainer, scheme.tertiaryContainer),
      NoticeTone.warning => (Icons.error_outline, scheme.secondary, scheme.surfaceContainer),
      NoticeTone.error => (Icons.error_outline, scheme.onErrorContainer, scheme.errorContainer),
    };
    final ink = tone == NoticeTone.error || tone == NoticeTone.success ? foreground : scheme.onSurface;
    return Semantics(
      container: true,
      liveRegion: tone == NoticeTone.error,
      child: DecoratedBox(
        decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(ReadingLayout.fieldRadius)),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 10,
            children: [
              ExcludeSemantics(child: Icon(icon ?? toneIcon, size: 20, color: foreground)),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    if (title case final title?) Text(title, style: theme.textTheme.titleSmall?.copyWith(color: ink)),
                    Text(
                      message,
                      key: messageKey,
                      style: theme.textTheme.bodyMedium?.copyWith(color: ink),
                    ),
                    if (action case final action?)
                      TextButton(
                        key: actionKey,
                        style: ReadingLayout.inlineButtonStyle.copyWith(foregroundColor: WidgetStatePropertyAll(ink)),
                        onPressed: onAction,
                        child: Text(action),
                      ),
                  ],
                ),
              ),
              if (onDismiss case final onDismiss?)
                IconButton(
                  key: const ValueKey('notice-dismiss'),
                  visualDensity: VisualDensity.compact,
                  tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                  onPressed: onDismiss,
                  icon: const Icon(Icons.close, size: 20),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
