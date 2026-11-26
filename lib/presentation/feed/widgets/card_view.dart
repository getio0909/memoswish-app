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
import 'code_block.dart';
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
    this.onPrevious,
    this.onNext,
    this.onHide,
    this.canInteract,
    this.positionStream,
  });
  final FeedItem item;
  final VoidCallback Function()? onReaderOpened;
  final bool isActive;
  final bool isFavorite;
  final bool muted;
  final bool buffering;
  final Stream<Duration>? positionStream;
  final VoidCallback onDoubleTap;
  final ValueChanged<bool> onFlip;
  final VoidCallback onLongPress;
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
    if (!reduceMotionOf(context)) {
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
        .push<void>(MaterialPageRoute(builder: (_) => ReaderScreen(card: card)))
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
    final image = path != null && File(path).existsSync() ? File(path) : null;
    final callbacks = <StudyAction, VoidCallback?>{
      StudyAction.previous: widget.onPrevious == null ? null : () => _invoke(widget.onPrevious),
      StudyAction.next: widget.onNext == null ? null : () => _invoke(widget.onNext),
      StudyAction.flip: _toggleFlip,
      StudyAction.favorite: _favorite,
      StudyAction.explanation: () => _invoke(widget.onLongPress),
      StudyAction.hide: widget.onHide == null ? null : () => _invoke(widget.onHide),
      StudyAction.reader: _read,
    };
    final actions = Wrap(
      spacing: ReadingLayout.gap,
      alignment: WrapAlignment.center,
      children: [
        StudyActionButton(label: s.previousCard, icon: Icons.arrow_upward, onPressed: callbacks[StudyAction.previous]),
        StudyActionButton(label: s.nextCard, icon: Icons.arrow_downward, onPressed: callbacks[StudyAction.next]),
        StudyActionButton(label: s.flip, icon: Icons.flip, onPressed: _toggleFlip),
        StudyActionButton(
          label: s.favorite,
          icon: widget.isFavorite ? Icons.favorite : Icons.favorite_border,
          selected: widget.isFavorite,
          onPressed: _favorite,
        ),
        StudyActionButton(
          label: s.deepExplainTitle,
          icon: Icons.psychology_outlined,
          onPressed: callbacks[StudyAction.explanation],
        ),
        if (widget.onHide != null)
          StudyActionButton(label: s.hideCard, icon: Icons.visibility_off, onPressed: callbacks[StudyAction.hide]),
        if (card.tts != null)
          StudyActionButton(label: s.replay, icon: Icons.replay, onPressed: () => _invoke(widget.onReplay)),
        StudyActionButton(
          label: widget.muted ? s.unmute : s.mute,
          icon: widget.muted ? Icons.volume_off : Icons.volume_up,
          onPressed: () => _invoke(widget.onToggleMute),
        ),
        TextButton.icon(onPressed: _read, icon: const Icon(Icons.menu_book_outlined), label: Text(s.readFullContent)),
      ],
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
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 64, 12, 8),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final content = Column(
                            children: [
                              Wrap(
                                spacing: 8,
                                runSpacing: 4,
                                children: [
                                  _ReasonBadge(reason: widget.item.reason, accent: accent),
                                  _TemplateBadge(template: card.template),
                                ],
                              ),
                              if (widget.item.reason == FeedReason.surprise)
                                _SurpriseCelebrationBanner(slot: widget.item.slot),
                              Expanded(
                                child: GestureDetector(
                                  key: ValueKey('card-gesture-${widget.item.slot}'),
                                  excludeFromSemantics: true,
                                  behavior: HitTestBehavior.opaque,
                                  onTap: _toggleFlip,
                                  onDoubleTapDown: (details) {
                                    final box = context.findRenderObject() as RenderBox?;
                                    _lastDoubleTap =
                                        box?.globalToLocal(details.globalPosition) ?? details.localPosition;
                                  },
                                  onDoubleTap: () => _favorite(position: _lastDoubleTap),
                                  onLongPress: () {
                                    if (_available) widget.onLongPress();
                                  },
                                  child: ClipRect(
                                    child: Center(
                                      child: FlipCard(
                                        showBack: _showBack,
                                        front: _FaceView(
                                          face: card.front,
                                          accent: accent,
                                          tts: card.tts,
                                          positionStream: widget.isActive ? widget.positionStream : null,
                                          primary: true,
                                          metadata: [
                                            ...card.tags.map((tag) => '#$tag'),
                                            ...card.attributes.entries.map((entry) => '${entry.key}: ${entry.value}'),
                                          ],
                                        ),
                                        back: _FaceView(face: card.back, accent: accent, primary: false),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              if (widget.buffering && widget.isActive) Text(s.buffering),
                            ],
                          );
                          if (ReadingLayout.sideActions(constraints)) {
                            return Row(
                              children: [
                                Expanded(child: content),
                                const SizedBox(width: 8),
                                SizedBox(width: 160, child: SingleChildScrollView(child: actions)),
                              ],
                            );
                          }
                          return Column(
                            children: [
                              Expanded(child: content),
                              actions,
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                  Positioned.fill(child: HeartBurstLayer(controller: _hearts)),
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
    required this.face,
    required this.accent,
    required this.primary,
    this.tts,
    this.positionStream,
    this.metadata = const [],
  });

  final List<String> metadata;
  final CardFace face;
  final Color accent;
  final bool primary;
  final TtsTrack? tts;
  final Stream<Duration>? positionStream;

  @override
  Widget build(BuildContext context) {
    // 禁止卡面内部纵向滚动，保证纵向手势只用于翻页；超长内容通过独立阅读页查看
    return SingleChildScrollView(
      physics: const NeverScrollableScrollPhysics(),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (face.title.isNotEmpty)
            Text(
              face.title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: primary ? 38 : 26,
                fontWeight: FontWeight.w900,
                color: Theme.of(context).colorScheme.onSurface,
                letterSpacing: primary ? 0.5 : 0,
              ),
            ),
          if (face.subtitle != null && face.subtitle!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              face.subtitle!,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 17, color: accent),
            ),
          ],
          if (tts != null) ...[
            const SizedBox(height: 24),
            KaraokeText(track: tts!, accent: accent, positionStream: positionStream),
          ],
          for (final label in metadata) Text(label),
          for (final block in face.blocks) ...[
            const SizedBox(height: 16),
            ContentBlockView(block: block, accent: accent, textAlign: primary ? TextAlign.center : TextAlign.start),
          ],
        ],
      ),
    );
  }
}

class _ReasonBadge extends StatelessWidget {
  const _ReasonBadge({required this.reason, required this.accent});

  final FeedReason reason;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final (label, icon) = switch (reason) {
      FeedReason.due => (stringsOf(context).due, Icons.replay),
      FeedReason.new_ => (stringsOf(context).newCard, Icons.fiber_new),
      FeedReason.reinforce => (stringsOf(context).reinforce, Icons.bolt),
      FeedReason.surprise => (stringsOf(context).surprise, Icons.celebration),
    };
    final color = readableAccent(
      reason == FeedReason.surprise ? Theme.of(context).colorScheme.secondary : accent,
      Theme.of(context).colorScheme.surface,
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

class _TemplateBadge extends StatelessWidget {
  const _TemplateBadge({required this.template});

  final String template;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Theme.of(context).colorScheme.outline),
      ),
      child: Text(
        template,
        style: TextStyle(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
          fontSize: 11,
          fontWeight: FontWeight.w500,
        ),
      ),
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
