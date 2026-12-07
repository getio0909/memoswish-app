import 'package:flutter/material.dart';

import '../../accessibility/study_actions.dart';
import '../../l10n/localization.dart';
import '../../layout/reading_layout.dart';

class CardActionBar extends StatelessWidget {
  const CardActionBar({
    super.key,
    required this.callbacks,
    required this.isFavorite,
    required this.muted,
    required this.onMute,
    required this.onReplay,
    required this.canInteract,
    required this.side,
  });
  final Map<StudyAction, VoidCallback?> callbacks;
  final bool isFavorite;
  final bool muted;
  final VoidCallback onMute;
  final VoidCallback? onReplay;
  final bool Function() canInteract;
  final bool side;

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final secondary = [
      (s.previousCard, Icons.arrow_upward, callbacks[StudyAction.previous]),
      (s.nextCard, Icons.arrow_downward, callbacks[StudyAction.next]),
      (s.deepExplainTitle, Icons.psychology_outlined, callbacks[StudyAction.explanation]),
      (muted ? s.unmute : s.mute, muted ? Icons.volume_off : Icons.volume_up, onMute),
      if (onReplay != null) (s.replay, Icons.replay, onReplay),
      if (callbacks[StudyAction.hide] != null) (s.hideCard, Icons.visibility_off, callbacks[StudyAction.hide]),
    ];
    final flip = StudyActionButton(label: s.flip, icon: Icons.flip, onPressed: callbacks[StudyAction.flip]);
    final favorite = StudyActionButton(
      label: s.favorite,
      selected: isFavorite,
      icon: isFavorite ? Icons.favorite : Icons.favorite_border,
      onPressed: callbacks[StudyAction.favorite],
    );
    final reader = TextButton.icon(
      style: TextButton.styleFrom(minimumSize: const Size(48, 48), padding: const EdgeInsets.symmetric(horizontal: 4)),
      onPressed: callbacks[StudyAction.reader],
      icon: const Icon(Icons.menu_book_outlined, size: ReadingLayout.actionIcon),
      label: Text(s.readFullContent),
    );
    if (side) {
      return SingleChildScrollView(
        child: Wrap(
          alignment: WrapAlignment.center,
          children: [
            flip,
            favorite,
            for (final (label, icon, callback) in secondary)
              StudyActionButton(label: label, icon: icon, onPressed: callback),
            reader,
          ],
        ),
      );
    }
    final more = StudyActionButton(
      label: s.cardMoreActions,
      icon: Icons.more_horiz,
      onPressed: () async {
        if (!canInteract()) return;
        final action = await showModalBottomSheet<VoidCallback>(
          context: context,
          useSafeArea: true,
          showDragHandle: true,
          isScrollControlled: true,
          builder: (sheet) => SafeArea(
            top: false,
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final (label, icon, callback) in secondary)
                  ListTile(
                    title: Text(label),
                    leading: Icon(icon),
                    enabled: callback != null,
                    minTileHeight: 48,
                    onTap: callback == null ? null : () => Navigator.pop(sheet, callback),
                  ),
              ],
            ),
          ),
        );
        if (context.mounted && canInteract()) action?.call();
      },
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: Theme.of(context).colorScheme.outlineVariant)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final label = ReadingLayout.textWidth(context, s.readFullContent, Theme.of(context).textTheme.labelLarge!);
            final stacked =
                3 * ReadingLayout.touchTarget + 3 * ReadingLayout.actionGap + label + ReadingLayout.actionIcon + 16 >
                constraints.maxWidth;
            final buttons = Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              spacing: ReadingLayout.actionGap,
              children: [
                flip,
                favorite,
                if (!stacked) Expanded(child: reader),
                more,
              ],
            );
            return stacked ? Column(mainAxisSize: MainAxisSize.min, children: [reader, buttons]) : buttons;
          },
        ),
      ),
    );
  }
}
