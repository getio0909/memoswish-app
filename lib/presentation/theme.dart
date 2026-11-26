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

/// 品牌色。
abstract final class BrandColors {
  /// 抖音红。
  static const accentRed = Color(0xFFFE2C55);

  /// 抖音青。
  static const accentCyan = Color(0xFF25F4EE);

  /// 纯黑背景。
  static const background = Color(0xFF000000);

  /// 卡片默认背景。
  static const surface = Color(0xFF101018);

  /// 次要文字。
  static const textSecondary = Color(0xB3FFFFFF);

  /// 未读字幕。
  static const textDim = Color(0x73FFFFFF);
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

/// 构建应用主题。
ThemeData buildMemoswishTheme({Brightness brightness = Brightness.dark}) {
  final scheme = ColorScheme.fromSeed(
    seedColor: BrandColors.accentRed,
    brightness: brightness,
    contrastLevel: brightness == Brightness.light ? 1 : 0.5,
    primary: brightness == Brightness.dark ? const Color(0xFFFF899F) : const Color(0xFFA80032),
    onPrimary: brightness == Brightness.dark ? Colors.black : Colors.white,
    secondary: brightness == Brightness.dark ? BrandColors.accentCyan : const Color(0xFF00676A),
    onSecondary: brightness == Brightness.dark ? Colors.black : Colors.white,
    surface: brightness == Brightness.dark ? BrandColors.surface : const Color(0xFFFFF8FA),
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: Colors.transparent,
    appBarTheme: AppBarTheme(backgroundColor: scheme.surface, elevation: 0),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder()),
    textButtonTheme: const TextButtonThemeData(style: ReadingLayout.buttonStyle),
    filledButtonTheme: const FilledButtonThemeData(style: ReadingLayout.buttonStyle),
    outlinedButtonTheme: const OutlinedButtonThemeData(style: ReadingLayout.buttonStyle),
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
