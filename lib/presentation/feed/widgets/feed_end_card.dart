import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../domain/domain.dart';
import '../../accessibility/study_actions.dart';
import '../../l10n/localization.dart';
import '../../layout/paper.dart';
import '../../layout/reading_layout.dart';
import 'study_tip.dart';

/// 今天的学习结果，只取服务端的真实统计。
typedef StudyToday = ({int reviews, int streakDays});

/// 学完或练完时显示的说明、下次复习时间和下一步。
class StudyFinished {
  const StudyFinished({
    required this.progress,
    required this.practised,
    required this.now,
    this.today,
    this.onPractise,
    this.onStudy,
    this.perDay,
    this.onMore,
    this.onWriteAndSay,
  });

  final StudyProgress progress;

  /// 刚练完未到期的卡片，而不是学完当天的内容。
  final bool practised;
  final DateTime now;

  /// 旧服务端或尚未读到统计时为空，不显示结果。
  final StudyToday? today;
  final VoidCallback? onPractise;
  final VoidCallback? onStudy;

  /// 本人选定的每日复习张数；今天的份学完后可以再要一份。
  final int? perDay;
  final VoidCallback? onMore;

  /// 听写和跟读；没有外语词时为空。
  final VoidCallback? onWriteAndSay;

  /// 新服务端按学习日排期，时间总是凌晨 4 点，只说明是哪一天；旧服务端给出具体时刻。
  String _nextReview(BuildContext context, DateTime due) {
    final s = stringsOf(context);
    final format = MaterialLocalizations.of(context);
    final local = due.toLocal();
    final wholeDay = local.hour == 4 && local.minute == 0 && local.second == 0;
    if (wholeDay && !DateUtils.isSameDay(local, now.toLocal())) {
      final days = DateUtils.dateOnly(local).difference(DateUtils.dateOnly(now.toLocal())).inHours / 24;
      return days.round() == 1 ? s.studyNextDueTomorrow : s.studyNextDue(format.formatMediumDate(local));
    }
    final time = format.formatTimeOfDay(
      TimeOfDay.fromDateTime(local),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    return s.studyNextDue(DateUtils.isSameDay(local, now.toLocal()) ? time : '${format.formatMediumDate(local)} $time');
  }

  /// 还有复习留到以后时，下一步是明天继续或今天再学一份，不推荐提前练习。
  bool get _portioned => !practised && progress.later > 0 && perDay != null;

  String title(BuildContext context) {
    final s = stringsOf(context);
    return practised
        ? s.practiceDone
        : _portioned
        ? s.studyPortionDone
        : s.studyDone;
  }

  List<Widget> rows(BuildContext context) {
    final s = stringsOf(context);
    final next = progress.nextDueAt;
    final perDay = this.perDay;
    final today = this.today;
    return [
      if (today != null && today.reviews > 0)
        Text(
          [
            s.studyTodayReviews(today.reviews),
            if (today.streakDays > 1) s.activityStreak(today.streakDays),
          ].join(' · '),
          key: const ValueKey('study-today'),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      if (_portioned)
        Text(
          s.studyPortionLater(progress.later, daysToCatchUp(progress.later, perDay!)),
          key: const ValueKey('study-later'),
        )
      else if (next != null)
        Text(_nextReview(context, next)),
      if (_portioned)
        FilledButton(
          key: const ValueKey('study-more'),
          style: ReadingLayout.buttonStyle,
          onPressed: onMore,
          child: Text(s.studyPortionMore(math.min(perDay!, progress.later))),
        )
      else if (practised)
        FilledButton(
          key: const ValueKey('practice-back'),
          style: ReadingLayout.buttonStyle,
          onPressed: onStudy,
          child: Text(s.practiceBack),
        )
      else if (progress.practice > 0)
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: ReadingLayout.gap,
          children: [
            FilledButton(
              key: const ValueKey('study-practise'),
              style: ReadingLayout.buttonStyle,
              onPressed: onPractise,
              child: Text(s.studyPractice),
            ),
            Text(s.studyPracticeHint, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      if (onWriteAndSay != null)
        OutlinedButton.icon(
          key: const ValueKey('study-write-and-say'),
          onPressed: onWriteAndSay,
          icon: const Icon(Icons.draw_outlined, size: 20),
          label: Text(s.practiceOpen),
        ),
    ];
  }
}

/// 下一批内容未就绪时，保留回看与重新加载入口。
class FeedEndCard extends StatelessWidget {
  const FeedEndCard({
    super.key,
    required this.onRefresh,
    required this.onPrevious,
    this.loading = false,
    this.hasMore = false,
    this.error,
    this.finished,
    this.offline = false,
    this.onLeaveDemo,
  });

  /// 演示看完后，退出演示去登录或连接服务器；不在演示里时为空。
  final VoidCallback? onLeaveDemo;

  /// 学完的是断网前存到手机上的卡片。
  final bool offline;
  final VoidCallback? onRefresh;
  final VoidCallback? onPrevious;
  final String? error;
  final bool loading;
  final bool hasMore;

  /// 学完后的说明与下一步；旧服务端没有终点，为空。
  final StudyFinished? finished;

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final finished = loading || hasMore || error != null ? null : this.finished;
    final active = onPrevious != null || onRefresh != null;
    final demo = loading || error != null ? null : onLeaveDemo;
    return ExcludeFocus(
      excluding: !active,
      child: StudyActionScope(
        enabled: active,
        callbacks: {StudyAction.previous: onPrevious},
        child: DeskCard(
          title:
              finished?.title(context) ??
              (demo == null ? null : s.demoEnd) ??
              error ??
              (loading || hasMore ? s.loading : (offline ? s.offlineEnd : s.feedEnd)),
          live: loading || finished != null,
          children: [
            ...?finished?.rows(context),
            if (demo != null) ...[
              Text(s.demoEndBody),
              FilledButton(style: ReadingLayout.buttonStyle, onPressed: demo, child: Text(s.leaveDemo)),
            ],
            Wrap(
              spacing: 20,
              children: [
                if (finished != null || demo != null)
                  TextButton(
                    key: const ValueKey('reshuffle-feed-button'),
                    style: ReadingLayout.inlineButtonStyle,
                    onPressed: onRefresh,
                    child: Text(demo != null ? s.demoRestart : s.controlsReload),
                  )
                else if (!loading)
                  FilledButton(
                    key: const ValueKey('reshuffle-feed-button'),
                    style: ReadingLayout.buttonStyle,
                    onPressed: onRefresh,
                    child: Text(error != null ? s.retry : (hasMore ? s.communityMore : s.controlsReload)),
                  ),
                TextButton(style: ReadingLayout.inlineButtonStyle, onPressed: onPrevious, child: Text(s.previousCard)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
