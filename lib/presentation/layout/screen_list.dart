import 'package:flutter/material.dart';

import 'reading_layout.dart';

/// 表单与管理页面共用单一滚动区域，保留系统字号、焦点顺序及键盘避让。
/// 全部操作保留焦点节点，使 Tab 能继续到达离屏操作。
class ScreenList extends StatelessWidget {
  const ScreenList({super.key, required this.children, this.padding, this.spacing = 0, this.compactTiles = false});
  final List<Widget> children;
  final EdgeInsetsGeometry? padding;
  final double spacing;
  final bool compactTiles;

  @override
  Widget build(BuildContext context) {
    final content = Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: spacing, children: children);
    // 内容一直画到屏幕底边，留白算进滚动内容，不在手势条上方切出一道硬边。
    final inset = EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom);
    return SafeArea(
      bottom: false,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: ReadingLayout.maxWidth),
          child: FocusTraversalGroup(
            child: SingleChildScrollView(
              padding: (padding ?? ReadingLayout.padding(MediaQuery.sizeOf(context).width)).add(inset),
              child: compactTiles
                  ? ListTileTheme(data: ReadingLayout.compactListTiles(context), child: content)
                  : content,
            ),
          ),
        ),
      ),
    );
  }
}
