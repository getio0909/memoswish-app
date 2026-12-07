import 'package:flutter/material.dart';

import '../../accessibility/motion.dart';
import '../../l10n/localization.dart';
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
    return Semantics(
      liveRegion: true,
      child: PopupMenuButton<VoidCallback>(
        popUpAnimationStyle: motionStyleOf(context),
        style: ReadingLayout.buttonStyle.copyWith(
          backgroundColor: WidgetStatePropertyAll(Theme.of(context).colorScheme.primaryContainer),
          foregroundColor: WidgetStatePropertyAll(Theme.of(context).colorScheme.onPrimaryContainer),
        ),
        tooltip: s.catalogDeckAction(s.communityNew, title),
        icon: const Icon(Icons.system_update_alt),
        onSelected: (action) => action(),
        itemBuilder: (_) => [
          PopupMenuItem(
            key: const ValueKey('community-source-update'),
            value: onUpdate,
            child: Text(s.catalogDeckAction(s.communityUpdateAction, title)),
          ),
          PopupMenuItem(
            key: const ValueKey('dismiss-community-update'),
            value: onDismiss,
            child: Text(s.communityDismissUpdate),
          ),
        ],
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
        color: theme.colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(8, 4, 4, 4),
          child: Row(
            children: [
              Icon(Icons.system_update_alt, size: 20, color: theme.colorScheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Semantics(
                  liveRegion: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: largeText ? 2 : 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall,
                      ),
                      Text(s.communityNew, style: ReadingLayout.metadata),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                key: const ValueKey('community-source-update'),
                onPressed: onUpdate,
                style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8)),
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
