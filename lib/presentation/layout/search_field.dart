import 'package:flutter/material.dart';

import '../l10n/localization.dart';
import 'reading_layout.dart';

/// 所有搜索框同一个样子：放大镜在左，写了内容后右侧出现清除。
class SearchField extends StatelessWidget {
  const SearchField({
    super.key,
    required this.controller,
    required this.label,
    this.autofocus = false,
    this.onChanged,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final String label;
  final bool autofocus;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: controller,
    builder: (context, value, _) => Semantics(
      // 输入后占位文字隐藏，仍在同一个编辑节点上播报用途。
      hint: value.text.isEmpty ? null : label,
      child: TextField(
        controller: controller,
        autofocus: autofocus,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: label,
          isDense: true,
          constraints: const BoxConstraints(minHeight: ReadingLayout.touchTarget),
          contentPadding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
          prefixIcon: const Icon(Icons.search, size: 22),
          suffixIcon: value.text.isEmpty
              ? null
              : IconButton(
                  tooltip: stringsOf(context).catalogClearSearch,
                  onPressed: () {
                    controller.clear();
                    onChanged?.call('');
                  },
                  icon: const Icon(Icons.close, size: 20),
                ),
        ),
        onChanged: onChanged,
        onSubmitted: onSubmitted,
      ),
    ),
  );
}
