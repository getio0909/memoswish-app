import 'package:flutter/material.dart';

import '../../../domain/domain.dart';
import '../../accessibility/study_actions.dart';
import '../../l10n/localization.dart';
import '../../layout/reading_layout.dart';

/// 学完或练完时显示的说明、下次复习时间和下一步。
class StudyFinished extends StatelessWidget {
  const StudyFinished({
    super.key,
    required this.progress,
    required this.practised,
    required this.now,
    this.onPractise,
    this.onStudy,
  });

  final StudyProgress progress;

  /// 刚练完未到期的卡片，而不是学完当天的内容。
  final bool practised;
  final DateTime now;
  final VoidCallback? onPractise;
  final VoidCallback? onStudy;

  String _when(BuildContext context, DateTime due) {
    final format = MaterialLocalizations.of(context);
    final local = due.toLocal();
    final time = format.formatTimeOfDay(
      TimeOfDay.fromDateTime(local),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    return DateUtils.isSameDay(local, now.toLocal()) ? time : '${format.formatMediumDate(local)} $time';
  }

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final next = progress.nextDueAt;
    final canPractise = !practised && progress.practice > 0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      spacing: ReadingLayout.gap,
      children: [
        Semantics(
          header: true,
          liveRegion: true,
          child: Text(
            practised ? s.practiceDone : s.studyDone,
            style: Theme.of(context).textTheme.titleLarge,
            textAlign: TextAlign.center,
          ),
        ),
        if (next != null) Text(s.studyNextDue(_when(context, next)), textAlign: TextAlign.center),
        if (canPractise) Text(s.studyPracticeHint, textAlign: TextAlign.center),
        if (canPractise)
          FilledButton(
            key: const ValueKey('study-practise'),
            style: ReadingLayout.buttonStyle,
            onPressed: onPractise,
            child: Text(s.studyPractice),
          ),
        if (practised)
          FilledButton(
            key: const ValueKey('practice-back'),
            style: ReadingLayout.buttonStyle,
            onPressed: onStudy,
            child: Text(s.practiceBack),
          ),
      ],
    );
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
  });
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
    final colors = Theme.of(context).colorScheme;
    final finished = loading || hasMore || error != null ? null : this.finished;
    final active = onPrevious != null || onRefresh != null;
    return ExcludeFocus(
      excluding: !active,
      child: StudyActionScope(
        enabled: active,
        callbacks: {StudyAction.previous: onPrevious},
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(ReadingLayout.faceInset),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 16,
              children: [
                if (finished != null)
                  finished
                else ...[
                  if (error == null && !loading && !hasMore)
                    ExcludeSemantics(
                      child: DecoratedBox(
                        decoration: BoxDecoration(color: colors.tertiaryContainer, shape: BoxShape.circle),
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Icon(Icons.done_all, size: 36, color: colors.onTertiaryContainer),
                        ),
                      ),
                    ),
                  Semantics(
                    header: true,
                    liveRegion: loading,
                    child: Text(
                      error ?? (loading || hasMore ? s.loading : s.feedEnd),
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                ],
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: ReadingLayout.gap,
                  children: [
                    if (finished != null)
                      TextButton(
                        key: const ValueKey('reshuffle-feed-button'),
                        style: ReadingLayout.buttonStyle,
                        onPressed: onRefresh,
                        child: Text(s.controlsReload),
                      )
                    else if (!loading)
                      FilledButton(
                        key: const ValueKey('reshuffle-feed-button'),
                        style: ReadingLayout.buttonStyle,
                        onPressed: onRefresh,
                        child: Text(error != null ? s.retry : (hasMore ? s.communityMore : s.controlsReload)),
                      ),
                    TextButton(style: ReadingLayout.buttonStyle, onPressed: onPrevious, child: Text(s.previousCard)),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
