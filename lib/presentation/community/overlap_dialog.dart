import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/domain.dart';
import '../accessibility/motion.dart';
import '../l10n/localization.dart';
import '../layout/reading_layout.dart';
import '../providers.dart';

Future<({bool join, String? deckId})?> showCommunityOverlap(
  BuildContext context,
  Session session,
  CommunityForkOverlap overlap,
) => showDialog(
  context: context,
  animationStyle: motionStyleOf(context),
  builder: (dialog) => Consumer(
    builder: (context, ref, _) {
      final s = stringsOf(context);
      final visible = identical(session, ref.watch(sessionProvider));
      return AlertDialog(
        scrollable: true,
        title: Text(s.communityOverlapTitle),
        content: visible
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final deck in overlap.decks) ...[
                    Semantics(header: true, child: Text(deck.title, style: Theme.of(context).textTheme.titleSmall)),
                    if (deck.sameLineage) Text(s.communityOverlapLineage),
                    Text(
                      overlap.scanLimited
                          ? s.communityOverlapPartial(deck.matchingCards, overlap.targetCardCount)
                          : s.communityOverlapCount(deck.matchingCards, overlap.targetCardCount),
                    ),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton(
                        style: ReadingLayout.buttonStyle,
                        onPressed: () => Navigator.pop(dialog, (join: false, deckId: deck.deckId)),
                        child: Text(s.communityOverlapOpen(deck.title)),
                      ),
                    ),
                    const SizedBox(height: ReadingLayout.gap),
                  ],
                  if (overlap.moreMatches) Text(s.communityOverlapMore),
                ],
              )
            : Text(s.communityUnavailable),
        actionsOverflowButtonSpacing: ReadingLayout.gap,
        actions: [
          TextButton(
            style: ReadingLayout.buttonStyle,
            onPressed: () => Navigator.pop(dialog),
            child: Text(s.cancelAction),
          ),
          if (visible)
            FilledButton(
              style: ReadingLayout.buttonStyle,
              onPressed: () => Navigator.pop(dialog, (join: true, deckId: null)),
              child: Text(s.communityOverlapJoin),
            ),
        ],
      );
    },
  ),
);
