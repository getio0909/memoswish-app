/// 保持率和隐藏清单只使用服务端确认状态；失败不进入另一个离线队列。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/api/memoswish_api.dart';
import '../../domain/domain.dart';
import '../accessibility/motion.dart';
import '../feed/feed_controller.dart';
import '../feed/widgets/study_tip.dart';
import '../l10n/localization.dart';
import '../layout/notice.dart';
import '../layout/reading_layout.dart';
import '../layout/screen_list.dart';
import '../layout/section_card.dart';
import '../layout/setting_row.dart';
import '../providers.dart';

bool supportsLearningControls(Session? session) {
  if (session == null || session.mode == ConnectionMode.demo) return false;
  final parts = session.serverInfo.protocolVersion.split('.');
  return parts.length >= 2 && parts[0] == '2' && (int.tryParse(parts[1]) ?? 0) >= 22;
}

/// 设置首页显示当前计划；离开计划页后重新读取。
final learnerPreferencesProvider = FutureProvider.autoDispose<LearnerPreferences?>(
  (ref) async =>
      supportsLearningControls(ref.watch(sessionProvider)) ? await ref.watch(apiProvider)?.learnerPreferences() : null,
  retry: (_, _) => null,
);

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
        body: ScreenList(children: [Notice(message: s.controlsUnavailable)]),
      );
    }
    final api = ref.watch(apiProvider);
    return Scaffold(
      appBar: ReadingLayout.appBar(context, title: s.learningControls),
      body: api == null
          ? ScreenList(children: [Notice(message: s.controlsUnavailable)])
          : LearningControlsPanel(
              key: ObjectKey(session),
              api: api,
              reviews: const _ReviewPaceCard(),
              onSaved: () {
                if (identical(ref.read(sessionProvider), original) && ref.read(feedControllerProvider).items.isEmpty) {
                  ref.read(feedControllerProvider.notifier).retry();
                }
              },
            ),
    );
  }
}

/// 每天的复习上限只影响这台设备取卡，不改服务端的时间表。
class _ReviewPaceCard extends ConsumerWidget {
  const _ReviewPaceCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(sessionProvider)?.serverInfo.supportsReviewPortions != true) return const SizedBox.shrink();
    final s = stringsOf(context);
    final current = ref.watch(settingsProvider.select((settings) => settings.reviewsPerDay));
    return SectionCard(
      title: s.dailyReviewTitle,
      footnote: s.dailyReviewHelp,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      children: [
        Wrap(
          spacing: ReadingLayout.gap,
          runSpacing: 4,
          children: [
            for (final count in <int?>{null, ...reviewPaces, current})
              ChoiceChip(
                key: ValueKey('daily-reviews-${count ?? 'none'}'),
                label: Text(count == null ? s.dailyNewNoLimit : localizedNumber(context, count)),
                selected: count == current,
                showCheckmark: false,
                onSelected: (_) async {
                  if (count == current) return;
                  await ref.read(settingsProvider.notifier).setReviewsPerDay(count);
                  final feed = ref.read(feedControllerProvider.notifier);
                  if (!ref.read(feedControllerProvider).discovering) feed.retry();
                },
              ),
          ],
        ),
      ],
    );
  }
}

class LearningControlsPanel extends StatefulWidget {
  const LearningControlsPanel({super.key, required this.api, this.onSaved, this.reviews});
  final VoidCallback? onSaved;
  final MemoswishApi api;

  /// 存在本机的每日复习上限，排在每日新卡之后。
  final Widget? reviews;
  @override
  State<LearningControlsPanel> createState() => _LearningControlsPanelState();
}

class _LearningControlsPanelState extends State<LearningControlsPanel> {
  LearnerPreferences? preferences;
  List<LearnerCardControl> hidden = [];
  String? after;
  double value = 0.9;
  bool busy = false, failed = false;

  /// 读取失败的原因；保存结果不明时为空。
  Object? loadError;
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
    } catch (error) {
      if (mounted && own == generation) {
        setState(() {
          failed = true;
          loadError = error;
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
    });
    try {
      await run();
      if (!mounted || own != generation) return;
      widget.onSaved?.call();
      await _load();
      if (mounted && !failed) {
        ScaffoldMessenger.of(context)
            .showMotionSnackBar(SnackBar(content: Text(stringsOf(context).controlsSaved)), tone: MessageTone.success);
      }
    } catch (_) {
      if (mounted && own == generation) {
        setState(() {
          failed = true;
          loadError = null;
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
    final locked = busy || failed;
    return Column(
      children: [
        SizedBox(
          height: 3,
          child: busy ? LinearProgressIndicator(minHeight: 3, semanticsLabel: s.controlsSaving) : null,
        ),
        Expanded(
          child: ScreenList(
            spacing: ReadingLayout.sectionGap,
            children: [
              if (failed)
                Notice(
                  message: switch (loadError) {
                    final error? => localizedError(s, error),
                    null => s.controlsUnsaved,
                  },
                  tone: NoticeTone.error,
                  action: s.controlsReload,
                  onAction: _load,
                ),
              // 旧服务端不返回今日新卡数，也就不支持每日上限。
              if (p case LearnerPreferences(:final newCardsToday?, :final newCardsPerDay))
                SectionCard(
                  title: s.dailyNewTitle,
                  footnote: s.dailyNewHelp,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  spacing: 4,
                  children: [
                    Wrap(
                      spacing: ReadingLayout.gap,
                      runSpacing: 4,
                      children: [
                        for (final limit in <int?>{null, 5, 10, 20, 50, newCardsPerDay})
                          ChoiceChip(
                            key: ValueKey('daily-new-${limit ?? 'none'}'),
                            label: Text(limit == null ? s.dailyNewNoLimit : localizedNumber(context, limit)),
                            selected: limit == newCardsPerDay,
                            showCheckmark: false,
                            // 当前选项保持可用外观，再次点按不会重复提交。
                            onSelected: locked
                                ? null
                                : (_) {
                                    if (limit != newCardsPerDay) _setDailyLimit(p, limit);
                                  },
                          ),
                      ],
                    ),
                    Text(s.dailyNewToday(newCardsToday), style: help),
                  ],
                ),
              ?widget.reviews,
              if (p != null)
                SectionCard(
                  title: s.retentionTitle,
                  footnote: s.retentionHelp,
                  padding: EdgeInsets.zero,
                  spacing: 0,
                  children: [
                    SettingSlider(
                      sliderKey: const ValueKey('retention'),
                      title: s.retentionLabel,
                      value: value,
                      min: 0.5,
                      max: 0.99,
                      divisions: 49,
                      format: s.hitRate,
                      onChanged: locked ? null : (v) => setState(() => value = v),
                      // 松手就保存，与其他设置一致。
                      onChangeEnd: locked
                          ? null
                          : (v) {
                              if ((v - p.effectiveRetention).abs() >= 0.005) _setRetention(p, v);
                            },
                    ),
                    if (p.desiredRetention != null)
                      SettingRow(
                        key: const ValueKey('retention-default'),
                        title: s.controlsDefault,
                        enabled: !locked,
                        trailing: const SizedBox.shrink(),
                        onTap: () => _setRetention(p, null),
                      ),
                  ],
                ),
              // 没读到时不说「没有隐藏的卡片」。
              if (p != null || !failed)
                SectionCard.rows(
                  title: s.hiddenCards,
                  footnote: hidden.isEmpty ? s.hiddenHint : null,
                  children: [
                    if (hidden.isEmpty) SettingRow(title: busy ? s.loading : s.hiddenEmpty, enabled: false),
                    for (final control in hidden)
                      SettingRow(
                        title: control.cardTitle ?? control.cardId,
                        hint: control.suspended ? s.hiddenSuspended : s.hiddenBuried,
                        action: Tooltip(
                          message: s.resumeCardNamed(control.cardTitle ?? control.cardId),
                          child: OutlinedButton(
                            style: ReadingLayout.compactButtonStyle,
                            onPressed: locked || resuming.contains(control.cardId) ? null : () => _resume(control),
                            child: Text(s.resumeCard),
                          ),
                        ),
                      ),
                    if (after != null)
                      SettingRow(
                        title: s.hiddenMore,
                        enabled: !locked,
                        trailing: const SizedBox.shrink(),
                        onTap: () => _load(more: true),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }
}
