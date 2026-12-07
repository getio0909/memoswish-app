import 'package:flutter/material.dart';

import '../../accessibility/motion.dart';
import '../../accessibility/study_actions.dart';
import '../../l10n/localization.dart';
import '../../layout/reading_layout.dart';

class CardActionBar extends StatelessWidget {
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
    this.secondaryActions,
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
  final List<(String, IconData, VoidCallback?)>? secondaryActions;

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    // 窄屏大字号的预览为卡面保留高度，并通过提示保留操作名称。
    final iconOnly =
        compact ||
        (secondaryActions != null &&
            MediaQuery.sizeOf(context).width < 400 &&
            MediaQuery.textScalerOf(context).scale(12) >= 24);
    final secondary =
        secondaryActions ??
        [
          (s.readFullContent, Icons.menu_book_outlined, callbacks[StudyAction.reader]),
          (s.previousCard, Icons.arrow_upward, callbacks[StudyAction.previous]),
          (s.nextCard, Icons.arrow_downward, callbacks[StudyAction.next]),
          (s.deepExplainTitle, Icons.psychology_outlined, callbacks[StudyAction.explanation]),
          (muted ? s.unmute : s.mute, muted ? Icons.volume_off : Icons.volume_up, onMute),
          if (onReplay != null) (s.replay, Icons.replay, onReplay),
          if (callbacks[StudyAction.hide] != null) (s.hideCard, Icons.visibility_off, callbacks[StudyAction.hide]),
        ];
    final flip = _RailButton(
      label: s.flip,
      icon: Icons.flip,
      onPressed: callbacks[StudyAction.flip],
      iconOnly: iconOnly,
    );
    final favorite = _RailButton(
      iconOnly: iconOnly,
      label: favoriteLabel ?? s.favorite,
      selected: isFavorite,
      icon: isFavorite ? Icons.favorite : Icons.favorite_border,
      onPressed: callbacks[StudyAction.favorite],
    );
    final more = _RailButton(
      iconOnly: iconOnly,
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
            builder: (sheet) => SafeArea(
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
                          child: Text(s.cardMoreActions, style: Theme.of(sheet).textTheme.titleLarge),
                        ),
                      ),
                      CloseButton(onPressed: () => Navigator.pop(sheet)),
                    ],
                  ),
                  for (final (label, icon, callback) in secondary)
                    ListTile(
                      title: Text(label),
                      leading: Icon(icon),
                      enabled: callback != null,
                      minTileHeight: 48,
                      onTap: callback == null ? null : () => Navigator.pop(sheet, callback),
                    ),
                ],
              ),
            ),
          ),
        );
        if (context.mounted && canInteract()) action?.call();
      },
    );
    return SingleChildScrollView(
      reverse: !compact,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: ReadingLayout.gap,
        children: compact
            ? [
                Row(spacing: ReadingLayout.gap, children: [flip, favorite]),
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
    required this.label,
    required this.icon,
    required this.iconOnly,
    this.onPressed,
    this.selected,
    this.tooltip,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool? selected;
  final String? tooltip;
  final bool iconOnly;

  @override
  Widget build(BuildContext context) {
    if (iconOnly) {
      return Semantics(
        selected: selected,
        child: IconButton(
          style: ReadingLayout.buttonStyle,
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
            minimumSize: const Size(48, 48),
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
                semanticsLabel: tooltip,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
