import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'appearance_controller.dart';
import 'card_content_scale.dart';

/// 自选图片上盖的桌面颜色的浓度：再深或再浅的图片，桌面上的字也看得清。
const imageDeskLight = 0.75;
const imageDeskDark = 0.80;

/// 卡片下面的桌面：默认的蓝色、内置颜色，或用户自己的图片。
class AppearanceDesk extends ConsumerWidget {
  const AppearanceDesk({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appearance = ref.watch(appearanceProvider);
    final scheme = Theme.of(context).colorScheme;
    if (appearance.background != 'image') return ColoredBox(color: scheme.surfaceDim);
    Widget image = FutureBuilder(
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
      image = ImageFiltered(
        imageFilter: ImageFilter.blur(sigmaX: appearance.blur, sigmaY: appearance.blur),
        child: image,
      );
    }
    return ExcludeSemantics(
      child: ColoredBox(
        color: scheme.surfaceDim,
        child: Stack(
          fit: StackFit.expand,
          children: [
            image,
            ColoredBox(
              key: const ValueKey('background-dimming'),
              color: Colors.black.withValues(alpha: appearance.dim),
            ),
            ColoredBox(
              key: const ValueKey('background-readability-scrim'),
              color: scheme.surfaceDim.withValues(
                alpha: scheme.brightness == Brightness.light ? imageDeskLight : imageDeskDark,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 桌面铺在整个 App 后面。三个首页透出桌面，其他页面是盖在上面的一张纸。
class AppearanceBackground extends ConsumerWidget {
  const AppearanceBackground({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Stack(
    fit: StackFit.expand,
    children: [
      const Positioned.fill(child: AppearanceDesk()),
      CardTextSizeScope(size: ref.watch(appearanceProvider.select((state) => state.cardTextSize)), child: child),
    ],
  );
}
