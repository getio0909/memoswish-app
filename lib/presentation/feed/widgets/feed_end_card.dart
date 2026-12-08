import 'package:flutter/material.dart';

import '../../accessibility/study_actions.dart';
import '../../l10n/localization.dart';
import '../../layout/reading_layout.dart';

/// 下一批内容未就绪时，保留回看与重新加载入口。
class FeedEndCard extends StatelessWidget {
  const FeedEndCard({
    super.key,
    required this.onRefresh,
    required this.onPrevious,
    this.loading = false,
    this.hasMore = false,
    this.error,
  });
  final VoidCallback? onRefresh;
  final VoidCallback? onPrevious;
  final String? error;
  final bool loading;
  final bool hasMore;

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final active = onPrevious != null || onRefresh != null;
    return ExcludeFocus(
      excluding: !active,
      child: StudyActionScope(
        enabled: active,
        callbacks: {StudyAction.previous: onPrevious},
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(ReadingLayout.faceInset),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: ReadingLayout.gap,
              children: [
                Semantics(
                  header: true,
                  liveRegion: loading,
                  child: Text(error ?? (loading || hasMore ? s.loading : s.feedEnd), textAlign: TextAlign.center),
                ),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: ReadingLayout.gap,
                  children: [
                    if (!loading)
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
