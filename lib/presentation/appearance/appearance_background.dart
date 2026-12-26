import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'appearance_controller.dart';
import 'card_content_scale.dart';

/// 最小主题遮罩覆盖任意图片与预设，图片调暗位于遮罩下方。
const backgroundScrimLight = 0.94;
const backgroundScrimDark = 0.90;

class BackgroundSelection extends InheritedWidget {
  const BackgroundSelection({super.key, required this.custom, required super.child});
  final bool custom;
  static bool customOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<BackgroundSelection>()?.custom ?? false;
  @override
  bool updateShouldNotify(BackgroundSelection oldWidget) => custom != oldWidget.custom;
}

/// 内置背景的颜色；设置页的色样用同一份。
const backgroundColors = {
  'rose': [Color(0xFFC44A71), Color(0xFF35234D)],
  'ocean': [Color(0xFF007D92), Color(0xFF183563)],
  'forest': [Color(0xFF237C60), Color(0xFF237C60)],
};

class AppearanceBackground extends ConsumerWidget {
  const AppearanceBackground({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appearance = ref.watch(appearanceProvider);
    final scheme = Theme.of(context).colorScheme;
    final colors = backgroundColors[appearance.background] ?? [scheme.surface, scheme.surface];
    Widget background = DecoratedBox(
      decoration: BoxDecoration(gradient: LinearGradient(colors: colors)),
    );
    if (appearance.background == 'image') {
      background = FutureBuilder(
        future: ref.read(appearanceStoreProvider).file(appearance.image),
        builder: (context, snapshot) => snapshot.data == null
            ? const SizedBox.expand()
            : Image.file(
                snapshot.data!,
                fit: BoxFit.cover,
                gaplessPlayback: false,
                cacheWidth: 2048,
                errorBuilder: (_, _, _) => const SizedBox.expand(),
              ),
      );
      if (appearance.blur > 0) {
        background = ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: appearance.blur, sigmaY: appearance.blur),
          child: background,
        );
      }
    }
    final minimum = scheme.brightness == Brightness.light ? backgroundScrimLight : backgroundScrimDark;
    return BackgroundSelection(
      custom: appearance.background != 'default',
      child: ColoredBox(
        color: scheme.surface,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Positioned.fill(child: ExcludeSemantics(child: background)),
            if (appearance.background == 'image')
              Positioned.fill(
                child: ColoredBox(
                  key: const ValueKey('background-dimming'),
                  color: Colors.black.withValues(alpha: appearance.dim),
                ),
              ),
            Positioned.fill(
              child: ColoredBox(
                key: const ValueKey('background-readability-scrim'),
                color: scheme.surface.withValues(alpha: minimum),
              ),
            ),
            CardTextSizeScope(size: appearance.cardTextSize, child: child),
          ],
        ),
      ),
    );
  }
}
