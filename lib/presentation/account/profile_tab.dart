import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/domain.dart';
import '../accessibility/motion.dart';
import '../connect/connect_controller.dart';
import '../l10n/localization.dart';
import '../layout/metric_tile.dart';
import '../layout/reading_layout.dart';
import '../layout/screen_list.dart';
import '../layout/section_card.dart';
import '../providers.dart';
import '../settings/app_update.dart';
import '../settings/settings_screen.dart';
import 'access_screen.dart';
import 'mcp_help_screen.dart';

final _profileStatsProvider = FutureProvider.autoDispose<LearningStats>(
  (ref) async => (await ref.watch(feedRepositoryProvider).fetchStats()).requireValue(),
  retry: (_, _) => null,
);

class ProfileTab extends ConsumerWidget {
  const ProfileTab({super.key, required this.active, required this.onLibrary, required this.onContent, this.onPublish});

  final bool active;
  final VoidCallback? onLibrary;
  final VoidCallback? onContent;
  final VoidCallback? onPublish;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = stringsOf(context);
    final session = ref.watch(sessionProvider);
    final stats = active ? ref.watch(_profileStatsProvider) : null;
    final theme = Theme.of(context);
    final demo = session?.mode == ConnectionMode.demo;
    final publicUrl = ref.watch(publicServerUrlProvider);
    final name = demo ? s.demoModeBadge : session?.user?.displayName ?? s.account;
    final isPublic =
        !demo && session != null && publicUrl != null && AccountScope.canonicalServer(session.baseUrl) == publicUrl;

    void open(Widget page) => Navigator.of(context).push(motionPageRoute<void>(context, builder: (_) => page));

    return Scaffold(
      appBar: ReadingLayout.appBar(context, title: s.navProfile),
      body: ScreenList(
        compactTiles: true,
        children: [
          if (ref.watch(appUpdateProvider) != null) const SectionCard(children: [AppUpdateTile()]),
          SectionCard(
            padding: const EdgeInsets.all(16),
            spacing: 12,
            children: [
              Row(
                spacing: 12,
                children: [
                  _Avatar(name: name),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 2,
                      children: [
                        Semantics(header: true, child: Text(name, style: ReadingLayout.sectionHeading)),
                        if (!demo && session != null)
                          Text(
                            isPublic ? s.publicServer(s.appName) : session.serverInfo.name,
                            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              if (stats case AsyncData(:final value))
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: ReadingLayout.gap,
                    children: [
                      for (final (label, count, highlighted) in [
                        (s.statsDueCards, value.dueCards, value.dueCards > 0),
                        (s.statsSeenCards, value.seenCards, false),
                      ])
                        Expanded(
                          child: MetricTile(
                            label: label,
                            value: localizedNumber(context, count),
                            semanticsLabel: s.profileMetric(label, count),
                            highlighted: highlighted,
                          ),
                        ),
                    ],
                  ),
                )
              else if (stats?.isLoading == true)
                Text(s.loading)
              else if (stats?.hasError == true)
                TextButton(onPressed: () => ref.invalidate(_profileStatsProvider), child: Text(s.statsLoadFailed)),
            ],
          ),
          const SizedBox(height: 16),
          SectionCard(
            children: [
              ListTile(
                leading: const Icon(Icons.local_library_outlined),
                title: Text(s.libraryTitle),
                subtitle: Text(s.profileLibraryHint),
                onTap: onLibrary,
              ),
              ListTile(
                key: const ValueKey('content-entry'),
                leading: const Icon(Icons.edit_note),
                title: Text(s.contentTitle),
                subtitle: Text(s.profileContentHint),
                onTap: onContent,
              ),
              if (onPublish != null)
                ListTile(leading: const Icon(Icons.publish), title: Text(s.communityPublish), onTap: onPublish),
              if (session != null && session.isOpaque && session.serverInfo.supportsAccessInventory)
                ListTile(
                  leading: const Icon(Icons.security_outlined),
                  title: Text(s.accessTitle),
                  onTap: () => open(AccessScreen(session: session)),
                ),
              if (session != null && !demo)
                ListTile(
                  leading: const Icon(Icons.hub_outlined),
                  title: Text(s.mcpHelpTitle),
                  onTap: () => open(McpHelpScreen(session: session)),
                ),
              ListTile(
                leading: const Icon(Icons.tune),
                title: Text(s.settings),
                onTap: () => open(const SettingsScreen()),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 用名字首字代替头像，不加载外部图片。
class _Avatar extends StatelessWidget {
  const _Avatar({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final initial = name.trim().characters.firstOrNull;
    return ExcludeSemantics(
      child: Container(
        width: 48,
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: scheme.primaryContainer, shape: BoxShape.circle),
        child: initial == null
            ? Icon(Icons.person, color: scheme.onPrimaryContainer)
            : Text(
                initial.toUpperCase(),
                textScaler: TextScaler.noScaling,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(color: scheme.onPrimaryContainer),
              ),
      ),
    );
  }
}
