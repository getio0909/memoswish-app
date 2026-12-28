import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'paper.dart';

/// 共享阅读布局遵守系统缩放，操作区保持最小触达尺寸。
abstract final class ReadingLayout {
  static const maxWidth = 760.0;
  static const touchTarget = 48.0;
  static const faceInset = 16.0;
  static const sectionGap = 16.0;

  /// 页面里两组内容之间的距离。
  static const groupGap = 24.0;
  static const exampleGap = 12.0;
  static const actionIcon = 22.0;
  static const actionGap = 4.0;
  static const descriptionGap = 6.0;
  static const commandSizes = [28.0, 26.0, 24.0];
  static const proseSizes = [30.0, 26.0, 22.0];
  static final titleStyle = written(30, height: 1.25);
  static final sectionHeading = written(22, height: 4 / 3);
  static const commandStyle = TextStyle(
    fontFamily: 'monospace',
    fontWeight: FontWeight.w700,
    height: 1.2,
    letterSpacing: 0,
  );
  static const description = TextStyle(fontSize: 16, height: 1.4, fontWeight: FontWeight.w400);

  /// 输入框上方的名称。
  static const fieldLabel = TextStyle(fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w700);
  static const metadata = TextStyle(fontSize: 12, fontWeight: FontWeight.w400);
  static const explanation = TextStyle(fontSize: 15, height: 1.45, fontWeight: FontWeight.w400);
  static const stripCode = TextStyle(
    fontFamily: 'monospace',
    fontSize: 14,
    height: 1.4,
    letterSpacing: 0,
    fontWeight: FontWeight.w700,
  );
  static double textWidth(BuildContext context, String text, TextStyle style, {TextScaler? scaler}) {
    final painter = _textPainter(context, text, style, scaler: scaler)..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  /// 并排的几个标签各有多宽的位置；返回能让它们全部放下的同一个缩放比例，免得字号各不相同。
  static double fitTogether(
    BuildContext context,
    Iterable<(String, double)> labels,
    TextStyle style, {
    TextScaler? scaler,
  }) =>
      labels.fold(1, (scale, label) => math.min(scale, label.$2 / textWidth(context, label.$1, style, scaler: scaler)));

  static bool fitsPrompt(BuildContext context, String text, TextStyle style, double width, TextScaler scaler) {
    final painter = _textPainter(context, text, style, maxLines: 2, scaler: scaler)..layout(maxWidth: width);
    final fits = !painter.didExceedMaxLines;
    painter.dispose();
    return fits;
  }

  static double textHeight(BuildContext context, String text, TextStyle style, double width) {
    final painter = _textPainter(context, text, style)..layout(maxWidth: width);
    final height = painter.height;
    painter.dispose();
    return height;
  }

  static TextPainter _textPainter(
    BuildContext context,
    String text,
    TextStyle style, {
    int? maxLines,
    TextScaler? scaler,
  }) => TextPainter(
    text: TextSpan(text: text, style: DefaultTextStyle.of(context).style.merge(style)),
    locale: Localizations.maybeLocaleOf(context),
    textDirection: Directionality.of(context),
    textScaler: scaler ?? MediaQuery.textScalerOf(context),
    maxLines: maxLines,
  );

  static const gap = 8.0;

  /// 圆角分两级：按钮、输入框和菜单像裁出来的小纸片，卡片和面板略圆。
  static const fieldRadius = 5.0;
  static const cardRadius = Paper.radius;
  static const sheetRadius = 10.0;
  static const maxChromeFraction = 0.4;
  static const buttonStyle = ButtonStyle(minimumSize: WidgetStatePropertyAll(Size(touchTarget, touchTarget)));

  /// 写在说明文字下面的按钮，左侧与文字对齐。
  static const inlineButtonStyle = ButtonStyle(
    minimumSize: WidgetStatePropertyAll(Size(touchTarget, touchTarget)),
    padding: WidgetStatePropertyAll(EdgeInsetsDirectional.only(end: 12)),
    alignment: AlignmentDirectional.centerStart,
  );
  static const compactButtonStyle = ButtonStyle(
    minimumSize: WidgetStatePropertyAll(Size(touchTarget, 40)),
    tapTargetSize: MaterialTapTargetSize.padded,
    visualDensity: VisualDensity.standard,
    padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 12, vertical: 6)),
  );

  /// 分组标题与输入框名称同一字号、粗细和左边线，一页里只有一种小标题。
  static TextStyle groupHeading(BuildContext context) =>
      fieldLabel.copyWith(color: Theme.of(context).colorScheme.onSurface);

  /// 一组内容的标题，写在红线上。
  static TextStyle sectionTitle(BuildContext context) =>
      written(21, height: 4 / 3, color: Theme.of(context).colorScheme.primary);

  /// 选中的筛选项：加粗，下面画一条红线。
  static TextStyle chosenFilter(BuildContext context) => TextStyle(
    fontWeight: FontWeight.w700,
    decoration: TextDecoration.underline,
    decorationColor: Theme.of(context).colorScheme.primary,
    decorationThickness: 2,
  );

  static ListTileThemeData compactListTiles(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return ListTileTheme.of(context).copyWith(
      minTileHeight: touchTarget,
      minVerticalPadding: gap,
      titleTextStyle: text.bodyMedium,
      subtitleTextStyle: text.bodySmall,
    );
  }

  /// 所有页面左右留白一致：手机 16，宽屏 24。
  static EdgeInsets padding(double width) => EdgeInsets.all(width < 600 ? 16 : 24);

  /// 标题本来就比正文大，最多再放大到这个倍数，免得长词断成两截、标题占去半个屏幕。
  static const maxTitleScale = 1.4;

  /// 标题按实际字号换行测量，窄屏不把页面名称裁成不可读的单行。
  static AppBar appBar(
    BuildContext context, {
    required String title,
    Widget? leading,
    List<Widget>? actions,
    bool automaticallyImplyLeading = true,
  }) {
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: maxTitleScale);
    // 返回键、标题两侧的间距和右侧按钮占去的宽度。
    final taken = 88 + touchTarget * (actions?.length ?? 0);
    final text = TextPainter(
      text: TextSpan(text: title, style: Theme.of(context).textTheme.titleLarge),
      textDirection: Directionality.of(context),
      textScaler: scaler,
    )..layout(maxWidth: (MediaQuery.sizeOf(context).width - taken).clamp(48, double.infinity));
    final desiredHeight = (text.height + 16).clamp(kToolbarHeight, double.infinity);
    text.dispose();
    final available =
        MediaQuery.sizeOf(context).height -
        MediaQuery.viewInsetsOf(context).bottom -
        MediaQuery.paddingOf(context).vertical;
    final limit = (available * maxChromeFraction).clamp(kToolbarHeight, double.infinity);
    final height = desiredHeight.clamp(kToolbarHeight, limit);
    final label = Text(title, softWrap: true, overflow: TextOverflow.visible, textScaler: scaler);
    return AppBar(
      // 长标题可由读屏直接读取全文，也可聚焦后通过标准滚动键阅读。
      title: desiredHeight > height
          ? SizedBox(
              height: height,
              child: SingleChildScrollView(child: Focus(child: label)),
            )
          : label,
      leading: leading,
      actions: actions,
      automaticallyImplyLeading: automaticallyImplyLeading,
      toolbarHeight: height,
    );
  }
}
