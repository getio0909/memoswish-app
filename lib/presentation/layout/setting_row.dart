import 'package:flutter/material.dart';

import '../accessibility/motion.dart';
import 'app_sheet.dart';
import 'reading_layout.dart';

/// 设置、账号和“我的”里的所有行都用这里的几种：打开下一页、选一项、开关、滑杆。
/// 左边图标和名称，下面一句说明，右边是当前的值。

/// 每一行上方的细线，从文字左缘开始。
class RowLine extends StatelessWidget {
  const RowLine({super.key, required this.child, this.indent = 16});

  final Widget child;
  final double indent;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      child,
      PositionedDirectional(
        start: indent,
        end: 0,
        top: 0,
        child: IgnorePointer(child: Container(height: 1, color: Theme.of(context).colorScheme.outlineVariant)),
      ),
    ],
  );
}

const _iconIndent = 54.0;

Widget? _icon(BuildContext context, IconData? icon, {bool danger = false}) => icon == null
    ? null
    : Icon(
        icon,
        size: ReadingLayout.actionIcon,
        color: danger ? Theme.of(context).colorScheme.error : Theme.of(context).colorScheme.onSurfaceVariant,
      );

Widget? _hint(BuildContext context, String? hint, {int? lines}) => hint == null
    ? null
    : Text(
        hint,
        maxLines: lines,
        overflow: lines == null ? null : TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
      );

/// 字号很大或值很长时，值放到名称下面，不和名称挤在一行。
bool _stacked(BuildContext context, String value) =>
    MediaQuery.textScalerOf(context).scale(1) > 1.3 ||
    value.runes.fold(0, (width, rune) => width + (rune > 0x2E80 ? 2 : 1)) > 20;

class SettingRow extends StatelessWidget {
  const SettingRow({
    super.key,
    this.icon,
    this.leading,
    required this.title,
    this.hint,
    this.hintLines,
    this.value,
    this.trailing,
    this.action,
    this.onTap,
    this.enabled = true,
    this.danger = false,
    this.external = false,
  });

  final IconData? icon;
  final Widget? leading;
  final String title;
  final String? hint;

  /// 说明来自用户内容、长短不定时限制行数；界面自己的说明不限。
  final int? hintLines;

  /// 当前的值，不点进去也能看到。
  final String? value;

  /// 替换右侧的值和箭头；点一下就执行、不打开下一页的行传入空白，去掉箭头。
  final Widget? trailing;

  /// 行内的按钮，例如“断开”；字号很大时移到文字下方。
  final Widget? action;
  final VoidCallback? onTap;
  final bool enabled;

  /// 不可挽回的操作用红字。
  final bool danger;

  /// 会离开 App，用外链图标代替箭头。
  final bool external;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final value = this.value;
    final below = value != null && _stacked(context, value);
    final muted = theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant);
    final wide = MediaQuery.textScalerOf(context).scale(1) <= 1.3;
    final subtitle = [
      ?_hint(context, hint, lines: hintLines),
      if (below) Text(value, style: muted),
      if (!wide) ?action,
    ];
    final arrow = onTap == null || danger
        ? null
        : Icon(external ? Icons.open_in_new : Icons.chevron_right, size: external ? 18 : 20, color: scheme.outline);
    return RowLine(
      indent: icon == null && leading == null ? 16 : _iconIndent,
      child: ListTile(
        enabled: enabled,
        minTileHeight: 52,
        minVerticalPadding: 10,
        horizontalTitleGap: 16,
        minLeadingWidth: ReadingLayout.actionIcon,
        contentPadding: const EdgeInsetsDirectional.only(start: 16, end: 12),
        leading: leading ?? _icon(context, icon, danger: danger),
        title: Text(title, style: danger && enabled ? TextStyle(color: scheme.error) : null),
        titleTextStyle: theme.textTheme.bodyLarge?.copyWith(color: scheme.onSurface),
        subtitle: subtitle.isEmpty
            ? null
            : Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: subtitle),
        trailing:
            trailing ??
            (wide ? action : null) ??
            (value != null && !below
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 4,
                    children: [
                      Text(value, style: muted),
                      ?arrow,
                    ],
                  )
                : arrow),
        onTap: onTap,
      ),
    );
  }
}

/// 从几项里选一项的行：右边显示当前选择，点开底部面板，选中即生效。
class SettingChoice<T> extends StatelessWidget {
  const SettingChoice({
    super.key,
    this.icon,
    required this.title,
    this.hint,
    required this.value,
    required this.options,
    required this.onChanged,
    this.placeholder,
  });

  final IconData? icon;
  final String title;
  final String? hint;
  final T value;
  final List<SheetOption<T>> options;
  final ValueChanged<T>? onChanged;
  final String? placeholder;

  @override
  Widget build(BuildContext context) => SettingRow(
    icon: icon,
    title: title,
    hint: hint,
    value: options.where((option) => option.value == value).firstOrNull?.label ?? placeholder,
    enabled: onChanged != null,
    trailing: null,
    onTap: onChanged == null
        ? null
        : () async {
            final chosen = await showChoiceSheet<T>(context, title: title, options: options, selected: value);
            if (chosen != null && context.mounted && chosen.value != value) onChanged!(chosen.value);
          },
  );
}

/// 开关行；整行都能点。
class SettingSwitch extends StatelessWidget {
  const SettingSwitch({
    super.key,
    this.icon,
    required this.title,
    this.hint,
    required this.value,
    required this.onChanged,
  });

  final IconData? icon;
  final String title;
  final String? hint;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => RowLine(
    indent: icon == null ? 16 : _iconIndent,
    child: ListTileTheme.merge(
      horizontalTitleGap: 16,
      minLeadingWidth: ReadingLayout.actionIcon,
      minTileHeight: 52,
      minVerticalPadding: 10,
      titleTextStyle: Theme.of(context).textTheme.bodyLarge?.copyWith(color: Theme.of(context).colorScheme.onSurface),
      child: SwitchListTile(
        contentPadding: const EdgeInsetsDirectional.only(start: 16, end: 12),
        secondary: _icon(context, icon),
        title: Text(title),
        subtitle: _hint(context, hint),
        value: value,
        onChanged: onChanged,
      ),
    ),
  );
}

/// 滑杆行：名称右边是当前的值，滑杆占满下一行。
class SettingSlider extends StatelessWidget {
  const SettingSlider({
    super.key,
    this.sliderKey,
    this.icon,
    required this.title,
    required this.value,
    this.min = 0,
    this.max = 1,
    this.divisions,
    required this.format,
    required this.onChanged,
    this.onChangeEnd,
  });

  final Key? sliderKey;
  final IconData? icon;
  final String title;
  final double value;
  final double min;
  final double max;
  final int? divisions;
  final String Function(double value) format;
  final ValueChanged<double>? onChanged;
  final ValueChanged<double>? onChangeEnd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final indent = icon == null ? 16.0 : _iconIndent;
    return RowLine(
      indent: indent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 16, 0),
            // 读屏只读滑杆本身，它带着名称和当前值。
            child: ExcludeSemantics(
              child: Row(
                spacing: 16,
                children: [
                  ?_icon(context, icon),
                  Expanded(child: Text(title, style: theme.textTheme.bodyLarge)),
                  Text(
                    format(value),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: EdgeInsetsDirectional.only(start: indent - 16, bottom: 4),
            child: Semantics(
              label: title,
              child: Slider(
                key: sliderKey,
                value: value.clamp(min, max),
                min: min,
                max: max,
                divisions: divisions,
                semanticFormatterCallback: format,
                onChanged: onChanged,
                onChangeEnd: onChangeEnd,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 打开下一页。
Future<void> openPage(BuildContext context, Widget page) =>
    Navigator.of(context).push(motionPageRoute<void>(context, builder: (_) => page));
