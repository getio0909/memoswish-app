import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/domain.dart';
import '../connect/connect_controller.dart';
import '../l10n/localization.dart';
import '../layout/metric_tile.dart';
import '../layout/notice.dart';
import '../layout/paper.dart';
import '../layout/reading_layout.dart';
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

    final server = demo || session == null
        ? null
        : isPublic
        ? s.publicServer(s.appName)
        : serverLabel(session.serverInfo, session.baseUrl);
    const inset = 16.0;
    final width = MediaQuery.sizeOf(context).width;

    Widget entry(String title, VoidCallback? onTap, {Key? key}) => RowLine(
      key: key,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 60),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(inset, 14, 12, 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: written(23, color: onTap == null ? theme.disabledColor : theme.colorScheme.onSurface),
                  ),
                ),
                Icon(Icons.chevron_right, size: 20, color: theme.colorScheme.outline),
              ],
            ),
          ),
        ),
      ),
    );

    return Scaffold(
      backgroundColor: Paper.desk,
      body: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: EdgeInsets.symmetric(horizontal: width < 600 ? Paper.deskMargin : 28, vertical: 16),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: ReadingLayout.maxWidth),
                child: PaperCard(
                  under: 2,
                  child: Material(
                    type: MaterialType.transparency,
                    child: RuledRest(
                      // 整张卡片铺到底栏上方，下面空着的地方留蓝线。
                      minHeight: constraints.maxHeight - 32,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(inset, 14, inset, 6),
                            child: Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 12,
                              children: [
                                Semantics(
                                  header: true,
                                  child: Text(name, style: written(30, color: theme.colorScheme.onSurface)),
                                ),
                                if (server != null)
                                  Text(
                                    server,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const HeadLine(),
                          if (ref.watch(appUpdateProvider) != null)
                            const Padding(
                              padding: EdgeInsets.symmetric(horizontal: inset),
                              child: AppUpdateTile(),
                            ),
                          if (stats case AsyncData(:final value))
                            for (final (label, count, highlighted) in [
                              (s.statsDueCards, value.dueCards, value.dueCards > 0),
                              (s.statsSeenCards, value.seenCards, false),
                            ])
                              MetricRow(
                                label: label,
                                value: localizedNumber(context, count),
                                semanticsLabel: s.profileMetric(label, count),
                                highlighted: highlighted,
                                inset: inset,
                              )
                          else if (stats?.isLoading == true)
                            Padding(padding: const EdgeInsets.all(inset), child: Text(s.loading))
                          else if (stats?.hasError == true)
                            Padding(
                              padding: const EdgeInsets.all(inset),
                              child: Notice(
                                message: s.statsLoadFailed,
                                action: s.retry,
                                onAction: () => ref.invalidate(_profileStatsProvider),
                              ),
                            ),
                          const RowLine(child: SizedBox(height: 28)),
                          entry(s.contentTitle, onContent, key: const ValueKey('content-entry')),
                          entry(s.libraryTitle, onLibrary),
                          if (onPublish != null)
                            entry(s.sharedDecksTitle, onPublish, key: const ValueKey('publish-entry')),
                          entry(
                            s.settings,
                            () => openPage(context, const SettingsScreen()),
                            key: const ValueKey('settings-entry'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
