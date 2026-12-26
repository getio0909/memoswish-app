import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../accessibility/motion.dart';
import '../appearance/appearance_controller.dart';
import '../l10n/localization.dart';
import '../layout/app_sheet.dart';
import '../layout/setting_row.dart';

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
    return SettingChoice<CardTextSize>(
      key: const ValueKey('card-text-size'),
      icon: Icons.format_size,
      title: s.cardTextSize,
      value: current,
      options: [for (final size in CardTextSize.values) SheetOption(size, label(size))],
      onChanged: (size) async {
        try {
          await ref.read(appearanceProvider.notifier).setCardTextSize(size);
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
