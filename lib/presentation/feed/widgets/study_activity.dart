/// 学习节奏：连续学习天数、近两周复习与未来一周到期，数据来自服务端。
library;

import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../domain/domain.dart';
import '../../l10n/localization.dart';
import '../../layout/section_card.dart';
import '../../providers.dart';

/// 旧服务端没有该接口，调用方先检查 [ServerInfo.supportsStudyInsights]。
class StudyActivitySection extends ConsumerStatefulWidget {
  const StudyActivitySection({super.key, this.deckId});

  final String? deckId;

  @override
  ConsumerState<StudyActivitySection> createState() => _StudyActivitySectionState();
}

class _StudyActivitySectionState extends ConsumerState<StudyActivitySection> {
  static const _days = 14;

  LearningActivity? _activity;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final api = ref.read(apiProvider);
    if (api == null) return;
    LearningActivity? activity;
    try {
      activity = await api.learningActivity(
        LearningActivityQuery(
          days: _days,
          utcOffsetMinutes: DateTime.now().timeZoneOffset.inMinutes,
          deckId: widget.deckId,
        ),
      );
    } on Object {
      activity = null;
    }
    if (!mounted || !identical(api, ref.read(apiProvider))) return;
    setState(() {
      _activity = activity;
      _failed = activity == null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final colors = Theme.of(context).colorScheme;
    final activity = _activity;
    final caption = TextStyle(fontSize: 13, color: colors.onSurfaceVariant);
    return Column(
      key: const ValueKey('study-activity'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(s.activityTitle, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        ),
        const SizedBox(height: 8),
        if (_failed) ...[
          Text(s.activityUnavailable),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(onPressed: _load, child: Text(s.retry)),
          ),
        ] else if (activity == null)
          const Center(child: CircularProgressIndicator())
        else ...[
          SectionCard(
            padding: const EdgeInsets.all(16),
            spacing: 4,
            children: [
              Row(
                spacing: 6,
                children: [
                  Icon(Icons.local_fire_department, size: 22, color: colors.secondary),
                  Expanded(
                    child: Text(
                      s.activityStreak(activity.streakDays),
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: colors.secondary),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(s.activityReviews, style: caption),
              _DayBars(days: activity.reviews, color: colors.tertiary),
              const SizedBox(height: 8),
              Text(s.activityUpcoming, style: caption),
              _DayBars(days: activity.upcoming, color: colors.secondary),
            ],
          ),
        ],
      ],
    );
  }
}

class _DayBars extends StatelessWidget {
  const _DayBars({required this.days, required this.color});

  static const _height = 48.0;

  final List<DailyCount> days;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final colors = Theme.of(context).colorScheme;
    final highest = days.fold(1, (highest, day) => max(highest, day.count));
    final label = TextStyle(fontSize: 11, color: colors.onSurfaceVariant);
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final (day, date) in days.map((day) => (day, DateTime.parse(day.date))))
            Expanded(
              child: Semantics(
                label: s.activityDay(DateFormat.MMMd(s.localeName).format(date), day.count),
                excludeSemantics: true,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // 空白日期只留基线，数字随列宽缩小而不换行。
                      if (day.count > 0)
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(localizedNumber(context, day.count), style: label),
                        ),
                      Container(
                        height: max(2, _height * day.count / highest),
                        decoration: BoxDecoration(
                          color: day.count > 0 ? color : colors.outlineVariant,
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
                        ),
                      ),
                      const SizedBox(height: 2),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('${date.day}', style: label),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
