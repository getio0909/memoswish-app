/// 学习统计与重点记忆库抽屉（展示 FSRS 记忆统计与已收藏卡片列表）。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/domain.dart';
import '../../accessibility/motion.dart';
import '../../l10n/localization.dart';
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
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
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
    return FractionallySizedBox(
      heightFactor: 0.94,
      child: FocusTraversalGroup(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Align(alignment: AlignmentDirectional.centerEnd, child: CloseButton()),
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.outline,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Icon(Icons.insights, color: Theme.of(context).colorScheme.secondary),
                  const SizedBox(width: 8),
                  Text(
                    stringsOf(context).learningStatsTitle,
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (_statsLoading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 28),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_statsError != null) ...[
                Text(stringsOf(context).statsLoadFailed),
                Text(localizedError(stringsOf(context), _statsError!), key: const ValueKey('stats-error')),
                TextButton(onPressed: _loadStats, child: Text(stringsOf(context).retry)),
              ] else if (stats != null) ...[
                if (_statsDemo) Text(stringsOf(context).demoModeBadge),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _StatTile(
                      label: stringsOf(context).statsTotalCards,
                      value: localizedNumber(context, stats.totalCards),
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                    _StatTile(
                      label: stringsOf(context).statsSeenCards,
                      value: localizedNumber(context, stats.seenCards),
                      color: Theme.of(context).colorScheme.secondary,
                    ),
                    _StatTile(
                      label: stringsOf(context).statsDueCards,
                      value: localizedNumber(context, stats.dueCards),
                      color: Theme.of(context).colorScheme.tertiary,
                    ),
                    _StatTile(
                      label: stringsOf(context).statsStarredCards,
                      value: localizedNumber(context, stats.starredCards),
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    _StatTile(
                      label: stringsOf(context).statsRetrievability,
                      value: stringsOf(context).hitRate(stats.averageRetrievability),
                      color: Theme.of(context).colorScheme.secondary,
                    ),
                    _StatTile(
                      label: stringsOf(context).statsExposures,
                      value: localizedNumber(context, stats.totalExposures),
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ],
              if (ref.watch(sessionProvider) case final session?
                  when session.mode != ConnectionMode.demo && session.serverInfo.supportsStudyInsights) ...[
                const SizedBox(height: 24),
                StudyActivitySection(deckId: widget.deckId),
                const SizedBox(height: 24),
              ],
              if (_starredDemo) Text(stringsOf(context).demoModeBadge),
              if (_pendingIds.isNotEmpty)
                Text('${stringsOf(context).pendingFavorites} (${localizedNumber(context, _pendingIds.length)})'),
              for (final id in _missingIds)
                ListTile(title: Text(id), subtitle: Text(stringsOf(context).pendingFavorites)),
              if (_starredLoading) const Center(child: CircularProgressIndicator()),
              if (_starredError != null) ...[
                Text(stringsOf(context).starredLoadFailed),
                Text(localizedError(stringsOf(context), _starredError!), key: const ValueKey('starred-error')),
                TextButton(onPressed: _loadStarred, child: Text(stringsOf(context).retry)),
              ],
              const SizedBox(height: 24),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Icon(Icons.favorite, size: 18, color: Theme.of(context).colorScheme.primary),
                  const SizedBox(width: 6),
                  Text(
                    '${stringsOf(context).starredLibraryTitle} (${localizedNumber(context, _starred.length)})',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (!_starredLoading && _starredError == null && _starred.isEmpty)
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(12),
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
                      tileColor: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.06),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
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

class _StatTile extends StatelessWidget {
  const _StatTile({required this.label, required this.value, required this.color});

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: color),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}
