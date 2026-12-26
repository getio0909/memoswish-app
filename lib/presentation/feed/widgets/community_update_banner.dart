import 'package:flutter/material.dart';

import '../../l10n/localization.dart';
import '../../layout/app_sheet.dart';
import '../../layout/reading_layout.dart';

class CommunityUpdateBanner extends StatelessWidget {
  const CommunityUpdateBanner({
    super.key,
    required this.title,
    required this.onDismiss,
    required this.onUpdate,
    required this.compact,
  });

  final String title;
  final VoidCallback onDismiss;
  final VoidCallback onUpdate;
  final bool compact;

  Widget _buildCompact(BuildContext context) {
    final s = stringsOf(context);
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      liveRegion: true,
      child: IconButton(
        style: ReadingLayout.buttonStyle.copyWith(
          backgroundColor: WidgetStatePropertyAll(colors.primaryContainer),
          foregroundColor: WidgetStatePropertyAll(colors.onPrimaryContainer),
        ),
        tooltip: s.catalogDeckAction(s.communityNew, title),
        icon: const Icon(Icons.system_update_alt),
        onPressed: () => showActionSheet(
          context,
          title: title,
          actions: [
            SheetAction(
              s.communityUpdateAction,
              onUpdate,
              key: const ValueKey('community-source-update'),
              icon: Icons.system_update_alt,
              hint: s.communityNew,
            ),
            SheetAction(
              s.communityDismissUpdate,
              onDismiss,
              key: const ValueKey('dismiss-community-update'),
              icon: Icons.close,
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (compact) return _buildCompact(context);
    final s = stringsOf(context);
    final theme = Theme.of(context);
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 18;
    return Semantics(
      container: true,
      child: Material(
        color: theme.colorScheme.secondaryContainer,
        borderRadius: BorderRadius.circular(ReadingLayout.groupRadius),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(12, 4, 4, 4),
          child: Row(
            children: [
              Icon(Icons.system_update_alt, size: 20, color: theme.colorScheme.onSurfaceVariant),
              const SizedBox(width: 8),
              Expanded(
                child: Semantics(
                  liveRegion: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleSmall),
                      if (!largeText) Text(s.communityNew, style: ReadingLayout.metadata),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                key: const ValueKey('community-source-update'),
                onPressed: onUpdate,
                style: OutlinedButton.styleFrom(
                  backgroundColor: theme.colorScheme.surfaceContainerLowest,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                ),
                child: Text(
                  s.communityUpdateAction,
                  semanticsLabel: s.catalogDeckAction(s.communityUpdateAction, title),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                key: const ValueKey('dismiss-community-update'),
                style: ReadingLayout.buttonStyle,
                tooltip: s.communityDismissUpdate,
                onPressed: onDismiss,
                icon: const Icon(Icons.close),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
