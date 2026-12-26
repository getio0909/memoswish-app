import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/domain.dart';
import '../connect/connect_controller.dart';
import '../l10n/localization.dart';
import '../layout/metric_tile.dart';
import '../layout/name_avatar.dart';
import '../layout/notice.dart';
import '../layout/reading_layout.dart';
import '../layout/screen_list.dart';
import '../layout/section_card.dart';
import '../layout/setting_row.dart';
import '../providers.dart';
import '../settings/app_update.dart';
import '../settings/server_info_provider.dart';
import '../settings/settings_screen.dart';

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
    final name = demo ? s.demoModeBadge : session?.user?.displayName ?? s.accountTitle;
    final isPublic =
        !demo && session != null && publicUrl != null && AccountScope.canonicalServer(session.baseUrl) == publicUrl;

    return Scaffold(
      appBar: ReadingLayout.appBar(context, title: s.navProfile),
      body: ScreenList(
        spacing: ReadingLayout.sectionGap,
        children: [
          if (ref.watch(appUpdateProvider) != null) const SectionCard.rows(children: [AppUpdateTile()]),
          SectionCard(
            padding: const EdgeInsets.all(16),
            spacing: 12,
            children: [
              Row(
                spacing: 12,
                children: [
                  NameAvatar(name: name),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 2,
                      children: [
                        Semantics(header: true, child: Text(name, style: ReadingLayout.sectionHeading)),
                        if (!demo && session != null)
                          Text(
                            isPublic ? s.publicServer(s.appName) : serverLabel(session.serverInfo, session.baseUrl),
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
                Notice(
                  message: s.statsLoadFailed,
                  action: s.retry,
                  onAction: () => ref.invalidate(_profileStatsProvider),
                ),
            ],
          ),
          SectionCard.rows(
            children: [
              SettingRow(
                key: const ValueKey('content-entry'),
                icon: Icons.edit_note,
                title: s.contentTitle,
                hint: s.profileContentHint,
                onTap: onContent,
              ),
              SettingRow(
                icon: Icons.local_library_outlined,
                title: s.libraryTitle,
                hint: s.profileLibraryHint,
                onTap: onLibrary,
              ),
              if (onPublish != null)
                SettingRow(
                  key: const ValueKey('publish-entry'),
                  icon: Icons.public,
                  title: s.sharedDecksTitle,
                  hint: s.profileSharedHint,
                  onTap: onPublish,
                ),
            ],
          ),
          SectionCard.rows(
            children: [
              SettingRow(
                key: const ValueKey('settings-entry'),
                icon: Icons.settings_outlined,
                title: s.settings,
                hint: s.profileSettingsHint,
                onTap: () => openPage(context, const SettingsScreen()),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
