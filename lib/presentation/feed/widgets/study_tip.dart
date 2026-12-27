/// 学习卡片上方的一条提示：第一次怎么用、积压的复习怎么分、新卡每天学多少。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/domain.dart';
import '../../accessibility/motion.dart';
import '../../l10n/localization.dart';
import '../../layout/app_sheet.dart';
import '../../layout/notice.dart';
import '../../providers.dart';

enum StudyTip { guide, reviewPace, newPace }

/// 可以选的每日复习张数。
const reviewPaces = [30, 50, 100, 200];

/// 可以选的每日新卡张数。
const newCardPaces = [10, 20, 50];

/// 一次等着的卡片达到这个数量时才提议分几天；再少一口气也学得完。
const paceOfferFrom = 60;

/// 拒绝过分几天之后，离开这么久再回来才重新提议。
const _awayFor = Duration(days: 7);

/// 照目前的节奏，等着的卡片大约还要几天。
int daysToCatchUp(int waiting, int perDay) => (waiting / perDay).ceil();

/// 这次学习还要给第一次来的人说明操作；从 Anki 带着进度来的人也算第一次。
final studyGuideWantedProvider = NotifierProvider<StudyGuideWanted, bool>(StudyGuideWanted.new);

class StudyGuideWanted extends Notifier<bool> {
  @override
  bool build() {
    ref.watch(sessionProvider);
    return false;
  }

  void want() => state = true;
}

/// 同一时间只提示一件事；先教会操作，再谈节奏。
StudyTip? chooseStudyTip({
  required ({int reviews, int fresh}) waiting,
  required DateTime? lastReviewAt,
  required AppSettings settings,
  required bool guideWanted,
  required DateTime now,
}) {
  final last = lastReviewAt;
  if (guideWanted && !settings.studyGuideSeen) return StudyTip.guide;
  final asked = settings.reviewPaceAskedAt;
  final askAgain = asked == null || (last != null && last.isAfter(asked) && now.difference(last) >= _awayFor);
  if (settings.reviewsPerDay == null && askAgain && waiting.reviews >= paceOfferFrom) return StudyTip.reviewPace;
  if (!settings.newPaceAsked && waiting.fresh >= paceOfferFrom) return StudyTip.newPace;
  return null;
}

class StudyTipNotice extends ConsumerStatefulWidget {
  const StudyTipNotice({super.key, required this.tip, required this.waiting, required this.hold, required this.onPace});

  final StudyTip tip;
  final ({int reviews, int fresh}) waiting;

  /// 打开选择面板期间暂停学习。
  final Future<void> Function(Future<void> Function() action) hold;

  /// 节奏改变后重新取卡。
  final VoidCallback onPace;

  @override
  ConsumerState<StudyTipNotice> createState() => _StudyTipNoticeState();
}

class _StudyTipNoticeState extends ConsumerState<StudyTipNotice> {
  SettingsController get _settings => ref.read(settingsProvider.notifier);

  Future<void> _chooseReviews() => widget.hold(() async {
    final s = stringsOf(context);
    final due = widget.waiting.reviews;
    // 设置一改，这条提示就会移走，所以先取好之后要用的东西。
    final onPace = widget.onPace;
    final choice = await showChoiceSheet<int?>(
      context,
      title: s.reviewPaceQuestion,
      // 没有默认选项；空值是「不限制」。
      selected: 0,
      options: [
        for (final count in reviewPaces.where((count) => count < due))
          SheetOption(count, s.paceADay(count), hint: s.paceDays(daysToCatchUp(due, count))),
        SheetOption(null, s.reviewPaceAll, hint: s.reviewPaceAllHint),
      ],
    );
    if (choice == null || !mounted) return;
    await _settings.setReviewsPerDay(choice.value);
    if (choice.value != null) onPace();
  });

  Future<void> _chooseNew() => widget.hold(() async {
    final s = stringsOf(context);
    final messenger = ScaffoldMessenger.of(context);
    final api = ref.read(apiProvider);
    final settings = _settings;
    final onPace = widget.onPace;
    final choice = await showChoiceSheet<int?>(
      context,
      title: s.newPaceQuestion,
      // 没有默认选项；空值是「不限制」。
      selected: 0,
      options: [
        for (final count in newCardPaces) SheetOption(count, s.paceADay(count)),
        SheetOption(null, s.dailyNewNoLimit),
      ],
    );
    if (choice == null || !mounted) return;
    final count = choice.value;
    var changed = false;
    if (api != null) {
      try {
        final current = await api.learnerPreferences();
        // 已经有上限时，选「不限」也要取消它。
        changed = current.newCardsPerDay != count;
        if (changed) {
          await api.setRetention(
            RetentionCommand.dailyLimit(
              expectedRevision: current.revision,
              newCardsPerDay: count,
              utcOffsetMinutes: DateTime.now().timeZoneOffset.inMinutes,
            ),
          );
        }
      } catch (_) {
        messenger.showMotionSnackBar(
          SnackBar(content: LocalizedText((s) => s.controlsUnsaved)),
          tone: MessageTone.error,
        );
        return;
      }
    }
    await settings.skipNewPace();
    if (changed) onPace();
  });

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    return switch (widget.tip) {
      StudyTip.guide => Notice(
        key: const ValueKey('study-guide'),
        icon: Icons.swipe_up_outlined,
        title: s.studyGuideTitle,
        message: s.studyGuideBody,
        action: s.studyGuideDone,
        actionKey: const ValueKey('study-guide-done'),
        onAction: _settings.finishStudyGuide,
      ),
      StudyTip.reviewPace => Notice(
        key: const ValueKey('review-pace'),
        icon: Icons.event_repeat_outlined,
        title: s.reviewPaceTitle(widget.waiting.reviews),
        message: s.reviewPaceBody,
        action: s.paceChoose,
        actionKey: const ValueKey('review-pace-choose'),
        onAction: _chooseReviews,
        onDismiss: _settings.skipReviewPace,
      ),
      StudyTip.newPace => Notice(
        key: const ValueKey('new-pace'),
        icon: Icons.event_repeat_outlined,
        title: s.newPaceTitle(widget.waiting.fresh),
        message: s.newPaceBody,
        action: s.paceChoose,
        actionKey: const ValueKey('new-pace-choose'),
        onAction: _chooseNew,
        onDismiss: _settings.skipNewPace,
      ),
    };
  }
}
