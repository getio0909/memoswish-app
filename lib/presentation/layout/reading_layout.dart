import 'package:flutter/material.dart';

/// 共享阅读布局遵守系统缩放，操作区保持最小触达尺寸。
abstract final class ReadingLayout {
  static const maxWidth = 760.0;
  static const touchTarget = 48.0;
  static const faceInset = 16.0;
  static const sectionGap = 16.0;
  static const exampleGap = 12.0;
  static const actionIcon = 22.0;
  static const actionGap = 4.0;
  static const descriptionGap = 6.0;
  static const commandSizes = [28.0, 26.0, 24.0];
  static const titleStyle = TextStyle(fontSize: 30, fontWeight: FontWeight.w600);
  static const commandStyle = TextStyle(
    fontFamily: 'monospace',
    fontWeight: FontWeight.w600,
    height: 1.2,
    letterSpacing: 0,
  );
  static const description = TextStyle(fontSize: 16, height: 1.4, fontWeight: FontWeight.normal);
  static const metadata = TextStyle(fontSize: 12, fontWeight: FontWeight.w500);
  static const explanation = TextStyle(fontSize: 15, fontWeight: FontWeight.w600);
  static const stripCode = TextStyle(fontFamily: 'monospace', fontSize: 14, height: 1.4, letterSpacing: 0);
  static double textWidth(BuildContext context, String text, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: DefaultTextStyle.of(context).style.merge(style)),
      locale: Localizations.maybeLocaleOf(context),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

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
