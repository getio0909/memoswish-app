import 'package:flutter/material.dart';

import '../../l10n/localization.dart';
import '../../layout/reading_layout.dart';

class StudyLoadingCard extends StatelessWidget {
  const StudyLoadingCard({super.key});

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final theme = Theme.of(context);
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
                Text(s.loading, style: theme.textTheme.labelMedium),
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
