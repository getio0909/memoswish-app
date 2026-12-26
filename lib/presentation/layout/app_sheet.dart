import 'package:flutter/material.dart';

import '../accessibility/motion.dart';
import 'reading_layout.dart';

/// 底部面板只做一件短事：选一项、看几项操作。都有标题和关闭按钮，内容过长时在面板里滚动。
Future<T?> showAppSheet<T>(BuildContext context, {required String title, required WidgetBuilder builder, Key? key}) =>
    showModalBottomSheet<T>(
      context: context,
      // 面板总在最上层：页面里有嵌套的导航时，系统返回先关面板。
      useRootNavigator: true,
      sheetAnimationStyle: motionStyleOf(context),
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: false,
      constraints: const BoxConstraints(maxWidth: 640),
      builder: (context) => AppSheet(
        key: key,
        title: title,
        child: Builder(builder: builder),
      ),
    );

class AppSheet extends StatelessWidget {
  const AppSheet({super.key, required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetHeader(title: title),
          Flexible(
            child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(8, 0, 8, 12), child: child),
          ),
        ],
      ),
    ),
  );
}

/// 所有底部面板的开头：拖动条、标题和关闭。
class SheetHeader extends StatelessWidget {
  const SheetHeader({super.key, required this.title, this.closeKey, this.inset = 0});

  final String title;
  final Key? closeKey;

  /// 面板内容已经留出的左右边距，标题据此对齐。
  final double inset;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Center(
        child: Container(
          margin: const EdgeInsets.only(top: 8),
          width: 32,
          height: 4,
          decoration: ShapeDecoration(
            color: Theme.of(context).colorScheme.outlineVariant,
            shape: const StadiumBorder(),
          ),
        ),
      ),
      Padding(
        padding: EdgeInsetsDirectional.fromSTEB(20 - inset, 8, (8 - inset).clamp(0, 8), 4),
        child: Row(
          children: [
            Expanded(
              child: Semantics(header: true, child: Text(title, style: ReadingLayout.sectionHeading)),
            ),
            CloseButton(key: closeKey, onPressed: () => Navigator.of(context).pop()),
          ],
        ),
      ),
    ],
  );
}

/// 一项可选的内容；选中项有底色和对勾。
class SheetOption<T> {
  const SheetOption(this.value, this.label, {this.hint, this.icon});

  final T value;
  final String label;
  final String? hint;
  final IconData? icon;
}

/// 从几项里选一项，点一下就生效并关闭；取消返回空。
Future<SheetOption<T>?> showChoiceSheet<T>(
  BuildContext context, {
  required String title,
  required List<SheetOption<T>> options,
  required T? selected,
}) => showAppSheet<SheetOption<T>>(
  context,
  title: title,
  builder: (context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 2,
    children: [
      for (final option in options)
        SheetRow(
          icon: option.icon,
          label: option.label,
          hint: option.hint,
          selected: option.value == selected,
          onTap: () => Navigator.of(context).pop(option),
        ),
    ],
  ),
);

/// 收在“更多”里的一项操作。
class SheetAction {
  const SheetAction(this.label, this.onTap, {this.key, this.icon, this.hint, this.danger = false});

  final String label;
  final VoidCallback onTap;
  final Key? key;
  final IconData? icon;
  final String? hint;
  final bool danger;
}

/// “更多”打开的操作面板；先关闭面板再执行，焦点回到原来的页面。
Future<void> showActionSheet(BuildContext context, {required String title, required List<SheetAction> actions}) async {
  final chosen = await showAppSheet<SheetAction>(
    context,
    title: title,
    builder: (context) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 2,
      children: [
        for (final action in actions)
          SheetRow(
            key: action.key,
            icon: action.icon,
            label: action.label,
            hint: action.hint,
            danger: action.danger,
            onTap: () => Navigator.of(context).pop(action),
          ),
      ],
    ),
  );
  if (context.mounted) chosen?.onTap();
}

/// 面板里的一行。
class SheetRow extends StatelessWidget {
  const SheetRow({
    super.key,
    required this.label,
    this.hint,
    this.icon,
    this.selected,
    this.danger = false,
    required this.onTap,
  });

  final String label;
  final String? hint;
  final IconData? icon;

  /// 选择类的行才有选中状态；操作类留空。
  final bool? selected;
  final bool danger;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = danger ? scheme.error : null;
    return ListTile(
      minTileHeight: ReadingLayout.touchTarget,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(ReadingLayout.fieldRadius)),
      selected: selected ?? false,
      selectedTileColor: scheme.secondaryContainer,
      selectedColor: scheme.onSecondaryContainer,
      leading: icon == null ? null : Icon(icon, size: ReadingLayout.actionIcon, color: color),
      title: Text(label, style: TextStyle(color: color)),
      subtitle: hint == null ? null : Text(hint!),
      trailing: selected == true ? Icon(Icons.check, size: 20, color: scheme.primary) : null,
      enabled: onTap != null,
      onTap: onTap,
    );
  }
}
