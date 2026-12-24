import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../accessibility/motion.dart';
import '../accessibility/motion_dropdown.dart';
import '../l10n/localization.dart';
import '../layout/reading_layout.dart';
import 'appearance_controller.dart';

class AppearanceSettings extends ConsumerWidget {
  const AppearanceSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(appearanceProvider);
    final controller = ref.read(appearanceProvider.notifier);
    final s = stringsOf(context);
    Future<void> run(Future<void> Function() action) async {
      try {
        await action();
      } catch (_) {
        if (context.mounted) {
          ScaffoldMessenger.of(context)
              .showMotionSnackBar(SnackBar(content: Text(s.appearanceError)), tone: MessageTone.error);
        }
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: ReadingLayout.gap,
      children: [
        ListTile(
          leading: const Icon(Icons.contrast),
          title: Text(s.themeMode),
          subtitle: Semantics(
            label: s.themeMode,
            child: MotionDropdown<ThemeMode>(
              key: const ValueKey('theme-mode'),
              isExpanded: true,
              value: state.mode,
              items: [
                DropdownMenuItem(value: ThemeMode.system, child: Text(s.themeSystem)),
                DropdownMenuItem(value: ThemeMode.light, child: Text(s.themeLight)),
                DropdownMenuItem(value: ThemeMode.dark, child: Text(s.themeDark)),
              ],
              onChanged: (value) {
                if (value != null) run(() => controller.setMode(value));
              },
            ),
          ),
        ),
        ListTile(
          leading: const Icon(Icons.wallpaper),
          title: Text(s.customBackground),
          subtitle: Semantics(
            label: s.customBackground,
            child: MotionDropdown<String>(
              key: const ValueKey('background-choice'),
              isExpanded: true,
              value: state.background,
              items: [
                DropdownMenuItem(value: 'default', child: Text(s.backgroundDefault)),
                DropdownMenuItem(value: 'rose', child: Text(s.backgroundRose)),
                DropdownMenuItem(value: 'ocean', child: Text(s.backgroundOcean)),
                DropdownMenuItem(value: 'forest', child: Text(s.backgroundForest)),
                if (state.background == 'image') DropdownMenuItem(value: 'image', child: Text(s.backgroundImage)),
              ],
              onChanged: (value) {
                if (value != null && value != 'image') run(() => controller.select(value));
              },
            ),
          ),
        ),
        ListTile(
          leading: const Icon(Icons.image_outlined),
          title: Text(s.backgroundImage),
          subtitle: Text(s.backgroundLocalOnly),
          trailing: IconButton(
            key: const ValueKey('background-pick'),
            tooltip: s.backgroundPick,
            icon: const Icon(Icons.photo_library_outlined),
            onPressed: () => run(controller.pick),
          ),
        ),
        if (state.background == 'image') ...[
          ListTile(
            leading: const Icon(Icons.brightness_low),
            title: Text(s.backgroundDim),
            subtitle: Semantics(
              label: s.backgroundDim,
              child: Slider(
                key: const ValueKey('background-dim'),
                value: state.dim,
                max: 0.8,
                semanticFormatterCallback: s.hitRate,
                onChanged: (value) => run(() => controller.adjust(dim: value)),
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.blur_on),
            title: Text(s.backgroundBlur),
            subtitle: Semantics(
              label: s.backgroundBlur,
              child: Slider(
                key: const ValueKey('background-blur'),
                value: state.blur,
                max: 20,
                semanticFormatterCallback: (value) => s.backgroundBlurValue(value.round()),
                onChanged: (value) => run(() => controller.adjust(blur: value)),
              ),
            ),
          ),
        ],
        TextButton.icon(
          key: const ValueKey('background-reset'),
          icon: const Icon(Icons.restore),
          label: Text(s.backgroundReset),
          onPressed: () => run(() => controller.select('default')),
        ),
      ],
    );
  }
}
