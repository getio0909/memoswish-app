/// 学习统计与重点记忆库抽屉（展示 FSRS 记忆统计与已收藏卡片列表）。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors.dart';
import '../../../domain/domain.dart';
import '../../accessibility/motion.dart';
import '../../l10n/localization.dart';
import '../../layout/app_sheet.dart';
import '../../layout/metric_tile.dart';
import '../../layout/notice.dart';
import '../../layout/paper.dart';
import '../../layout/reading_layout.dart';
import '../../layout/setting_row.dart';
import '../../providers.dart';
import '../feed_controller.dart';
import '../reader_screen.dart';
import 'deep_explain_drawer.dart';
import 'study_activity.dart';

/// 弹出学习统计与重点记忆库底部面板。
Future<void> showStatsAndStarredSheet(BuildContext context, {String? deckId}) {
  return showModalBottomSheet<void>(
    context: context,
    sheetAnimationStyle: motionStyleOf(context),
    isScrollControlled: true,
    builder: (context) => StatsAndStarredSheet(deckId: deckId),
  );
}

/// 学习统计与重点收藏卡片抽屉组件。
class StatsAndStarredSheet extends ConsumerStatefulWidget {
  /// 构造。
  const StatsAndStarredSheet({super.key, this.deckId});

  /// 当前过滤的卡组 ID（为空表示全部卡组）。
  final String? deckId;

  @override
  ConsumerState<StatsAndStarredSheet> createState() => _StatsAndStarredSheetState();
}

class _StatsAndStarredSheetState extends ConsumerState<StatsAndStarredSheet> {
  LearningStats? _stats;
  List<LearnCard> _starred = const [];
  bool _statsLoading = true;
  bool _starredLoading = true;
  Object? _statsError;
  Object? _starredError;
  bool _statsDemo = false;
  bool _starredDemo = false;
  Set<String> _pendingIds = {};
  Set<String> _missingIds = {};

  Object? _session;
  bool get _current => mounted && identical(_session, ref.read(sessionProvider));

  @override
  void initState() {
    super.initState();
    _session = ref.read(sessionProvider);
    unawaited(_loadStats());
    unawaited(_loadStarred());
  }

  Future<void> _loadStats() async {
    if (!_current) return;
    setState(() {
      _statsLoading = true;
      _statsError = null;
    });
    final result = await ref.read(feedRepositoryProvider).fetchStats(deckId: widget.deckId);
    if (!_current) return;
    setState(() {
      _statsLoading = false;
      _statsDemo = result is Demo<LearningStats>;
      switch (result) {
        case RepositoryData<LearningStats>(:final value):
          _stats = value;
        case Failed<LearningStats>(:final error):
          _statsError = error;
      }
    });
  }

  Future<void> _loadStarred() async {
    if (!_current) return;
    setState(() {
      _starredLoading = true;
      _starredError = null;
    });
    final result = await ref.read(feedRepositoryProvider).fetchStarredCards(deckId: widget.deckId);
    if (!_current) return;
    final pending = ref.read(feedControllerProvider.notifier).pendingFavorites;
    final local = [
      for (final card in pending.values)
        if (card != null && (widget.deckId == null || card.deckId == widget.deckId)) card,
    ];
    final remote = result is RepositoryData<List<LearnCard>> ? result.value : <LearnCard>[];
    final confirmed = remote.map((card) => card.id).toSet();
    final seen = <String>{};
    setState(() {
      _starredLoading = false;
      _starredDemo = result is Demo<List<LearnCard>>;
      _starredError = result is Failed<List<LearnCard>> ? result.error : null;
      _pendingIds = local.map((card) => card.id).where((id) => !confirmed.contains(id)).toSet();
      _missingIds = {
        for (final entry in pending.entries)
          if (entry.value == null && !confirmed.contains(entry.key)) entry.key,
      };
      _pendingIds.addAll(_missingIds);
      _starred = [...local, ...remote].where((card) => seen.add(card.id)).toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!identical(_session, ref.watch(sessionProvider))) return const SizedBox.shrink();
    final stats = _stats;
    final s = stringsOf(context);
    // 断网时三处都读不到，只说一次。
    final offline = _statsError is NetworkException;
    return FractionallySizedBox(
      heightFactor: 0.94,
      child: FocusTraversalGroup(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SheetHeader(title: stringsOf(context).learningStatsTitle, inset: 20),
              const SizedBox(height: 8),
              // 学习节奏最常看，放在数字汇总之前。
              if (ref.watch(sessionProvider) case final session?
                  when !offline && session.mode != ConnectionMode.demo && session.serverInfo.supportsStudyInsights) ...[
                StudyActivitySection(deckId: widget.deckId),
                const SizedBox(height: 16),
              ],
              if (_statsLoading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 28),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_statsError case final error?)
                Notice(
                  messageKey: const ValueKey('stats-error'),
                  title: s.statsLoadFailed,
                  message: localizedError(s, error),
                  tone: NoticeTone.error,
                  action: s.retry,
                  onAction: () {
                    unawaited(_loadStats());
                    if (offline) unawaited(_loadStarred());
                  },
                )
              else if (stats != null) ...[
                if (_statsDemo) Text(stringsOf(context).demoModeBadge),
                _StatsLedger(stats: stats),
              ],
              if (_starredDemo) Text(stringsOf(context).demoModeBadge),
              if (_pendingIds.isNotEmpty)
                Text('${stringsOf(context).pendingFavorites} (${localizedNumber(context, _pendingIds.length)})'),
              if (_starredLoading) const Center(child: CircularProgressIndicator()),
              if (!offline || _starred.isNotEmpty) ...[
                const SizedBox(height: 24),
                Semantics(
                  header: true,
                  child: Text(
                    // 没读到时不写数目，免得像是一张也没收藏。
                    _starredLoading || _starredError != null
                        ? s.starredLibraryTitle
                        : '${s.starredLibraryTitle} (${localizedNumber(context, _starred.length)})',
                    style: ReadingLayout.sectionTitle(context),
                  ),
                ),
                const SizedBox(height: 2),
                const HeadLine(),
                const SizedBox(height: ReadingLayout.gap),
              ],
              if (_starredError case final error? when !offline) ...[
                Notice(
                  messageKey: const ValueKey('starred-error'),
                  title: s.starredLoadFailed,
                  message: localizedError(s, error),
                  tone: NoticeTone.error,
                  action: s.retry,
                  onAction: _loadStarred,
                ),
                const SizedBox(height: ReadingLayout.gap),
              ],
              if (!_starredLoading && _starredError == null && _starred.isEmpty)
                Text(
                  stringsOf(context).emptyStarredCards,
                  style: ReadingLayout.description.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                )
              else
                for (final card in _starred)
                  RowLine(
                    child: ListTile(
                      key: ValueKey('starred-card-${card.id}'),
                      contentPadding: EdgeInsets.zero,
                      title: Text(card.front.title, style: Theme.of(context).textTheme.titleMedium),
                      subtitle: Text(
                        card.back.title.isNotEmpty ? card.back.title : card.front.primaryText,
                        maxLines: 1,
                        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                      ),
                      trailing: IconButton(
                        tooltip: stringsOf(context).explainCard,
                        icon: const Icon(Icons.subject, size: 20),
                        onPressed: () => showDeepExplainDrawer(
                          context,
                          card,
                          deck: ref
                              .read(feedControllerProvider)
                              .decks
                              .where((deck) => deck.id == card.deckId)
                              .firstOrNull,
                        ),
                      ),
                      onTap: () {
                        final closeReader = ref.read(feedControllerProvider.notifier).openReader();
                        Navigator.of(context)
                            .push(motionPageRoute<void>(context, builder: (_) => ReaderScreen(card: card)))
                            .whenComplete(closeReader);
                      },
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 汇总数字像账本一样逐行写。
class _StatsLedger extends StatelessWidget {
  const _StatsLedger({required this.stats});

  final LearningStats stats;

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    return Column(
      children: [
        for (final (label, value, highlighted) in [
          (s.statsDueCards, localizedNumber(context, stats.dueCards), stats.dueCards > 0),
          (s.statsRetrievability, stats.seenCards == 0 ? '–' : s.hitRate(stats.averageRetrievability), false),
          (s.statsSeenCards, localizedNumber(context, stats.seenCards), false),
          (s.statsTotalCards, localizedNumber(context, stats.totalCards), false),
          (s.statsStarredCards, localizedNumber(context, stats.starredCards), false),
          (s.statsExposures, localizedNumber(context, stats.totalExposures), false),
        ])
          MetricRow(label: label, value: value, highlighted: highlighted),
      ],
    );
  }
}
