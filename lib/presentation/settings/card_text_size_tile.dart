import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../accessibility/motion.dart';
import '../appearance/appearance_controller.dart';
import '../l10n/localization.dart';
import '../layout/reading_layout.dart';

class CardTextSizeTile extends ConsumerWidget {
  const CardTextSizeTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(appearanceProvider.select((state) => state.cardTextSize));
    final s = stringsOf(context);
    String label(CardTextSize size) => switch (size) {
      CardTextSize.smaller => s.cardTextSmaller,
      CardTextSize.standard => s.cardTextStandard,
      CardTextSize.larger => s.cardTextLarger,
    };
    return ListTile(
      key: const ValueKey('card-text-size'),
      leading: const Icon(Icons.format_size),
      title: Text(s.cardTextSize),
      subtitle: Text(label(current)),
      onTap: () async {
        final selected = await showDialog<CardTextSize>(
          context: context,
          animationStyle: motionStyleOf(context),
          builder: (dialog) => AlertDialog(
            scrollable: true,
            title: Text(s.cardTextSize, style: ReadingLayout.sectionHeading),
            contentPadding: const EdgeInsets.symmetric(vertical: ReadingLayout.gap),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: ReadingLayout.gap,
              children: [
                for (final size in CardTextSize.values)
                  ListTile(
                    title: Text(label(size)),
                    selected: size == current,
                    minTileHeight: ReadingLayout.touchTarget,
                    trailing: size == current ? const Icon(Icons.check) : null,
                    onTap: () => Navigator.pop(dialog, size),
                  ),
              ],
            ),
            actions: [TextButton(onPressed: () => Navigator.pop(dialog), child: Text(s.cancelAction))],
          ),
        );
        if (!context.mounted || selected == null || selected == current) return;
        try {
          await ref.read(appearanceProvider.notifier).setCardTextSize(selected);
        } catch (_) {
          if (context.mounted) {
            ScaffoldMessenger.of(context)
                .showMotionSnackBar(SnackBar(content: Text(s.appearanceError)), tone: MessageTone.error);
          }
        }
      },
    );
  }
}
