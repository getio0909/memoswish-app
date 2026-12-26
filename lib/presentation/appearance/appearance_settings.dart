import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../accessibility/motion.dart';
import '../l10n/app_localizations.dart';
import '../l10n/localization.dart';
import '../layout/app_sheet.dart';
import '../layout/reading_layout.dart';
import '../layout/screen_list.dart';
import '../layout/section_card.dart';
import '../layout/setting_row.dart';
import 'appearance_background.dart';
import 'appearance_controller.dart';

/// 外观保存失败时说明一句，界面保持原样。
Future<void> _run(BuildContext context, Future<void> Function() action) async {
  final s = stringsOf(context);
  try {
    await action();
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showMotionSnackBar(SnackBar(content: Text(s.appearanceError)), tone: MessageTone.error);
    }
  }
}

class ThemeModeTile extends ConsumerWidget {
  const ThemeModeTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = stringsOf(context);
    return SettingChoice<ThemeMode>(
      key: const ValueKey('theme-mode'),
      icon: Icons.contrast,
      title: s.themeMode,
      value: ref.watch(appearanceProvider.select((state) => state.mode)),
      options: [
        SheetOption(ThemeMode.system, s.themeSystem),
        SheetOption(ThemeMode.light, s.themeLight),
        SheetOption(ThemeMode.dark, s.themeDark),
      ],
      onChanged: (mode) => _run(context, () => ref.read(appearanceProvider.notifier).setMode(mode)),
    );
  }
}

String _backgroundLabel(AppLocalizations s, String background) => switch (background) {
  'rose' => s.backgroundRose,
  'ocean' => s.backgroundOcean,
  'forest' => s.backgroundForest,
  'image' => s.backgroundImage,
  _ => s.backgroundDefault,
};

class BackgroundTile extends ConsumerWidget {
  const BackgroundTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = stringsOf(context);
    return SettingRow(
      key: const ValueKey('background-entry'),
      icon: Icons.wallpaper,
      title: s.customBackground,
      value: _backgroundLabel(s, ref.watch(appearanceProvider.select((state) => state.background))),
      onTap: () => openPage(context, const BackgroundScreen()),
    );
  }
}

/// 背景铺在整个 App 后面，选中后这一页就是预览。
class BackgroundScreen extends StatelessWidget {
  const BackgroundScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: ReadingLayout.appBar(context, title: stringsOf(context).customBackground),
    body: const ScreenList(children: [BackgroundOptions()]),
  );
}

class BackgroundOptions extends ConsumerWidget {
  const BackgroundOptions({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(appearanceProvider);
    final controller = ref.read(appearanceProvider.notifier);
    final s = stringsOf(context);
    final photo = state.background == 'image';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: ReadingLayout.sectionGap,
      children: [
        SectionCard.rows(
          children: [
            for (final background in ['default', ...backgroundColors.keys])
              _BackgroundRow(
                key: ValueKey('background-$background'),
                swatch: _Swatch(colors: backgroundColors[background]),
                title: _backgroundLabel(s, background),
                selected: state.background == background,
                onTap: () => _run(context, () => controller.select(background)),
              ),
          ],
        ),
        SectionCard.rows(
          footnote: s.backgroundLocalOnly,
          children: [
            _BackgroundRow(
              key: const ValueKey('background-pick'),
              swatch: const Icon(Icons.photo_library_outlined, size: ReadingLayout.actionIcon),
              title: photo ? s.backgroundChange : s.backgroundPick,
              selected: photo,
              onTap: () => _run(context, controller.pick),
            ),
            if (photo) ...[
              SettingSlider(
                sliderKey: const ValueKey('background-dim'),
                icon: Icons.brightness_low,
                title: s.backgroundDim,
                value: state.dim,
                max: 0.8,
                format: s.hitRate,
                onChanged: (value) => _run(context, () => controller.adjust(dim: value)),
              ),
              SettingSlider(
                sliderKey: const ValueKey('background-blur'),
                icon: Icons.blur_on,
                title: s.backgroundBlur,
                value: state.blur,
                max: 20,
                format: (value) => localizedNumber(context, value.round()),
                onChanged: (value) => _run(context, () => controller.adjust(blur: value)),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _BackgroundRow extends StatelessWidget {
  const _BackgroundRow({
    super.key,
    required this.swatch,
    required this.title,
    required this.selected,
    required this.onTap,
  });

  final Widget swatch;
  final String title;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      selected: selected,
      child: SettingRow(
        leading: swatch,
        title: title,
        trailing: selected
            ? Icon(Icons.check, size: 20, color: Theme.of(context).colorScheme.primary)
            : const SizedBox.shrink(),
        onTap: onTap,
      ),
    ),
  );
}

class _Swatch extends StatelessWidget {
  const _Swatch({this.colors});

  final List<Color>? colors;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: ReadingLayout.actionIcon,
      height: ReadingLayout.actionIcon,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(colors: colors ?? [scheme.surface, scheme.surface]),
        border: Border.all(color: scheme.outline),
      ),
    );
  }
}
