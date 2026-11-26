import 'package:flutter/material.dart';

import 'reading_layout.dart';

/// 表单与管理页面共用单一滚动区域，保留系统字号、焦点顺序及键盘避让。
/// 全部操作保留焦点节点，使 Tab 能继续到达离屏操作。
class ScreenList extends StatelessWidget {
  const ScreenList({super.key, required this.children, this.padding});
  final List<Widget> children;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: ReadingLayout.maxWidth),
        child: FocusTraversalGroup(
          child: SingleChildScrollView(
            padding: padding ?? ReadingLayout.padding(MediaQuery.sizeOf(context).width),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
          ),
        ),
      ),
    ),
  );
}
