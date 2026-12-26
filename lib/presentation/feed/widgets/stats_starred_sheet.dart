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
import '../../layout/reading_layout.dart';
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
                _StatsGrid(stats: stats),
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
                    style: ReadingLayout.groupHeading(context),
                  ),
                ),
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
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surfaceContainerLowest,
                    borderRadius: BorderRadius.circular(ReadingLayout.groupRadius),
                    border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
                  ),
                  child: Text(
                    stringsOf(context).emptyStarredCards,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                  ),
                )
              else
                for (final card in _starred)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      key: ValueKey('starred-card-${card.id}'),
                      tileColor: Theme.of(context).colorScheme.surfaceContainerLowest,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(ReadingLayout.groupRadius),
                        side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
                      ),
                      title: Text(card.front.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text(
                        card.back.title.isNotEmpty ? card.back.title : card.front.primaryText,
                        maxLines: 1,
                        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                      ),
                      trailing: IconButton(
                        tooltip: stringsOf(context).explainCard,
                        color: Theme.of(context).colorScheme.secondary,
                        icon: const Icon(Icons.auto_awesome, size: 18),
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

/// 汇总数字按可用宽度排成两列或三列，大字号时单列显示。
class _StatsGrid extends StatelessWidget {
  const _StatsGrid({required this.stats});

  final LearningStats stats;

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final tiles = [
      MetricTile(
        outlined: true,
        label: s.statsDueCards,
        value: localizedNumber(context, stats.dueCards),
        highlighted: stats.dueCards > 0,
      ),
      MetricTile(outlined: true, label: s.statsRetrievability, value: s.hitRate(stats.averageRetrievability)),
      MetricTile(outlined: true, label: s.statsSeenCards, value: localizedNumber(context, stats.seenCards)),
      MetricTile(outlined: true, label: s.statsTotalCards, value: localizedNumber(context, stats.totalCards)),
      MetricTile(outlined: true, label: s.statsStarredCards, value: localizedNumber(context, stats.starredCards)),
      MetricTile(outlined: true, label: s.statsExposures, value: localizedNumber(context, stats.totalExposures)),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        // 每格至少容纳约九个汉字或一个较长的英文标签。
        final minimum = MediaQuery.textScalerOf(context).scale(12) * 11;
        final columns = (constraints.maxWidth / minimum).floor().clamp(1, 3);
        return Column(
          spacing: ReadingLayout.gap,
          children: [
            for (var start = 0; start < tiles.length; start += columns)
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: ReadingLayout.gap,
                  children: [
                    for (var i = start; i < start + columns; i++)
                      Expanded(child: i < tiles.length ? tiles[i] : const SizedBox.shrink()),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}
