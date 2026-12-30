import 'package:flutter/material.dart';

import '../../accessibility/motion.dart';
import '../../accessibility/study_actions.dart';
import '../../l10n/localization.dart';
import '../../layout/app_sheet.dart';
import '../../layout/paper.dart';
import '../../layout/reading_layout.dart';

/// 看过背面后的回答：没记住或记住了，都接着到下一张；没有下一张时「没记住」只作标记，可以撤销。
typedef RecallAction = ({bool failed, VoidCallback onForgot, VoidCallback? onRemembered});

typedef PreviewPrimaryAction = ({String label, String? dockLabel, IconData icon, VoidCallback? onPressed});

class CardActionBar extends StatelessWidget {
  static const studyWidth = 80.0;
  static bool stacksLabels(BuildContext context) => MediaQuery.textScalerOf(context).scale(14) > 18.2;

  static double dockHeight(BuildContext context) {
    if (!stacksLabels(context)) return 56;
    final labelHeight = MediaQuery.textScalerOf(context).scale(13) * 1.2;
    return (labelHeight + 40).clamp(64.0, double.infinity);
  }

  const CardActionBar({
    super.key,
    required this.callbacks,
    required this.isFavorite,
    required this.muted,
    required this.onMute,
    required this.onReplay,
    required this.canInteract,
    this.compact = false,
    this.credit,
    this.favoriteLabel,
    this.previewPrimary,
    this.secondaryActions,
    this.studyActions = const [],
    this.docked = false,
    this.onReportCard,
    this.onEditCard,
    this.explanationLabel,
    this.onCheckSentence,
    this.onWriteWord,
    this.onSayWord,
    this.onPractise,
    this.recall,
    this.scrollController,
  });
  final Map<StudyAction, VoidCallback?> callbacks;
  final bool isFavorite;
  final bool muted;
  final VoidCallback onMute;
  final VoidCallback? onReplay;
  final bool Function() canInteract;
  final bool compact;
  final Widget? credit;
  final String? favoriteLabel;
  final PreviewPrimaryAction? previewPrimary;
  final List<(String, IconData, VoidCallback?)>? secondaryActions;
  final List<(String, IconData, VoidCallback?)> studyActions;
  final bool docked;
  final ScrollController? scrollController;
  final VoidCallback? onReportCard;
  final VoidCallback? onEditCard;
  final String? explanationLabel;
  final VoidCallback? onCheckSentence;

  /// 手写或跟读这张卡片上的词。
  final VoidCallback? onWriteWord;
  final VoidCallback? onSayWord;

  /// 看不出是不是外语词时，打开听写和跟读选一下语言。
  final VoidCallback? onPractise;
  final RecallAction? recall;

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    // 窄屏大字号的预览为卡面保留高度，并通过提示保留操作名称。
    final iconOnly =
        compact ||
        (secondaryActions != null &&
            MediaQuery.sizeOf(context).width < 400 &&
            MediaQuery.textScalerOf(context).scale(12) >= 24);
    final width = secondaryActions == null ? studyWidth : null;
    final preview = previewPrimary;
    final saveLabel = isFavorite ? s.studyDockSaved : s.studyDockSave;
    final flip = _RailButton(
      emphasized: preview == null,
      docked: docked,
      label: s.flip,
      icon: Icons.flip,
      onPressed: callbacks[StudyAction.flip],
      iconOnly: iconOnly,
      width: width,
    );
    final favorite = _RailButton(
      docked: docked,
      iconOnly: iconOnly,
      width: width,
      label: docked ? saveLabel : (favoriteLabel ?? s.favorite),
      tooltip: docked ? s.favorite : null,
      selected: isFavorite,
      icon: isFavorite ? Icons.favorite : Icons.favorite_border,
      onPressed: callbacks[StudyAction.favorite],
    );
    final primary = preview == null
        ? favorite
        : _RailButton(
            key: const ValueKey('join-preview-deck'),
            docked: docked,
            iconOnly: iconOnly,
            width: width,
            primary: true,
            label: docked ? (preview.dockLabel ?? preview.label) : preview.label,
            tooltip: preview.label,
            icon: preview.icon,
            onPressed: preview.onPressed,
          );
    final answers = switch (recall) {
      null => null,
      final recall => [
        _RailButton(
          key: const ValueKey('recall-failed'),
          docked: docked,
          iconOnly: iconOnly,
          width: width,
          outlined: true,
          label: s.recallFailedShort,
          tooltip: recall.failed ? s.recallFailedUndo : s.recallFailedAction,
          selected: recall.failed,
          icon: recall.failed ? Icons.replay_circle_filled : Icons.replay,
          onPressed: recall.onForgot,
        ),
        _RailButton(
          key: const ValueKey('recall-remembered'),
          docked: docked,
          iconOnly: iconOnly,
          width: width,
          primary: true,
          label: s.recallRemembered,
          tooltip: s.recallRememberedAction,
          icon: Icons.check,
          onPressed: recall.onRemembered,
        ),
      ],
    };
    final more = _RailButton(
      docked: docked,
      iconOnly: iconOnly,
      width: width,
      label: s.cardMore,
      tooltip: s.cardMoreActions,
      icon: Icons.more_horiz,
      onPressed: () async {
        if (!canInteract()) return;
        final navigator = Navigator.of(context);
        final action = await navigator.push(
          _MoreSheetRoute(
            context: context,
            navigator: navigator,
            builder: (sheet) {
              final strings = stringsOf(sheet);
              final secondary =
                  secondaryActions ??
                  [
                    // 背面的按钮用来回答，收藏和翻回正面放到这里；双击和点卡片也可以。
                    if (recall != null) ...[
                      (
                        isFavorite ? strings.studyDockSaved : strings.studyDockSave,
                        isFavorite ? Icons.favorite : Icons.favorite_border,
                        callbacks[StudyAction.favorite],
                      ),
                      (strings.flipToFront, Icons.flip, callbacks[StudyAction.flip]),
                    ],
                    (strings.readFullContent, Icons.menu_book_outlined, callbacks[StudyAction.reader]),
                    (strings.previousCard, Icons.arrow_upward, callbacks[StudyAction.previous]),
                    (strings.nextCard, Icons.arrow_downward, callbacks[StudyAction.next]),
                    // 服务端返回来源前只显示通用入口，解析抽屉按实际结果标记。
                    (explanationLabel ?? strings.keyPointsTitle, Icons.subject, callbacks[StudyAction.explanation]),
                    if (onWriteWord != null) (strings.practiceWriteWord, Icons.draw_outlined, onWriteWord),
                    if (onSayWord != null) (strings.practiceSayWord, Icons.mic_none, onSayWord),
                    if (onPractise != null) (strings.practiceOpen, Icons.draw_outlined, onPractise),
                    if (onCheckSentence != null) (strings.byoAiCheck, Icons.spellcheck, onCheckSentence),
                    (muted ? strings.unmute : strings.mute, muted ? Icons.volume_off : Icons.volume_up, onMute),
                    if (onReplay != null) (strings.replay, Icons.replay, onReplay),
                    if (onEditCard != null) (strings.contentEditCard, Icons.edit_outlined, onEditCard),
                    if (callbacks[StudyAction.hide] case final hide?) (strings.hideCard, Icons.visibility_off, hide),
                  ];
              return SafeArea(
                top: false,
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
                  children: [
                    SheetHeader(title: strings.cardMoreActions, inset: 8),
                    for (final (label, icon, callback) in [
                      // 先是这张卡片能做的事，再是换卡组这类与卡片无关的。
                      ...secondary,
                      if (onReportCard != null) (strings.cardReportAction, Icons.flag_outlined, onReportCard),
                      ...studyActions,
                    ])
                      SheetRow(
                        label: label,
                        icon: icon,
                        onTap: callback == null ? null : () => Navigator.pop(sheet, callback),
                      ),
                  ],
                ),
              );
            },
          ),
        );
        if (context.mounted && canInteract()) action?.call();
      },
    );
    if (docked) {
      return SizedBox(
        key: const ValueKey('study-action-dock'),
        height: dockHeight(context),
        child: Padding(
          // 与下面的标签隔开 8，两边都不会误触。
          padding: const EdgeInsets.fromLTRB(Paper.deskMargin, 0, Paper.deskMargin, 8),
          child: Row(
            spacing: ReadingLayout.gap,
            children: [
              // 三格等宽：正面是收藏和翻转，翻过来是没记住和记住了。中间总是最常用的一个，拇指不用挪。
              for (final action in [
                ...answers ?? [primary, flip],
                more,
              ])
                Expanded(child: action),
            ],
          ),
        ),
      );
    }
    return SingleChildScrollView(
      controller: scrollController,
      // 学习操作区与卡面使用同一边缘交接规则。
      physics: scrollController == null ? null : const ClampingScrollPhysics(),
      reverse: !compact,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: ReadingLayout.gap,
        children: compact
            ? [
                Row(
                  spacing: ReadingLayout.gap,
                  // 记住了接在翻转的位置，连按也不会碰到没记住。
                  children: answers?.reversed.toList() ?? (preview == null ? [flip, primary] : [primary, flip]),
                ),
                Row(spacing: ReadingLayout.gap, children: [more, ?credit]),
              ]
            : [flip, favorite, more],
      ),
    );
  }
}

class _MoreSheetRoute extends ModalBottomSheetRoute<VoidCallback> {
  _MoreSheetRoute({required BuildContext context, required NavigatorState navigator, required super.builder})
    : _reduceMotionAtOpen = reduceMotionOf(context),
      super(
        capturedThemes: InheritedTheme.capture(from: context, to: navigator.context),
        barrierLabel: MaterialLocalizations.of(context).scrimLabel,
        barrierOnTapHint: MaterialLocalizations.of(context)
            .scrimOnTapHint(MaterialLocalizations.of(context).bottomSheetLabel),
        modalBarrierColor: Theme.of(context).bottomSheetTheme.modalBarrierColor,
        useSafeArea: true,
        showDragHandle: false,
        isScrollControlled: true,
      );

  final bool _reduceMotionAtOpen;

  @override
  Duration get transitionDuration => _reduceMotionAtOpen ? Duration.zero : super.transitionDuration;

  @override
  Duration get reverseTransitionDuration {
    final context = subtreeContext;
    final reduceMotion = context == null ? _reduceMotionAtOpen : reduceMotionOf(context);
    return reduceMotion ? Duration.zero : super.reverseTransitionDuration;
  }

  @override
  AnimationController createAnimationController() => super.createAnimationController()
    ..duration = transitionDuration
    ..reverseDuration = reverseTransitionDuration;

  @override
  bool didPop(VoidCallback? result) {
    // 系统设置可能在菜单打开期间变化，所有退出路径都使用当前设置。
    controller!.reverseDuration = reverseTransitionDuration;
    return super.didPop(result);
  }
}

class _RailButton extends StatelessWidget {
  const _RailButton({
    super.key,
    this.primary = false,
    required this.label,
    required this.icon,
    required this.iconOnly,
    required this.width,
    this.onPressed,
    this.selected,
    this.tooltip,
    this.emphasized = false,
    this.docked = false,
    this.outlined = false,
  });

  final String label;
  final bool primary;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool? selected;
  final String? tooltip;
  final bool iconOnly;
  final double? width;
  final bool emphasized;
  final bool docked;

  /// 与红色按钮并排的第二个选择，写在白色卡片上。
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    if (docked) return _buildPill(context);
    if (iconOnly) {
      return Semantics(
        selected: selected,
        child: IconButton(
          style: primary
              ? ReadingLayout.buttonStyle.copyWith(
                  backgroundColor: WidgetStatePropertyAll(Theme.of(context).colorScheme.primary),
                  foregroundColor: WidgetStatePropertyAll(Theme.of(context).colorScheme.onPrimary),
                )
              : ReadingLayout.buttonStyle,
          tooltip: tooltip ?? label,
          icon: Icon(icon),
          onPressed: onPressed,
        ),
      );
    }
    return Tooltip(
      message: tooltip ?? label,
      excludeFromSemantics: true,
      child: Semantics(
        selected: selected,
        child: TextButton(
          style: TextButton.styleFrom(
            minimumSize: Size(width ?? 48, 48),
            maximumSize: width == null ? null : Size(width!, double.infinity),
            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
            backgroundColor: Theme.of(context).colorScheme.surface,
            foregroundColor: Theme.of(context).colorScheme.onSurface,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(ReadingLayout.fieldRadius)),
          ),
          onPressed: onPressed,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: ReadingLayout.actionIcon),
              const SizedBox(height: 4),
              Text(
                label,
                style: ReadingLayout.metadata.copyWith(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  height: 1.15,
                  color: Theme.of(context).colorScheme.onSurface,
                  fontFamily: Theme.of(context).textTheme.bodySmall!.fontFamily,
                ),
                textAlign: TextAlign.center,
                // 大字号保留操作区的拇指触达位置，完整名称仍可播报。
                maxLines: width == null ? null : 1,
                overflow: width == null ? null : TextOverflow.ellipsis,
                semanticsLabel: tooltip,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPill(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final saved = selected == true;
    // 每个界面只有一个红色按钮：学习时是翻转或记住了，社区预览时是加入。其余的直接写在桌面上。
    final filled = primary || emphasized;
    final button = filled || outlined;
    final text = FittedBox(
      // 窄按钮上的较长标签缩小而不截断。
      fit: BoxFit.scaleDown,
      child: Text(
        label,
        maxLines: 1,
        softWrap: false,
        // 红色按钮的字本来就大，系统字号很大时不再同倍放大。
        textScaler: button ? MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.4) : null,
        semanticsLabel: !primary && selected == null ? tooltip : null,
      ),
    );
    return Tooltip(
      message: tooltip ?? label,
      excludeFromSemantics: true,
      child: Semantics(
        selected: selected,
        child: TextButton(
          style: TextButton.styleFrom(
            minimumSize: const Size(double.infinity, 48),
            padding: EdgeInsets.symmetric(horizontal: button ? 4 : 2),
            backgroundColor: filled
                ? colors.primary
                : outlined
                ? (saved ? colors.secondaryContainer : Paper.card(context))
                : null,
            foregroundColor: filled ? colors.onPrimary : colors.onSurface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(ReadingLayout.fieldRadius),
              side: button ? Paper.edgeSide(context) : BorderSide.none,
            ),
            textStyle: button
                ? written(20)
                : theme.textTheme.labelLarge!.copyWith(
                    fontSize: 13,
                    height: 1.2,
                    fontWeight: saved ? FontWeight.w700 : FontWeight.w400,
                  ),
          ),
          onPressed: onPressed,
          child: button
              ? text
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 2,
                  children: [
                    Icon(icon, size: 20, color: saved ? colors.primary : null),
                    Flexible(child: text),
                  ],
                ),
        ),
      ),
    );
  }
}
