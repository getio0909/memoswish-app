import 'package:flutter/material.dart';

/// 共享阅读布局遵守系统缩放，操作区保持最小触达尺寸。
abstract final class ReadingLayout {
  static const maxWidth = 760.0;
  static const touchTarget = 48.0;
  static const gap = 8.0;
  static const maxChromeFraction = 0.4;
  static const buttonStyle = ButtonStyle(minimumSize: WidgetStatePropertyAll(Size(touchTarget, touchTarget)));

  static EdgeInsets padding(double width) => EdgeInsets.all(width < 400 ? 12 : 24);

  static bool sideActions(BoxConstraints constraints) => constraints.maxWidth > constraints.maxHeight * 1.3;

  /// 标题按实际字号换行测量，窄屏不把页面名称裁成不可读的单行。
  static AppBar appBar(BuildContext context, {required String title, Widget? leading}) {
    final text = TextPainter(
      text: TextSpan(text: title, style: Theme.of(context).textTheme.titleLarge),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout(maxWidth: (MediaQuery.sizeOf(context).width - 112).clamp(48, double.infinity));
    final desiredHeight = (text.height + 16).clamp(kToolbarHeight, double.infinity);
    text.dispose();
    final available =
        MediaQuery.sizeOf(context).height -
        MediaQuery.viewInsetsOf(context).bottom -
        MediaQuery.paddingOf(context).vertical;
    final limit = (available * maxChromeFraction).clamp(kToolbarHeight, double.infinity);
    final height = desiredHeight.clamp(kToolbarHeight, limit);
    final label = Text(
      title,
      softWrap: true,
      overflow: TextOverflow.visible,
      textScaler: MediaQuery.textScalerOf(context),
    );
    return AppBar(
      // 长标题可由读屏直接读取全文，也可聚焦后通过标准滚动键阅读。
      title: desiredHeight > height
          ? SizedBox(
              height: height,
              child: SingleChildScrollView(child: Focus(child: label)),
            )
          : label,
      leading: leading,
      toolbarHeight: height,
    );
  }
}
