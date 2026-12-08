import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/domain.dart';
import '../accessibility/motion.dart';
import '../connect/connect_controller.dart';
import '../l10n/localization.dart';
import '../layout/reading_layout.dart';
import '../layout/screen_list.dart';
import '../providers.dart';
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
    final isPublic =
        !demo && session != null && publicUrl != null && AccountScope.canonicalServer(session.baseUrl) == publicUrl;

    void open(Widget page) => Navigator.of(context).push(motionPageRoute<void>(context, builder: (_) => page));

    return Scaffold(
      appBar: ReadingLayout.appBar(context, title: s.navProfile),
      body: ScreenList(
        compactTiles: true,
        children: [
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            elevation: 0,
            color: theme.colorScheme.surfaceContainer,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      demo ? s.demoModeBadge : session?.user?.displayName ?? s.account,
                      style: ReadingLayout.sectionHeading,
                    ),
                  ),
                  if (!demo && session != null) Text(isPublic ? s.publicServer(s.appName) : session.serverInfo.name),
                  if (stats case AsyncData(:final value))
                    Wrap(
                      spacing: 16,
                      runSpacing: 4,
                      children: [
                        Text(s.profileMetric(s.statsDueCards, value.dueCards)),
                        Text(s.profileMetric(s.statsSeenCards, value.seenCards)),
                      ],
                    )
                  else if (stats?.isLoading == true)
                    Text(s.loading)
                  else if (stats?.hasError == true)
                    TextButton(onPressed: () => ref.invalidate(_profileStatsProvider), child: Text(s.statsLoadFailed)),
                ],
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.local_library_outlined),
            title: Text(s.libraryTitle),
            subtitle: Text(s.profileLibraryHint),
            onTap: onLibrary,
          ),
          const SizedBox(height: 8),
          ListTile(
            key: const ValueKey('content-entry'),
            leading: const Icon(Icons.edit_note),
            title: Text(s.contentTitle),
            subtitle: Text(s.profileContentHint),
            onTap: onContent,
          ),
          if (onPublish != null) ...[
            const SizedBox(height: 8),
            ListTile(leading: const Icon(Icons.publish), title: Text(s.communityPublish), onTap: onPublish),
          ],
          if (session != null && session.isOpaque && session.serverInfo.supportsAccessInventory) ...[
            const SizedBox(height: 8),
            ListTile(
              leading: const Icon(Icons.security_outlined),
              title: Text(s.accessTitle),
              onTap: () => open(AccessScreen(session: session)),
            ),
          ],
          if (session != null && !demo) ...[
            const SizedBox(height: 8),
            ListTile(
              leading: const Icon(Icons.hub_outlined),
              title: Text(s.mcpHelpTitle),
              onTap: () => open(McpHelpScreen(session: session)),
            ),
          ],
          const SizedBox(height: 8),
          ListTile(leading: const Icon(Icons.tune), title: Text(s.settings), onTap: () => open(const SettingsScreen())),
        ],
      ),
    );
  }
}
