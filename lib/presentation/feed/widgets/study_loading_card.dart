import 'package:flutter/material.dart';

import '../../../domain/domain.dart';
import '../../l10n/localization.dart';
import '../../layout/reading_layout.dart';
import 'card_face_title.dart';
import 'command_examples.dart';

class StudyLoadingCard extends StatelessWidget {
  const StudyLoadingCard({super.key, this.snapshot});

  final FeedSnapshot? snapshot;

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final theme = Theme.of(context);
    final card = snapshot?.page.items.firstOrNull?.card;
    return Align(
      alignment: Alignment.center,
      child: SingleChildScrollView(
        primary: false,
        padding: const EdgeInsets.all(ReadingLayout.faceInset),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Semantics(
            container: true,
            liveRegion: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [
                Text(card == null ? s.loading : s.cachedAt(snapshot!.acquiredAt), style: theme.textTheme.labelMedium),
                if (card != null) ...[
                  CardFaceTitle(title: card.front.title, command: commandTitle(card)),
                  if (card.front.subtitle case final meaning?) Text(meaning, style: ReadingLayout.description),
                ] else
                  for (final (width, height) in [(248.0, 32.0), (184.0, 16.0), (112.0, 16.0)])
                    Container(
                      width: width,
                      height: height,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
