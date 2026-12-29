/// 应用配对主题与可读性颜色。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'accessibility/motion.dart';

import 'layout/paper.dart';
import 'layout/reading_layout.dart';

/// 保留平台默认转场，减少动态效果时直接呈现页面及被覆盖的页面。
class AccessiblePageTransitionsBuilder extends PageTransitionsBuilder {
  const AccessiblePageTransitionsBuilder(this.fallback);
  final PageTransitionsBuilder fallback;

  @override
  Duration get transitionDuration => fallback.transitionDuration;

  @override
  Duration get reverseTransitionDuration => fallback.reverseTransitionDuration;

  @override
  DelegatedTransitionBuilder? get delegatedTransition {
    final delegate = fallback.delegatedTransition;
    if (delegate == null) return null;
    return (context, animation, secondaryAnimation, allowSnapshotting, child) =>
        reduceMotionOf(context) ? child : delegate(context, animation, secondaryAnimation, allowSnapshotting, child);
  }

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) =>
      reduceMotionOf(context) ? child : fallback.buildTransitions(route, context, animation, secondaryAnimation, child);
}

/// 品牌色，取自标志：红色笔画、珊瑚色起笔和浅粉底。
abstract final class BrandColors {
  /// 标志红。
  static const red = Color(0xFFE0003A);

  /// 标志珊瑚色。
  static const coral = Color(0xFFFF5A36);

  /// 标志底色。
  static const blush = Color(0xFFFFDCDD);
}

/// 解析协议中的 `#RRGGBB` / `#AARRGGBB` 颜色，失败时返回 [fallback]。
Color parseHexColor(String? hex, Color fallback) {
  if (hex == null) {
    return fallback;
  }
  var s = hex.trim().replaceFirst('#', '');
  if (s.length == 6) {
    s = 'FF$s';
  }
  if (s.length != 8) {
    return fallback;
  }
  final v = int.tryParse(s, radix: 16);
  return v == null ? fallback : Color(v);
}

/// 浅色：蓝色桌面上的白卡片、墨蓝的字和蓝线。红色只用于标题下的线和下一步操作，橙色表示待复习，绿色表示已记住。
const _light = ColorScheme(
  brightness: Brightness.light,
  primary: Color(0xFFCF0038),
  onPrimary: Color(0xFFFFFFFF),
  primaryContainer: Color(0xFFFFDFE1),
  onPrimaryContainer: Color(0xFF8A0026),
  secondary: Color(0xFFB83C0E),
  onSecondary: Color(0xFFFFFFFF),
  secondaryContainer: Color(0xFFDDEBF7),
  onSecondaryContainer: Color(0xFF14204A),
  tertiary: Color(0xFF0B7350),
  onTertiary: Color(0xFFFFFFFF),
  tertiaryContainer: Color(0xFFCDEBDA),
  onTertiaryContainer: Color(0xFF07402C),
  error: Color(0xFFA8002D),
  onError: Color(0xFFFFFFFF),
  errorContainer: Color(0xFFFCDAD6),
  onErrorContainer: Color(0xFF7A130D),
  surface: Color(0xFFFFFFFF),
  onSurface: Color(0xFF14204A),
  onSurfaceVariant: Color(0xFF3F4C76),
  surfaceDim: Color(0xFFBCD7F0),
  surfaceBright: Color(0xFFFFFFFF),
  surfaceContainerLowest: Color(0xFFFFFFFF),
  surfaceContainerLow: Color(0xFFF4F8FC),
  surfaceContainer: Color(0xFFEAF2F9),
  surfaceContainerHigh: Color(0xFFDDEBF7),
  surfaceContainerHighest: Color(0xFFCFE1F2),
  outline: Color(0xFF5B6EA5),
  outlineVariant: Color(0xFFA8CBEA),
  shadow: Color(0xFF14204A),
  scrim: Color(0xFF000000),
  inverseSurface: Color(0xFF14204A),
  onInverseSurface: Color(0xFFFFFFFF),
  inversePrimary: Color(0xFFFF8E99),
  surfaceTint: Color(0x00000000),
);

/// 深色：夜里的桌面，卡片是深蓝纸。
const _dark = ColorScheme(
  brightness: Brightness.dark,
  primary: Color(0xFFFF7F90),
  onPrimary: Color(0xFF2B0009),
  primaryContainer: Color(0xFF551A31),
  onPrimaryContainer: Color(0xFFFFDADC),
  secondary: Color(0xFFFFAE94),
  onSecondary: Color(0xFF3F0F00),
  secondaryContainer: Color(0xFF2C3A68),
  onSecondaryContainer: Color(0xFFEAF0FC),
  tertiary: Color(0xFF5FD6A6),
  onTertiary: Color(0xFF00301E),
  tertiaryContainer: Color(0xFF14453A),
  onTertiaryContainer: Color(0xFFC3F2DC),
  error: Color(0xFFFFB4AB),
  onError: Color(0xFF55100A),
  errorContainer: Color(0xFF7A1C14),
  onErrorContainer: Color(0xFFFFDAD5),
  surface: Color(0xFF1A2547),
  onSurface: Color(0xFFEAF0FC),
  onSurfaceVariant: Color(0xFFB3C0E2),
  surfaceDim: Color(0xFF0E1630),
  surfaceBright: Color(0xFF33457A),
  surfaceContainerLowest: Color(0xFF1A2547),
  surfaceContainerLow: Color(0xFF1E2A4F),
  surfaceContainer: Color(0xFF223058),
  surfaceContainerHigh: Color(0xFF2A3863),
  surfaceContainerHighest: Color(0xFF33457A),
  outline: Color(0xFF8396CC),
  outlineVariant: Color(0xFF38497D),
  shadow: Color(0xFF000000),
  scrim: Color(0xFF000000),
  inverseSurface: Color(0xFFEAF0FC),
  onInverseSurface: Color(0xFF14204A),
  inversePrimary: Color(0xFFCF0038),
  surfaceTint: Color(0x00000000),
);

/// 状态栏和手势条都透明，图标的深浅跟着页面走。
SystemUiOverlayStyle systemBars(Brightness brightness) {
  final icons = brightness == Brightness.dark ? Brightness.light : Brightness.dark;
  return SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarBrightness: brightness,
    statusBarIconBrightness: icons,
    systemNavigationBarColor: Colors.transparent,
    // 有些手机会在透明的手势条后面自己垫一层半透明的白，桌面就断成两截。
    systemNavigationBarContrastEnforced: false,
    systemNavigationBarIconBrightness: icons,
  );
}

/// 可以换的桌面颜色（浅色、深色），亮度都与默认的蓝色桌面相近，字和白卡片一样清楚。
const deskTones = {
  'rose': (Color(0xFFF4CCD4), Color(0xFF2A1023)),
  'ocean': (Color(0xFFA9DCDE), Color(0xFF07232B)),
  'forest': (Color(0xFFC0DFC4), Color(0xFF0C241A)),
};

/// 某个背景的桌面颜色；没有自己的颜色时是默认的蓝色桌面。
Color deskColor(String background, Brightness brightness) => switch (deskTones[background]) {
  (final light, final dark) => brightness == Brightness.dark ? dark : light,
  null => (brightness == Brightness.dark ? _dark : _light).surfaceDim,
};

/// 换了桌面以后，标签和选中行的底色跟着桌面走，卡片和字不变。
ColorScheme _onDesk(ColorScheme scheme, String desk) {
  final dark = scheme.brightness == Brightness.dark;
  if (desk == 'image') {
    // 图片深浅不一，桌面上的说明文字用更接近墨色的字。
    return scheme.copyWith(onSurfaceVariant: dark ? const Color(0xFFCBD5EF) : const Color(0xFF28335C));
  }
  if (!deskTones.containsKey(desk)) return scheme;
  final tone = deskColor(desk, scheme.brightness);
  Color tint(double paper) => Color.lerp(tone, scheme.surfaceContainerLowest, paper)!;
  return scheme.copyWith(
    surfaceDim: tone,
    surfaceContainerLow: tint(.84),
    surfaceContainer: tint(.68),
    surfaceContainerHigh: tint(.5),
    surfaceContainerHighest: tint(.3),
    secondaryContainer: tint(.5),
  );
}

/// 构建应用主题。颜色、圆角和选中样式集中在这里，各页面不再单独指定。[desk] 是外观设置里选的背景。
ThemeData buildMemoswishTheme({Brightness brightness = Brightness.dark, String desk = 'default'}) {
  final scheme = _onDesk(brightness == Brightness.dark ? _dark : _light, desk);
  final base = ThemeData(useMaterial3: true, colorScheme: scheme);
  // 字号沿用 Material，排版测量与大字号规则不受影响；去掉默认的额外字距。
  // 全 App 只用常规和粗体两种字重：很多手机的中文字体没有中间字重，用 500、600 时
  // 同一行里的数字和字母会比汉字粗一截。
  TextStyle? tight(TextStyle? style, [FontWeight? weight]) => style?.copyWith(letterSpacing: 0, fontWeight: weight);
  final m = base.textTheme;
  final text = m.copyWith(
    // 写在卡片上的标题用楷体，其余沿用系统字体。
    headlineSmall: m.headlineSmall?.merge(written(28)),
    titleLarge: m.titleLarge?.merge(written(26)),
    titleMedium: m.titleMedium?.merge(written(20, height: 1.3)),
    titleSmall: tight(m.titleSmall, FontWeight.w700),
    bodyLarge: tight(m.bodyLarge),
    bodyMedium: tight(m.bodyMedium),
    bodySmall: tight(m.bodySmall),
    labelLarge: tight(m.labelLarge, FontWeight.w700),
    labelMedium: tight(m.labelMedium, FontWeight.w400),
    labelSmall: tight(m.labelSmall, FontWeight.w400),
  );
  final dark = scheme.brightness == Brightness.dark;
  final corner = BorderRadius.circular(ReadingLayout.fieldRadius);
  // 卡片、按钮和输入框都用同一种墨线描边。
  final edge = BorderSide(color: dark ? scheme.outline : scheme.onSurface, width: Paper.edgeWidth);
  // 浮在页面上的菜单、短通知和对话框：同一种底色、细边和柔和阴影。
  final floating = dark ? scheme.surfaceContainerHigh : scheme.surfaceContainerLowest;
  final button = ReadingLayout.buttonStyle.copyWith(
    shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: corner)),
    animationDuration: const Duration(milliseconds: 120),
    // 大字号下折成几行时仍然居中。
    foregroundBuilder: (context, _, child) => DefaultTextStyle.merge(textAlign: TextAlign.center, child: child!),
  );
  final field = OutlineInputBorder(borderRadius: corner, borderSide: edge);
  return base.copyWith(
    textTheme: text,
    scaffoldBackgroundColor: scheme.surface,
    // 顶栏与页面同一张纸，不另设底色。
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: text.titleLarge?.copyWith(color: scheme.onSurface),
      // 标题栏透明时框架会当成黑底，状态栏的图标变成白色，浅色页面上看不见。
      systemOverlayStyle: systemBars(brightness),
    ),
    // 短通知是一张浮起的小卡片，操作用中性胶囊按钮。
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: floating,
      actionTextColor: scheme.onSecondaryContainer,
      actionBackgroundColor: scheme.secondaryContainer,
      closeIconColor: scheme.onSurfaceVariant,
      elevation: 6,
      shape: RoundedRectangleBorder(borderRadius: corner, side: edge),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: scheme.inverseSurface, borderRadius: BorderRadius.circular(4)),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    ),
    cardTheme: CardThemeData(
      color: scheme.surfaceContainerLowest,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(ReadingLayout.cardRadius), side: edge),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surface,
      modalBackgroundColor: scheme.surface,
      dragHandleColor: scheme.outline,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(ReadingLayout.sheetRadius)),
        side: edge,
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: floating,
      elevation: 12,
      titleTextStyle: written(22, height: 4 / 3, color: scheme.onSurface),
      contentTextStyle: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(ReadingLayout.sheetRadius), side: edge),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: floating,
      elevation: 6,
      shape: RoundedRectangleBorder(borderRadius: corner, side: edge),
    ),
    // 从几个值里选一个时像一排小卡片，选中的涂黑；页面顶部的筛选用 PlainChips。
    chipTheme: ChipThemeData(
      color: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected) ? scheme.inverseSurface : scheme.surfaceContainerLowest,
      ),
      showCheckmark: false,
      side: WidgetStateBorderSide.resolveWith(
        (states) => states.contains(WidgetState.disabled) ? BorderSide(color: scheme.outlineVariant) : edge,
      ),
      labelStyle: text.bodyLarge?.copyWith(
        fontSize: 15,
        color: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.selected) ? scheme.onInverseSurface : scheme.onSurface,
        ),
      ),
      shape: RoundedRectangleBorder(borderRadius: corner),
    ),
    // 关着的开关是空的，打开后填满红色；圆点大小不变。
    switchTheme: SwitchThemeData(
      thumbIcon: const WidgetStatePropertyAll(Icon(Icons.circle, color: Colors.transparent)),
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? scheme.onPrimary
            : scheme.outline.withValues(alpha: states.contains(WidgetState.disabled) ? 0.38 : 1),
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? scheme.primary.withValues(alpha: states.contains(WidgetState.disabled) ? 0.38 : 1)
            : Colors.transparent,
      ),
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? Colors.transparent
            : scheme.outline.withValues(alpha: states.contains(WidgetState.disabled) ? 0.38 : 1),
      ),
      trackOutlineWidth: const WidgetStatePropertyAll(1.5),
    ),
    sliderTheme: SliderThemeData(
      trackHeight: 3,
      inactiveTrackColor: scheme.outlineVariant,
      activeTickMarkColor: Colors.transparent,
      inactiveTickMarkColor: Colors.transparent,
      valueIndicatorColor: scheme.inverseSurface,
      valueIndicatorTextStyle: text.labelMedium?.copyWith(color: scheme.onInverseSurface),
    ),
    // 展开的内容和其他行一样写在一条蓝线上。
    expansionTileTheme: ExpansionTileThemeData(
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: 16),
      shape: Border(bottom: BorderSide(color: scheme.outlineVariant)),
      collapsedShape: Border(bottom: BorderSide(color: scheme.outlineVariant)),
    ),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant, thickness: 1),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerLowest,
      border: field,
      enabledBorder: field,
      // 正在填写用墨色粗边；红色只表示这一栏有问题。
      focusedBorder: field.copyWith(borderSide: BorderSide(color: scheme.onSurface, width: 2)),
      errorBorder: field.copyWith(borderSide: BorderSide(color: scheme.error)),
      focusedErrorBorder: field.copyWith(borderSide: BorderSide(color: scheme.error, width: 2)),
      // 名称写在框的上方，框内上下留白相等，文字居中。
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      hintStyle: text.bodyLarge?.copyWith(color: scheme.onSurfaceVariant),
    ),
    textButtonTheme: TextButtonThemeData(style: button.copyWith(textStyle: WidgetStatePropertyAll(written(18)))),
    filledButtonTheme: FilledButtonThemeData(
      style: button.copyWith(
        textStyle: WidgetStatePropertyAll(written(18)),
        padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 16)),
        side: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled) ? BorderSide.none : edge,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: button.copyWith(
        textStyle: WidgetStatePropertyAll(written(18)),
        padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 12)),
        // 次要按钮用墨色文字，红色只留给主要操作。
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.disabled) ? scheme.onSurface.withValues(alpha: 0.38) : scheme.onSurface,
        ),
        side: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.focused)
              ? BorderSide(color: scheme.primary, width: 2)
              : states.contains(WidgetState.disabled)
              ? BorderSide(color: scheme.outlineVariant)
              : edge,
        ),
      ),
    ),
    pageTransitionsTheme: PageTransitionsTheme(
      builders: {
        for (final entry in const PageTransitionsTheme().builders.entries)
          entry.key: AccessiblePageTransitionsBuilder(entry.value),
      },
    ),
  );
}

/// 对协议提供的任意颜色应用 AA 文本对比度下限。
double contrastRatio(Color first, Color second) {
  final a = first.computeLuminance();
  final b = second.computeLuminance();
  return ((a > b ? a : b) + 0.05) / ((a > b ? b : a) + 0.05);
}

Color readableAccent(Color color, Color background) {
  final opaque = color.withValues(alpha: 1);
  if (contrastRatio(opaque, background) >= 7) return opaque;
  final target = background.computeLuminance() > 0.5 ? Colors.black : Colors.white;
  for (var step = 1; step <= 20; step++) {
    final candidate = Color.lerp(opaque, target, step / 20)!;
    if (contrastRatio(candidate, background) >= 7) return candidate;
  }
  return target;
}
