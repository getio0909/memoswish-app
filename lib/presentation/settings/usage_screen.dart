/// 当前工作区本月配额与用量；数据来自 `GET /v1/usage`，只读展示，不缓存。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../domain/domain.dart';
import '../l10n/app_localizations.dart';
import '../l10n/localization.dart';
import '../layout/notice.dart';
import '../layout/reading_layout.dart';
import '../layout/screen_list.dart';
import '../layout/section_card.dart';
import '../layout/setting_row.dart';
import '../providers.dart';

/// 单项计量的展示视图；`limit` 为 null 表示不限额。
final class UsageMetricView {
  const UsageMetricView({required this.metric, required this.used, this.held = 0, this.limit});
  final String metric;
  final int used;
  final int held;
  final int? limit;
}

/// 开放 Map 的宽松读取：缺失或类型不符的项跳过，旧服务端缺少 held 时按 0。
({String? period, List<UsageMetricView> metrics}) parseUsage(Map<String, Object?> raw) {
  int? count(Object? value) => value is int && value >= 0 ? value : null;
  final metrics = <UsageMetricView>[];
  final entries = raw['metrics'];
  if (entries is List<Object?>) {
    for (final entry in entries) {
      if (entry is! Map<String, Object?>) continue;
      final metric = entry['metric'];
      final used = count(entry['used']);
      if (metric is! String || used == null) continue;
      metrics.add(
        UsageMetricView(metric: metric, used: used, held: count(entry['held']) ?? 0, limit: count(entry['limit'])),
      );
    }
  }
  final period = raw['period'];
  return (period: period is String && period.isNotEmpty ? period : null, metrics: metrics);
}

String usageMetricLabel(AppLocalizations s, String metric) => switch (metric) {
  'tts_chars' => s.usageTtsChars,
  'mcp_calls' => s.usageMcpCalls,
  'card_writes' => s.usageCardWrites,
  _ => metric,
};

class UsageScreen extends ConsumerWidget {
  const UsageScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = stringsOf(context);
    final session = ref.watch(sessionProvider);
    final api = ref.watch(apiProvider);
    return Scaffold(
      appBar: ReadingLayout.appBar(context, title: s.usageTitle),
      body: session == null || session.mode == ConnectionMode.demo || api == null
          ? ScreenList(children: [Notice(message: s.usageUnavailable)])
          : UsagePanel(key: ObjectKey(session), load: api.fetchUsage),
    );
  }
}

class UsagePanel extends StatefulWidget {
  const UsagePanel({super.key, required this.load});

  final Future<Map<String, Object?>> Function() load;

  @override
  State<UsagePanel> createState() => _UsagePanelState();
}

class _UsagePanelState extends State<UsagePanel> {
  ({String? period, List<UsageMetricView> metrics})? usage;
  bool busy = false, failed = false;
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

  Future<void> _load() async {
    final own = ++generation;
    setState(() {
      busy = true;
      failed = false;
    });
    try {
      final result = parseUsage(await widget.load());
      if (mounted && own == generation) setState(() => usage = result);
    } catch (_) {
      if (mounted && own == generation) setState(() => failed = true);
    } finally {
      if (mounted && own == generation) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final current = usage;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    String number(int value) => localizedNumber(context, value);
    return ScreenList(
      spacing: ReadingLayout.sectionGap,
      children: [
        if (busy) LinearProgressIndicator(semanticsLabel: s.loading),
        if (failed)
          Notice(message: s.usageUnavailable, tone: NoticeTone.error, action: s.retry, onAction: busy ? null : _load),
        if (current != null)
          SectionCard.rows(
            title: current.period == null ? null : s.usagePeriod(_month(context, current.period!)),
            footnote: s.usageHint,
            children: [
              for (final metric in current.metrics)
                RowLine(
                  key: ValueKey('usage-${metric.metric}'),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 6,
                      children: [
                        Text(usageMetricLabel(s, metric.metric), style: theme.textTheme.bodyLarge),
                        if (metric.limit case final limit? when limit > 0)
                          ClipRRect(
                            borderRadius: BorderRadius.circular(3),
                            child: LinearProgressIndicator(
                              minHeight: 6,
                              value: ((metric.used + metric.held) / limit).clamp(0.0, 1.0).toDouble(),
                              semanticsLabel: usageMetricLabel(s, metric.metric),
                            ),
                          ),
                        Text(
                          metric.limit == null
                              ? s.usageNoLimit(number(metric.used))
                              : s.usageOf(number(metric.used), number(metric.limit!)),
                          style: muted,
                        ),
                        if (metric.held > 0) Text(s.usageHeld(number(metric.held)), style: muted),
                      ],
                    ),
                  ),
                ),
            ],
          ),
      ],
    );
  }

  /// 服务端给出 `2026-12`，显示成当地写法的年月；读不懂时原样显示。
  String _month(BuildContext context, String period) {
    final month = DateTime.tryParse('$period-01');
    return month == null ? period : DateFormat.yMMMM(Localizations.localeOf(context).toLanguageTag()).format(month);
  }
}
