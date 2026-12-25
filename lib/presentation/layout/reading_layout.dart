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
  static const proseSizes = [30.0, 26.0, 22.0];
  static const titleStyle = TextStyle(fontSize: 30, height: 1.2, fontWeight: FontWeight.w600);
  static const sectionHeading = TextStyle(fontSize: 18, height: 4 / 3, fontWeight: FontWeight.w600);
  static const commandStyle = TextStyle(
    fontFamily: 'monospace',
    fontWeight: FontWeight.w600,
    height: 1.2,
    letterSpacing: 0,
  );
  static const description = TextStyle(fontSize: 16, height: 1.4, fontWeight: FontWeight.normal);
  static const metadata = TextStyle(fontSize: 12, fontWeight: FontWeight.w500);
  static const explanation = TextStyle(fontSize: 15, height: 1.45, fontWeight: FontWeight.w400);
  static const stripCode = TextStyle(
    fontFamily: 'monospace',
    fontSize: 14,
    height: 1.4,
    letterSpacing: 0,
    fontWeight: FontWeight.w600,
  );
  static double textWidth(BuildContext context, String text, TextStyle style, {TextScaler? scaler}) {
    final painter = _textPainter(context, text, style, scaler: scaler)..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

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

  /// 圆角分四级：输入框与代码条、分组、卡片和底部面板。按钮和筛选项用胶囊形。
  static const fieldRadius = 14.0;
  static const groupRadius = 20.0;
  static const cardRadius = 20.0;
  static const studyRadius = 28.0;
  static const sheetRadius = 28.0;
  static const maxChromeFraction = 0.4;
  static const buttonStyle = ButtonStyle(minimumSize: WidgetStatePropertyAll(Size(touchTarget, touchTarget)));
  static const compactButtonStyle = ButtonStyle(
    minimumSize: WidgetStatePropertyAll(Size(touchTarget, 40)),
    tapTargetSize: MaterialTapTargetSize.padded,
    visualDensity: VisualDensity.standard,
    padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 12, vertical: 6)),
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

  static EdgeInsets padding(double width) => EdgeInsets.all(width < 400 ? 12 : 24);

  /// 标题按实际字号换行测量，窄屏不把页面名称裁成不可读的单行。
  static AppBar appBar(
    BuildContext context, {
    required String title,
    Widget? leading,
    List<Widget>? actions,
    bool automaticallyImplyLeading = true,
  }) {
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
      actions: actions,
      automaticallyImplyLeading: automaticallyImplyLeading,
      toolbarHeight: height,
    );
  }
}
