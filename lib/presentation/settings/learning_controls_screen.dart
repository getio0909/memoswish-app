/// 保持率和隐藏清单只使用服务端确认状态；失败不进入另一个离线队列。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/api/memoswish_api.dart';
import '../../domain/domain.dart';
import '../accessibility/motion.dart';
import '../feed/feed_controller.dart';
import '../l10n/localization.dart';
import '../layout/reading_layout.dart';
import '../layout/screen_list.dart';
import '../layout/section_card.dart';
import '../providers.dart';

bool supportsLearningControls(Session? session) {
  if (session == null || session.mode == ConnectionMode.demo) return false;
  final parts = session.serverInfo.protocolVersion.split('.');
  return parts.length >= 2 && parts[0] == '2' && (int.tryParse(parts[1]) ?? 0) >= 22;
}

/// 今天的新卡是否已达到本人设置的上限；空信息流据此说明原因。
final dailyNewCardLimitReachedProvider = FutureProvider.autoDispose<bool>((ref) async {
  final preferences = await ref.watch(apiProvider)?.learnerPreferences();
  final limit = preferences?.newCardsPerDay;
  return limit != null && (preferences?.newCardsToday ?? 0) >= limit;
}, retry: (_, _) => null);

class LearningControlsScreen extends ConsumerStatefulWidget {
  const LearningControlsScreen({super.key});
  @override
  ConsumerState<LearningControlsScreen> createState() => _LearningControlsScreenState();
}

class _LearningControlsScreenState extends ConsumerState<LearningControlsScreen> {
  late final Session? original;
  @override
  void initState() {
    super.initState();
    original = ref.read(sessionProvider);
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final offline = ref.watch(feedControllerProvider.select((v) => v.offlineMode || v.demoMode));
    final s = stringsOf(context);
    if (!identical(session, original) || !supportsLearningControls(session) || offline) {
      return Scaffold(
        appBar: ReadingLayout.appBar(context, title: s.learningControls),
        body: Padding(padding: const EdgeInsets.all(24), child: Text(s.controlsUnavailable)),
      );
    }
    final api = ref.watch(apiProvider);
    return Scaffold(
      appBar: ReadingLayout.appBar(context, title: s.learningControls),
      body: api == null
          ? Text(s.controlsUnavailable)
          : LearningControlsPanel(
              key: ObjectKey(session),
              api: api,
              onSaved: () {
                if (identical(ref.read(sessionProvider), original) && ref.read(feedControllerProvider).items.isEmpty) {
                  ref.read(feedControllerProvider.notifier).retry();
                }
              },
            ),
    );
  }
}

class LearningControlsPanel extends StatefulWidget {
  const LearningControlsPanel({super.key, required this.api, this.onSaved});
  final VoidCallback? onSaved;
  final MemoswishApi api;
  @override
  State<LearningControlsPanel> createState() => _LearningControlsPanelState();
}

class _LearningControlsPanelState extends State<LearningControlsPanel> {
  LearnerPreferences? preferences;
  List<LearnerCardControl> hidden = [];
  String? after;
  double value = 0.9;
  bool busy = false, failed = false, saved = false;
  final resuming = <String>{};

  /// 读取期间恢复的卡片；较早的响应里可能还有它们。
  final _resumed = <String>{};
  int generation = 0;
  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    generation++;
    super.dispose();
  }

  Future<void> _load({bool more = false}) async {
    final own = ++generation;
    _resumed.clear();
    setState(() {
      busy = true;
      failed = false;
      saved = false;
    });
    try {
      final p = await widget.api.learnerPreferences();
      final page = await widget.api.hiddenCards(after: more ? after : null);
      if (!mounted || own != generation) return;
      setState(() {
        preferences = p;
        value = p.effectiveRetention;
        final items = page.items.where((item) => !_resumed.contains(item.cardId));
        hidden = [if (more) ...hidden, ...items];
        after = page.nextAfter;
      });
    } catch (_) {
      if (mounted && own == generation) {
        setState(() {
          failed = true;
        });
      }
    } finally {
      if (mounted && own == generation) {
        setState(() {
          busy = false;
        });
      }
    }
  }

  Future<void> _mutate(Future<void> Function() run) async {
    final own = ++generation;
    setState(() {
      busy = true;
      failed = false;
      saved = false;
    });
    try {
      await run();
      if (!mounted || own != generation) return;
      widget.onSaved?.call();
      await _load();
      if (mounted && !failed) {
        setState(() {
          saved = true;
        });
      }
    } catch (_) {
      if (mounted && own == generation) {
        setState(() {
          failed = true;
          busy = false;
        });
      }
    }
  }

  /// 恢复后只移除这一张，保留已读的页和滚动位置；失败时说明原因并留在原处。
  Future<void> _resume(LearnerCardControl control) async {
    if (!resuming.add(control.cardId)) return;
    setState(() {});
    final s = stringsOf(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await widget.api.setCardControl(
        control.cardId,
        CardControlCommand(expectedRevision: control.revision, action: 'resume'),
      );
      if (!mounted) return;
      _resumed.add(control.cardId);
      setState(() => hidden = hidden.where((item) => item.cardId != control.cardId).toList());
      widget.onSaved?.call();
      messenger.showMotionSnackBar(SnackBar(content: Text(s.controlsSaved)), tone: MessageTone.success);
    } catch (_) {
      if (mounted) messenger.showMotionSnackBar(SnackBar(content: Text(s.controlsUnsaved)), tone: MessageTone.error);
    } finally {
      if (mounted) setState(() => resuming.remove(control.cardId));
    }
  }

  Future<void> _setRetention(LearnerPreferences current, double? retention) => _mutate(
    () => widget.api.setRetention(RetentionCommand(expectedRevision: current.revision, desiredRetention: retention)),
  );

  Future<void> _setDailyLimit(LearnerPreferences current, int? limit) => _mutate(
    () => widget.api.setRetention(
      RetentionCommand.dailyLimit(
        expectedRevision: current.revision,
        newCardsPerDay: limit,
        utcOffsetMinutes: DateTime.now().timeZoneOffset.inMinutes,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final p = preferences;
    final theme = Theme.of(context);
    final help = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    const inset = EdgeInsets.all(16);
    return ScreenList(
      padding: const EdgeInsets.all(16),
      spacing: ReadingLayout.gap,
      children: [
        if (busy) ...[const LinearProgressIndicator(), Text(s.controlsSaving)],
        if (failed) Semantics(liveRegion: true, child: Text(s.controlsUnsaved)),
        if (saved) Semantics(liveRegion: true, child: Text(s.controlsSaved)),
        // 旧服务端不返回今日新卡数，也就不支持每日上限。
        if (p case LearnerPreferences(:final newCardsToday?, :final newCardsPerDay))
          SectionCard(
            title: s.dailyNewTitle,
            padding: inset,
            spacing: 12,
            children: [
              Text(s.dailyNewHelp, style: help),
              Wrap(
                spacing: ReadingLayout.gap,
                children: [
                  for (final limit in <int?>{null, 5, 10, 20, 50, newCardsPerDay})
                    ChoiceChip(
                      key: ValueKey('daily-new-${limit ?? 'none'}'),
                      label: Text(limit == null ? s.dailyNewNoLimit : localizedNumber(context, limit)),
                      selected: limit == newCardsPerDay,
                      // 当前选项保持可用外观，再次点按不会重复提交。
                      onSelected: busy || failed
                          ? null
                          : (_) {
                              if (limit != newCardsPerDay) _setDailyLimit(p, limit);
                            },
                    ),
                ],
              ),
              Text(s.dailyNewToday(newCardsToday)),
            ],
          ),
        SectionCard(
          title: s.retentionLabel,
          padding: inset,
          spacing: 12,
          children: [
            Text(s.retentionHelp, style: help),
            if (p != null) ...[
              Row(
                spacing: ReadingLayout.gap,
                children: [
                  Text(s.hitRate(value), style: theme.textTheme.titleLarge?.copyWith(color: theme.colorScheme.primary)),
                  Expanded(
                    child: Semantics(
                      label: s.retentionLabel,
                      child: Slider(
                        value: value.clamp(0.5, 0.99),
                        min: 0.5,
                        max: 0.99,
                        divisions: 49,
                        label: s.hitRate(value),
                        semanticFormatterCallback: s.hitRate,
                        onChanged: busy || failed
                            ? null
                            : (v) => setState(() {
                                value = v;
                                saved = false;
                              }),
                      ),
                    ),
                  ),
                ],
              ),
              FilledButton(
                onPressed: busy || failed ? null : () => _setRetention(p, value),
                child: Text(s.controlsSave),
              ),
              if (p.recommendedRetention case final recommended? when recommended != p.effectiveRetention) ...[
                Text(s.retentionSuggested(s.hitRate(recommended)), style: help),
                OutlinedButton(
                  key: const ValueKey('use-suggested-retention'),
                  onPressed: busy || failed ? null : () => _setRetention(p, recommended),
                  child: Text(s.retentionUseSuggested),
                ),
              ],
              TextButton(
                onPressed: busy || failed ? null : () => _setRetention(p, null),
                child: Text(s.controlsDefault),
              ),
            ],
          ],
        ),
        SectionCard(
          title: s.hiddenCards,
          padding: inset,
          spacing: 12,
          children: [
            if (hidden.isEmpty && !busy) Text(s.hiddenEmpty, style: help),
            for (final control in hidden)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SelectableText(control.cardTitle ?? control.cardId, style: theme.textTheme.titleMedium),
                  Text(control.suspended ? s.hiddenSuspended : s.hiddenBuried, style: help),
                  const SizedBox(height: ReadingLayout.gap),
                  Tooltip(
                    message: control.cardTitle ?? control.cardId,
                    child: OutlinedButton(
                      onPressed: busy || failed || resuming.contains(control.cardId) ? null : () => _resume(control),
                      child: Text(s.resumeCard),
                    ),
                  ),
                ],
              ),
            if (after != null)
              OutlinedButton(onPressed: busy || failed ? null : () => _load(more: true), child: Text(s.hiddenMore)),
          ],
        ),
        TextButton.icon(onPressed: busy ? null : _load, icon: const Icon(Icons.refresh), label: Text(s.controlsReload)),
      ],
    );
  }
}
