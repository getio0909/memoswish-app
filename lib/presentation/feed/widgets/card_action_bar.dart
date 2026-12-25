import 'package:flutter/material.dart';

import '../../accessibility/motion.dart';
import '../../accessibility/study_actions.dart';
import '../../l10n/localization.dart';
import '../../layout/reading_layout.dart';

/// 卡片背面的「没记住」标记；离开卡片前可以撤销。
typedef RecallAction = ({bool failed, VoidCallback onPressed});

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
    this.scrolled = false,
    this.onReportCard,
    this.explanationLabel,
    this.onCheckSentence,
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
  final bool scrolled;
  final ScrollController? scrollController;
  final VoidCallback? onReportCard;
  final String? explanationLabel;
  final VoidCallback? onCheckSentence;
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
      stacked: recall != null,
      iconOnly: iconOnly,
      width: width,
      label: docked ? (isFavorite ? s.studyDockSaved : s.studyDockSave) : (favoriteLabel ?? s.favorite),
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
    final forgot = recall == null
        ? null
        : _RailButton(
            key: const ValueKey('recall-failed'),
            docked: docked,
            stacked: true,
            iconOnly: iconOnly,
            width: width,
            label: s.recallFailedShort,
            tooltip: recall!.failed ? s.recallFailedUndo : s.recallFailedAction,
            selected: recall!.failed,
            icon: recall!.failed ? Icons.replay_circle_filled : Icons.replay,
            onPressed: recall!.onPressed,
          );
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
                    (strings.readFullContent, Icons.menu_book_outlined, callbacks[StudyAction.reader]),
                    (strings.previousCard, Icons.arrow_upward, callbacks[StudyAction.previous]),
                    (strings.nextCard, Icons.arrow_downward, callbacks[StudyAction.next]),
                    // 服务端返回来源前只显示通用入口，解析抽屉按实际结果标记。
                    (explanationLabel ?? strings.keyPointsTitle, Icons.subject, callbacks[StudyAction.explanation]),
                    if (onCheckSentence != null) (strings.byoAiCheck, Icons.spellcheck, onCheckSentence),
                    (muted ? strings.unmute : strings.mute, muted ? Icons.volume_off : Icons.volume_up, onMute),
                    if (onReplay != null) (strings.replay, Icons.replay, onReplay),
                    if (callbacks[StudyAction.hide] case final hide?) (strings.hideCard, Icons.visibility_off, hide),
                  ];
              return SafeArea(
                top: false,
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Semantics(
                            header: true,
                            child: Text(strings.cardMoreActions, style: Theme.of(sheet).textTheme.titleLarge),
                          ),
                        ),
                        CloseButton(onPressed: () => Navigator.pop(sheet)),
                      ],
                    ),
                    for (final (label, icon, callback) in [
                      // 停靠栏直接显示标记；其他布局把它放在菜单首项。
                      if (recall case final mark? when !docked)
                        (
                          mark.failed ? strings.recallFailedUndo : strings.recallFailedAction,
                          mark.failed ? Icons.replay_circle_filled : Icons.replay,
                          mark.onPressed,
                        ),
                      ...studyActions,
                      ...secondary,
                      if (onReportCard != null) (strings.cardReportAction, Icons.flag_outlined, onReportCard),
                    ])
                      ListTile(
                        title: Text(label),
                        leading: Icon(icon),
                        enabled: callback != null,
                        minTileHeight: 48,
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
      final scheme = Theme.of(context).colorScheme;
      return Container(
        key: const ValueKey('study-action-dock'),
        height: dockHeight(context),
        color: scheme.surface,
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Row(
                spacing: ReadingLayout.gap,
                children: [
                  // 「没记住」与收藏共用左侧一格，翻转在正反面保持居中。
                  Expanded(
                    child: forgot == null
                        ? primary
                        : Row(
                            spacing: ReadingLayout.gap,
                            children: [
                              for (final action in [primary, forgot]) Expanded(child: action),
                            ],
                          ),
                  ),
                  for (final action in [flip, more]) Expanded(child: action),
                ],
              ),
            ),
            if (scrolled)
              PositionedDirectional(
                top: 0,
                start: 0,
                end: 0,
                child: ColoredBox(color: scheme.outlineVariant, child: const SizedBox(height: 1)),
              ),
          ],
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
                Row(spacing: ReadingLayout.gap, children: preview == null ? [flip, primary] : [primary, flip]),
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
        showDragHandle: true,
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
    this.stacked = false,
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

  /// 停靠栏内把图标放在标签上方，供窄按钮使用；大字号下所有按钮都如此。
  final bool stacked;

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
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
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
    final stackLabels = CardActionBar.stacksLabels(context);
    // 大字号下按钮变高，胶囊形会挤压标签，改用固定圆角。
    final shape = stackLabels
        ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(ReadingLayout.groupRadius))
        : const StadiumBorder();
    // 每个界面只有一个红色按钮：学习时是翻转，社区预览时是加入。
    final filled = primary || emphasized;
    final background = filled
        ? colors.primary
        : saved
        ? colors.primaryContainer
        : colors.surfaceContainerHigh;
    final foreground = filled
        ? colors.onPrimary
        : saved
        ? colors.onPrimaryContainer
        : colors.onSurface;
    final textStyle = theme.textTheme.labelLarge!.copyWith(
      fontSize: 13,
      height: 1.2,
      fontWeight: filled || saved ? FontWeight.w600 : FontWeight.w500,
    );
    return Tooltip(
      message: tooltip ?? label,
      excludeFromSemantics: true,
      child: Semantics(
        selected: selected,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Positioned.fill(
              top: stackLabels ? 0 : 4,
              bottom: stackLabels ? 0 : 4,
              child: DecoratedBox(
                decoration: ShapeDecoration(color: background, shape: shape),
              ),
            ),
            TextButton(
              style: TextButton.styleFrom(
                minimumSize: const Size(double.infinity, 48),
                padding: const EdgeInsets.symmetric(horizontal: 2),
                foregroundColor: foreground,
                shape: shape,
                textStyle: textStyle,
              ),
              onPressed: onPressed,
              child: Flex(
                direction: stackLabels || stacked ? Axis.vertical : Axis.horizontal,
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: stackLabels || stacked ? 2 : 6,
                children: [
                  Icon(icon, size: 20),
                  Flexible(
                    // 窄按钮上的较长标签缩小而不截断。
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label,
                        maxLines: 1,
                        softWrap: false,
                        semanticsLabel: !primary && selected == null ? tooltip : null,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
