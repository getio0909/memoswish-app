/// 应用配对主题与可读性颜色。
library;

import 'package:flutter/material.dart';

import 'accessibility/motion.dart';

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

  /// 协议给卡片的默认背景，等同于未指定颜色。
  static const defaultCardBackground = Color(0xFF101018);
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

/// 浅色：中性暖白页面和白色卡片。标志红只留给下一步操作，橙色表示待复习，绿色表示已记住。
const _light = ColorScheme(
  brightness: Brightness.light,
  primary: Color(0xFFCF0038),
  onPrimary: Color(0xFFFFFFFF),
  primaryContainer: Color(0xFFFFE4E5),
  onPrimaryContainer: Color(0xFF8A0026),
  secondary: Color(0xFFB83C0E),
  onSecondary: Color(0xFFFFFFFF),
  secondaryContainer: Color(0xFFF0E9E6),
  onSecondaryContainer: Color(0xFF1F1A1B),
  tertiary: Color(0xFF0B7350),
  onTertiary: Color(0xFFFFFFFF),
  tertiaryContainer: Color(0xFFD8F1E5),
  onTertiaryContainer: Color(0xFF07402C),
  error: Color(0xFFB3261E),
  onError: Color(0xFFFFFFFF),
  errorContainer: Color(0xFFFCDAD6),
  onErrorContainer: Color(0xFF7A130D),
  surface: Color(0xFFFAF8F6),
  onSurface: Color(0xFF1F1A1B),
  onSurfaceVariant: Color(0xFF5C5354),
  surfaceDim: Color(0xFFE2DCD9),
  surfaceBright: Color(0xFFFAF8F6),
  surfaceContainerLowest: Color(0xFFFFFFFF),
  surfaceContainerLow: Color(0xFFF6F3F1),
  surfaceContainer: Color(0xFFF3EFEC),
  surfaceContainerHigh: Color(0xFFEAE5E2),
  surfaceContainerHighest: Color(0xFFE2DCD9),
  outline: Color(0xFF837879),
  outlineVariant: Color(0xFFE6E0DD),
  shadow: Color(0xFF000000),
  scrim: Color(0xFF000000),
  inverseSurface: Color(0xFF2B2526),
  onInverseSurface: Color(0xFFF7F2F0),
  inversePrimary: Color(0xFFFF8E99),
  surfaceTint: Color(0x00000000),
);

/// 深色：中性近黑页面，卡片以亮度区分层次。
const _dark = ColorScheme(
  brightness: Brightness.dark,
  primary: Color(0xFFFF6B7D),
  onPrimary: Color(0xFF2B0009),
  primaryContainer: Color(0xFF4A1722),
  onPrimaryContainer: Color(0xFFFFDADC),
  secondary: Color(0xFFFFAE94),
  onSecondary: Color(0xFF3F0F00),
  secondaryContainer: Color(0xFF332E31),
  onSecondaryContainer: Color(0xFFF5F0F0),
  tertiary: Color(0xFF5FD6A6),
  onTertiary: Color(0xFF00301E),
  tertiaryContainer: Color(0xFF123D2D),
  onTertiaryContainer: Color(0xFFC3F2DC),
  error: Color(0xFFFFB4AB),
  onError: Color(0xFF55100A),
  errorContainer: Color(0xFF7A1C14),
  onErrorContainer: Color(0xFFFFDAD5),
  surface: Color(0xFF121012),
  onSurface: Color(0xFFF5F0F0),
  onSurfaceVariant: Color(0xFFCFC5C6),
  surfaceDim: Color(0xFF121012),
  surfaceBright: Color(0xFF3A3537),
  surfaceContainerLowest: Color(0xFF1D1A1C),
  surfaceContainerLow: Color(0xFF181517),
  surfaceContainer: Color(0xFF1D1A1C),
  surfaceContainerHigh: Color(0xFF292527),
  surfaceContainerHighest: Color(0xFF332E31),
  outline: Color(0xFF978C8E),
  outlineVariant: Color(0xFF3A3537),
  shadow: Color(0xFF000000),
  scrim: Color(0xFF000000),
  inverseSurface: Color(0xFFF5F0F0),
  onInverseSurface: Color(0xFF2B2526),
  inversePrimary: Color(0xFFCF0038),
  surfaceTint: Color(0x00000000),
);

/// 构建应用主题。颜色、圆角和选中样式集中在这里，各页面不再单独指定。
ThemeData buildMemoswishTheme({Brightness brightness = Brightness.dark}) {
  final scheme = brightness == Brightness.dark ? _dark : _light;
  final base = ThemeData(useMaterial3: true, colorScheme: scheme);
  // 只调整字重与行高；字号沿用 Material，排版测量与大字号规则不受影响。
  final text = base.textTheme.copyWith(
    headlineSmall: base.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
    titleLarge: base.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
    titleMedium: base.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600, letterSpacing: 0),
    titleSmall: base.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600, letterSpacing: 0),
    labelLarge: base.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600, letterSpacing: 0),
  );
  final field = OutlineInputBorder(
    borderRadius: BorderRadius.circular(ReadingLayout.fieldRadius),
    borderSide: BorderSide(color: scheme.outline),
  );
  return base.copyWith(
    textTheme: text,
    scaffoldBackgroundColor: Colors.transparent,
    // 滚动后保持同一底色，避免顶栏突然变灰。
    appBarTheme: AppBarTheme(backgroundColor: scheme.surface, elevation: 0, scrolledUnderElevation: 0),
    // 短通知是一张浮起的小卡片，操作用中性胶囊按钮。
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: scheme.brightness == Brightness.dark
          ? scheme.surfaceContainerHigh
          : scheme.surfaceContainerLowest,
      actionTextColor: scheme.onSecondaryContainer,
      actionBackgroundColor: scheme.secondaryContainer,
      closeIconColor: scheme.onSurfaceVariant,
      elevation: 6,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(ReadingLayout.fieldRadius),
        side: BorderSide(color: scheme.outlineVariant),
      ),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: scheme.inverseSurface, borderRadius: BorderRadius.circular(8)),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    ),
    cardTheme: CardThemeData(
      color: scheme.surfaceContainerLowest,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(ReadingLayout.cardRadius),
        side: BorderSide(color: scheme.outlineVariant),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surface,
      modalBackgroundColor: scheme.surface,
      dragHandleColor: scheme.outline,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(ReadingLayout.sheetRadius)),
      ),
    ),
    dialogTheme: DialogThemeData(backgroundColor: scheme.surface),
    popupMenuTheme: PopupMenuThemeData(
      color: scheme.brightness == Brightness.dark ? scheme.surfaceContainerHigh : scheme.surfaceContainerLowest,
      elevation: 6,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(ReadingLayout.fieldRadius),
        side: BorderSide(color: scheme.outlineVariant),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surfaceContainer,
      indicatorColor: scheme.secondaryContainer,
      elevation: 0,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) =>
            IconThemeData(color: states.contains(WidgetState.selected) ? scheme.primary : scheme.onSurfaceVariant),
      ),
    ),
    // 选中状态用墨色描边和对勾，红色留给下一步操作。
    chipTheme: ChipThemeData(
      backgroundColor: scheme.surfaceContainerLowest,
      selectedColor: scheme.secondaryContainer,
      checkmarkColor: scheme.onSecondaryContainer,
      side: WidgetStateBorderSide.resolveWith(
        (states) => BorderSide(
          color: states.contains(WidgetState.selected)
              ? scheme.onSurface
              : states.contains(WidgetState.disabled)
              ? scheme.outlineVariant
              : scheme.outline,
        ),
      ),
      shape: const StadiumBorder(),
    ),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant, thickness: 1),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerLowest,
      border: field,
      enabledBorder: field,
      focusedBorder: field.copyWith(borderSide: BorderSide(color: scheme.primary, width: 2)),
    ),
    textButtonTheme: const TextButtonThemeData(style: ReadingLayout.buttonStyle),
    filledButtonTheme: const FilledButtonThemeData(style: ReadingLayout.buttonStyle),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: ReadingLayout.buttonStyle.copyWith(
        // 次要按钮用墨色文字，红色只留给主要操作。
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.disabled) ? scheme.onSurface.withValues(alpha: 0.38) : scheme.onSurface,
        ),
        side: WidgetStateProperty.resolveWith(
          (states) => BorderSide(
            color: states.contains(WidgetState.focused)
                ? scheme.primary
                : states.contains(WidgetState.disabled)
                ? scheme.outlineVariant
                : scheme.outline,
          ),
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
