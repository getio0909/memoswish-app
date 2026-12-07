/// 紧凑刷卡、显式操作与完整阅读入口。
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/domain.dart';
import '../../accessibility/motion.dart';
import '../../accessibility/study_actions.dart';
import '../../appearance/appearance_background.dart';
import '../../l10n/localization.dart';
import '../../layout/reading_layout.dart';
import '../../providers.dart';
import '../../theme.dart';
import '../reader_screen.dart';
import 'card_action_bar.dart';
import 'card_face_title.dart';
import 'card_metadata.dart';
import 'code_block.dart';
import 'command_examples.dart';
import 'flip_card.dart';
import 'heart_burst.dart';
import 'karaoke_text.dart';

/// 所有操作使用宿主捕获的卡片与世代回调。
class LearnCardView extends ConsumerStatefulWidget {
  const LearnCardView({
    super.key,
    required this.item,
    required this.isActive,
    required this.isFavorite,
    required this.muted,
    required this.buffering,
    required this.onDoubleTap,
    required this.onFlip,
    required this.onLongPress,
    required this.onToggleMute,
    required this.onReplay,
    this.onReaderOpened,
    this.studySession,
    this.onPrevious,
    this.onNext,
    this.onHide,
    this.canInteract,
    this.positionStream,
    this.compact = false,
    this.previewHeader,
    this.previewFooter,
    this.favoriteLabel,
    this.previewActions,
    this.onPreviewDeck,
  });
  final FeedItem item;
  final Widget? previewHeader;
  final Widget? previewFooter;
  final String? favoriteLabel;
  final List<(String, IconData, VoidCallback?)>? previewActions;
  final VoidCallback? onPreviewDeck;
  final bool compact;
  final VoidCallback Function()? onReaderOpened;
  final Session? studySession;
  final bool isActive;
  final bool isFavorite;
  final bool muted;
  final bool buffering;
  final Stream<Duration>? positionStream;
  final VoidCallback onDoubleTap;
  final ValueChanged<bool> onFlip;
  final VoidCallback? onLongPress;
  final VoidCallback onToggleMute;
  final VoidCallback onReplay;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
  final VoidCallback? onHide;
  final bool Function()? canInteract;

  @override
  ConsumerState<LearnCardView> createState() => _LearnCardViewState();
}

class _LearnCardViewState extends ConsumerState<LearnCardView> {
  final HeartBurstController _hearts = HeartBurstController();
  bool _showBack = false;
  Offset _lastDoubleTap = Offset.zero;

  @override
  void didUpdateWidget(covariant LearnCardView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isActive && !widget.isActive) _showBack = false;
  }

  @override
  void dispose() {
    _hearts.dispose();
    super.dispose();
  }

  bool get _available => mounted && widget.isActive && (widget.canInteract?.call() ?? true);

  void _toggleFlip() {
    if (!_available) return;
    setState(() => _showBack = !_showBack);
    widget.onFlip(_showBack);
  }

  void _favorite({Offset? position}) {
    if (!_available) return;
    if (widget.onPreviewDeck == null && !reduceMotionOf(context)) {
      final box = context.findRenderObject() as RenderBox?;
      _hearts.burst(position ?? box?.size.center(Offset.zero) ?? Offset.zero);
    }
    widget.onDoubleTap();
  }

  void _invoke(VoidCallback? callback) {
    if (_available) callback?.call();
  }

  void _read() {
    if (!_available || ModalRoute.of(context)?.isCurrent == false) return;
    final card = widget.item.card;
    final closeReader = widget.onReaderOpened?.call();
    Navigator.of(context)
        .push<void>(
          motionPageRoute(
            context,
            builder: (_) => ReaderScreen(card: card, studySession: widget.studySession),
          ),
        )
        .whenComplete(() => closeReader?.call());
  }

  @override
  Widget build(BuildContext context) {
    final card = widget.item.card;
    final s = stringsOf(context);
    final scheme = Theme.of(context).colorScheme;
    final custom = BackgroundSelection.customOf(context);
    final rawBackground = parseHexColor(card.visual.background, scheme.surface).withValues(alpha: 1);
    final bg = Color.alphaBlend(scheme.surface.withValues(alpha: 0.96), rawBackground);
    final accent = readableAccent(parseHexColor(card.visual.accent, scheme.primary), scheme.surface);
    String? path;
    if (card.visual.image != null) {
      try {
        path = ref.watch(assetRepositoryProvider).cachedPath(card.visual.image!.sha256);
      } catch (_) {
        path = null;
      }
    }
    final image = path == null ? null : File(path);
    final callbacks = <StudyAction, VoidCallback?>{
      StudyAction.previous: widget.onPrevious == null ? null : () => _invoke(widget.onPrevious),
      StudyAction.next: widget.onNext == null ? null : () => _invoke(widget.onNext),
      StudyAction.flip: _toggleFlip,
      StudyAction.favorite: _favorite,
      StudyAction.explanation: widget.onLongPress == null ? null : () => _invoke(widget.onLongPress),
      StudyAction.hide: widget.onHide == null ? null : () => _invoke(widget.onHide),
      StudyAction.reader: widget.onPreviewDeck ?? _read,
    };
    final capturedGuard = widget.canInteract;
    final slot = widget.item.slot;
    final command = commandTitle(card);
    final isPreview = widget.onPreviewDeck != null;
    final hasExamples = !isPreview && shellExamples(card.back).isNotEmpty;
    final credit = CardCommunityCredit(card: card, onOpened: widget.onReaderOpened, compact: widget.compact);
    final actions = CardActionBar(
      compact: widget.compact,
      credit: widget.compact ? credit : null,
      callbacks: callbacks,
      isFavorite: widget.isFavorite,
      favoriteLabel: widget.favoriteLabel,
      secondaryActions: widget.previewActions,
      muted: widget.muted,
      onMute: () => _invoke(widget.onToggleMute),
      onReplay: card.tts == null ? null : () => _invoke(widget.onReplay),
      canInteract: () =>
          mounted &&
          widget.isActive &&
          widget.item.slot == slot &&
          widget.item.card.id == card.id &&
          (capturedGuard?.call() ?? true),
    );
    return ExcludeSemantics(
      excluding: !widget.isActive,
      child: ExcludeFocus(
        excluding: !widget.isActive,
        child: IgnorePointer(
          ignoring: !widget.isActive,
          child: StudyActionScope(
            callbacks: callbacks,
            enabled: widget.isActive,
            child: Container(
              decoration: BoxDecoration(
                gradient: custom
                    ? null
                    : LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [bg, bg]),
              ),
              child: Stack(
                children: [
                  if (!custom && image != null)
                    Positioned.fill(
                      child: ExcludeSemantics(
                        child: Opacity(
                          opacity: 0.03,
                          child: Image.file(
                            image,
                            key: ValueKey('card-bg-image-${card.visual.image!.sha256}'),
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => const SizedBox.shrink(),
                          ),
                        ),
                      ),
                    ),
                  SafeArea(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final face = GestureDetector(
                          key: ValueKey(('card-gesture', widget.key)),
                          excludeFromSemantics: true,
                          behavior: HitTestBehavior.opaque,
                          onTap: _toggleFlip,
                          onDoubleTapDown: (details) {
                            final box = context.findRenderObject() as RenderBox?;
                            _lastDoubleTap = box?.globalToLocal(details.globalPosition) ?? details.localPosition;
                          },
                          onDoubleTap: () => _favorite(position: _lastDoubleTap),
                          onLongPress: widget.onLongPress == null ? null : () => _invoke(widget.onLongPress),
                          child: ClipRect(
                            // 卡面滚动时，两侧留白仍接收纵向翻页手势。
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: ReadingLayout.faceInset),
                              child: FlipCard(
                                showBack: _showBack,
                                front: _FaceView(
                                  item: widget.item,
                                  previewHeader: widget.previewHeader,
                                  accent: accent,
                                  command: command,
                                  positionStream: widget.isActive ? widget.positionStream : null,
                                ),
                                back: hasExamples
                                    ? _CommandBack(card: card, command: command, accent: accent, onRead: _read)
                                    : _FaceView(
                                        item: widget.item,
                                        accent: accent,
                                        back: true,
                                        previewHeader: widget.previewHeader,
                                      ),
                              ),
                            ),
                          ),
                        );
                        return Flex(
                          direction: widget.compact ? Axis.horizontal : Axis.vertical,
                          children: [
                            Expanded(
                              child: widget.compact && widget.previewFooter != null
                                  ? Column(
                                      children: [
                                        Expanded(child: face),
                                        Padding(
                                          padding: const EdgeInsetsDirectional.only(start: ReadingLayout.faceInset),
                                          child: widget.previewFooter!,
                                        ),
                                      ],
                                    )
                                  : face,
                            ),
                            if (widget.compact)
                              Padding(
                                padding: const EdgeInsetsDirectional.only(end: ReadingLayout.gap),
                                child: SizedBox(
                                  width: 2 * ReadingLayout.touchTarget + ReadingLayout.gap,
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Flexible(child: actions),
                                      if (widget.buffering && widget.isActive)
                                        Text(s.buffering, maxLines: 1, overflow: TextOverflow.ellipsis),
                                    ],
                                  ),
                                ),
                              )
                            else
                              Padding(
                                padding: const EdgeInsetsDirectional.fromSTEB(ReadingLayout.faceInset, 0, 8, 8),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          widget.previewFooter ?? credit,
                                          if (widget.buffering && widget.isActive) Text(s.buffering),
                                        ],
                                      ),
                                    ),
                                    // 仅底部保留操作区，示例滚动区的复制按钮始终可见可点。
                                    ConstrainedBox(
                                      constraints: BoxConstraints(
                                        maxWidth: constraints.maxWidth * .29,
                                        maxHeight: constraints.maxHeight * .46,
                                      ),
                                      child: actions,
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                  if (!isPreview) Positioned.fill(child: HeartBurstLayer(controller: _hearts)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FaceView extends StatelessWidget {
  const _FaceView({
    required this.item,
    required this.accent,
    this.command,
    this.back = false,
    this.positionStream,
    this.previewHeader,
  });
  final FeedItem item;
  final Color accent;
  final bool back;
  final String? command;
  final Stream<Duration>? positionStream;
  final Widget? previewHeader;

  @override
  Widget build(BuildContext context) {
    final card = item.card;
    final face = back ? card.back : card.front;
    final scheme = Theme.of(context).colorScheme;
    final s = stringsOf(context);
    final reason = switch (item.reason) {
      FeedReason.due => s.due,
      FeedReason.new_ => s.newCard,
      FeedReason.reinforce => s.reinforce,
      FeedReason.surprise => s.surprise,
    };
    final template = switch (card.template) {
      'formula' => s.cardFormula,
      'cloze' => s.cardCloze,
      _ => null,
    };
    final large = MediaQuery.textScalerOf(context).scale(12) > 12;
    final faceView = Align(
      alignment: AlignmentDirectional.centerStart,
      child: SingleChildScrollView(
        key: ValueKey(back),
        primary: false,
        // 实际内容超出可用高度时才接管纵向手势。
        physics: previewHeader == null ? const ClampingScrollPhysics() : const NeverScrollableScrollPhysics(),
        child: Focus(
          canRequestFocus: large,
          includeSemantics: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (previewHeader case final header?) ...[
                header,
                const SizedBox(height: ReadingLayout.gap),
              ] else if (!back) ...[
                Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      reason,
                      style: ReadingLayout.metadata.copyWith(fontWeight: FontWeight.w600, color: accent),
                    ),
                    if (template != null)
                      Text(template, style: ReadingLayout.metadata.copyWith(color: scheme.onSurfaceVariant)),
                  ],
                ),
                if (item.reason == FeedReason.surprise) _SurpriseCelebrationBanner(slot: item.slot),
                const SizedBox(height: ReadingLayout.gap),
              ],
              if (face.title.isNotEmpty) CardFaceTitle(title: face.title, command: command),
              if (face.subtitle?.isNotEmpty == true) ...[
                const SizedBox(height: ReadingLayout.descriptionGap),
                Text(face.subtitle!, style: ReadingLayout.description.copyWith(color: scheme.onSurfaceVariant)),
              ],
              if (!back && card.tags.isNotEmpty) ...[
                const SizedBox(height: ReadingLayout.gap),
                _TagRow(tags: card.tags),
              ],
              if (!back && card.tts != null) ...[
                const SizedBox(height: ReadingLayout.sectionGap),
                KaraokeText(track: card.tts!, accent: accent, positionStream: positionStream),
              ],
              if (!back)
                for (final label in visibleCardAttributes(card))
                  Text(label, style: ReadingLayout.metadata.copyWith(color: scheme.onSurfaceVariant)),
              for (final block in face.blocks) ...[
                const SizedBox(height: ReadingLayout.sectionGap),
                ContentBlockView(block: block, accent: accent, textAlign: TextAlign.start),
              ],
            ],
          ),
        ),
      ),
    );
    if (previewHeader == null) return faceView;
    // 保留页面滑动的手势所有权，完整卡面可在卡组预览中阅读。
    return ClipRect(child: faceView);
  }
}

class _TagRow extends StatelessWidget {
  const _TagRow({required this.tags});
  final List<String> tags;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final style = ReadingLayout.metadata.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);
      for (var n = tags.length.clamp(0, 2); n >= 0; n--) {
        final labels = [
          for (final tag in tags.take(n)) '#$tag',
          if (n < tags.length) stringsOf(context).cardMoreTags(tags.length - n),
        ];
        final width =
            labels.fold<double>(0, (sum, label) => sum + ReadingLayout.textWidth(context, label, style)) +
            ReadingLayout.gap * (labels.length - 1);
        if (width <= constraints.maxWidth || n == 0) {
          return Wrap(
            spacing: ReadingLayout.gap,
            children: [for (final label in labels) Text(label, style: style)],
          );
        }
      }
      return const SizedBox.shrink();
    },
  );
}

class _CommandBack extends StatefulWidget {
  const _CommandBack({required this.card, required this.command, required this.accent, required this.onRead});
  final LearnCard card;
  final String? command;
  final Color accent;
  final VoidCallback onRead;

  @override
  State<_CommandBack> createState() => _CommandBackState();
}

class _CommandBackState extends State<_CommandBack> {
  bool _fade = false;

  void _updateFade(ScrollMetrics metrics) {
    if (metrics.axis != Axis.vertical) return;
    final fade = metrics.extentAfter > 1;
    if (fade != _fade) setState(() => _fade = fade);
  }

  @override
  Widget build(BuildContext context) {
    final rows = commandBackContent(widget.card.back, widget.accent).toList();
    final exampleIndices = [
      for (final (index, row) in rows.indexed)
        if (row is CommandExampleRow) index,
    ];
    const previewCount = 3;
    if (exampleIndices.length > previewCount) {
      rows.removeRange(exampleIndices[previewCount], rows.length);
      rows.add(
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            onPressed: widget.onRead,
            icon: const Icon(Icons.menu_book_outlined),
            label: Text(stringsOf(context).cardMoreExamples(exampleIndices.length - previewCount)),
          ),
        ),
      );
    }
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CardFaceTitle(title: widget.card.front.title, command: widget.command, compact: true),
        Text(stringsOf(context).cardExamples, style: ReadingLayout.metadata),
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        const swipeGap = 24.0;
        final headingLimit = constraints.maxHeight * .35;
        final exampleSpace = constraints.maxHeight - headingLimit - swipeGap;
        // 高度紧张时合用一个滚动区，保证命令行和复制目标各自有足够空间。
        final pinHeading =
            headingLimit >= MediaQuery.textScalerOf(context).scale(24) && exampleSpace >= 2 * ReadingLayout.touchTarget;
        final content = [if (!pinHeading) heading, ...rows];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (pinHeading) ...[
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: headingLimit),
                child: SingleChildScrollView(primary: false, physics: const ClampingScrollPhysics(), child: heading),
              ),
              // 标题和示例均溢出时，仍可从两者之间纵向滑动翻页。
              const SizedBox(key: ValueKey('command-back-swipe-area'), height: swipeGap),
            ],
            Expanded(
              child: NotificationListener<ScrollMetricsNotification>(
                onNotification: (notification) {
                  if (notification.depth == 0) _updateFade(notification.metrics);
                  return false;
                },
                child: NotificationListener<ScrollNotification>(
                  onNotification: (notification) {
                    if (notification.depth == 0) _updateFade(notification.metrics);
                    return false;
                  },
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ListView.separated(
                        key: const ValueKey('command-examples'),
                        primary: false,
                        physics: const ClampingScrollPhysics(),
                        padding: const EdgeInsets.only(bottom: ReadingLayout.gap),
                        itemCount: content.length,
                        separatorBuilder: (_, _) => const SizedBox(height: ReadingLayout.exampleGap),
                        itemBuilder: (_, i) => content[i],
                      ),
                      if (_fade)
                        Positioned(
                          bottom: 0,
                          left: 0,
                          right: 0,
                          height: 12,
                          child: IgnorePointer(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Theme.of(context).colorScheme.surface.withValues(alpha: 0),
                                    Theme.of(context).colorScheme.surface,
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _SurpriseCelebrationBanner extends StatelessWidget {
  const _SurpriseCelebrationBanner({required this.slot});

  final int slot;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: ValueKey('surprise-banner-$slot'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Theme.of(context).colorScheme.secondary.withValues(alpha: 0.22),
            Theme.of(context).colorScheme.tertiary.withValues(alpha: 0.22),
          ],
        ),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Theme.of(context).colorScheme.secondary.withValues(alpha: 0.55)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.auto_awesome, size: 15, color: Theme.of(context).colorScheme.secondary),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              stringsOf(context).surpriseBanner,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurface,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Icon(Icons.celebration, size: 15, color: Theme.of(context).colorScheme.tertiary),
        ],
      ),
    );
  }
}
