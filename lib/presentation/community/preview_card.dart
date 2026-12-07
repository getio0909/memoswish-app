import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../domain/domain.dart';
import '../accessibility/motion.dart';
import '../feed/widgets/card_view.dart';
import '../feed/widgets/code_block.dart';
import '../l10n/localization.dart';
import '../layout/reading_layout.dart';
import 'community_common.dart';
import 'community_providers.dart';

String publicFaceText(List<PublicBlock> blocks) => blocks
    .map(
      (block) => switch (block.content) {
        TextBlock(:final text) => text,
        CodeBlock(:final source) => source,
        MathBlock(:final latex) => latex,
        QuoteBlock(:final text, :final source) => [text, ?source].join('\n'),
        ListBlock(:final items, :final ordered) => [
          for (final (i, item) in items.indexed) ordered ? '${i + 1}. $item' : '• $item',
        ].join('\n'),
        TableBlock(:final header, :final rows) => [
          if (header.isNotEmpty) header,
          ...rows,
        ].map((r) => r.join('  │  ')).join('\n'),
        _ => throw const FormatException('Unsupported public content'),
      },
    )
    .join('\n\n');

class CommunityPreviewCard extends StatefulWidget {
  const CommunityPreviewCard({
    super.key,
    required this.preview,
    required this.active,
    required this.onAction,
    this.tabSelected = true,
    this.followed = false,
    this.newVersion = false,
    this.compact = false,
    this.onPrevious,
    this.onNext,
    this.onReaderOpened,
    this.canInteract,
  });
  final CommunityPreview preview;
  final bool active;
  final bool tabSelected;
  final bool followed;
  final bool newVersion;
  final bool compact;
  final ValueChanged<CommunityAction> onAction;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
  final VoidCallback Function()? onReaderOpened;
  final bool Function()? canInteract;

  @override
  State<CommunityPreviewCard> createState() => _CommunityPreviewCardState();
}

class _CommunityPreviewCardState extends State<CommunityPreviewCard> {
  static const _speech = MethodChannel('com.memoswish.app/community-speech');
  late final AppLifecycleListener _lifecycle;
  late FeedItem? _item;
  bool _back = false;
  bool _speaking = false;
  int _speechGeneration = 0;

  bool get _available => mounted && widget.active && widget.tabSelected && (widget.canInteract?.call() ?? true);

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onInactive: _stop, onHide: _stop);
    _item = _displayItem(widget.preview);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (ModalRoute.isCurrentOf(context) == false) _stop();
  }

  @override
  void didUpdateWidget(CommunityPreviewCard old) {
    super.didUpdateWidget(old);
    if (!widget.tabSelected || !widget.active || old.preview != widget.preview) _stop();
    if (!widget.active || old.preview != widget.preview) _back = false;
    if (old.preview != widget.preview) _item = _displayItem(widget.preview);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _stop();
    super.dispose();
  }

  void _stop() {
    if (!_speaking) return;
    _speaking = false;
    _speechGeneration++;
    unawaited(_speech.invokeMethod<void>('stop').catchError((Object _) {}));
  }

  Future<void> _speak() async {
    if (!_available) return;
    final preview = widget.preview;
    final card = preview.snapshot.cards[preview.cardIndex];
    final generation = ++_speechGeneration;
    _speaking = true;
    try {
      await _speech.invokeMethod<void>('speak', {
        'text': publicFaceText(_back ? card.back : card.front),
        'language': preview.snapshot.language,
      });
    } catch (_) {
      if (mounted && _available && generation == _speechGeneration) {
        communityToast(context, stringsOf(context).communityUnavailable);
      }
    }
  }

  void _act(CommunityAction action) {
    if (!_available) return;
    _stop();
    widget.onAction(action);
  }

  Future<void> _openDeck() async {
    if (!_available) return;
    _stop();
    final release = widget.onReaderOpened?.call();
    final snapshot = widget.preview.snapshot;
    try {
      await showModalBottomSheet<void>(
        context: context,
        sheetAnimationStyle: motionStyleOf(context),
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (context) {
          final s = stringsOf(context);
          final scheme = Theme.of(context).colorScheme;
          return FractionallySizedBox(
            heightFactor: .8,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: ReadingLayout.faceInset, end: 8),
                  child: Row(
                    children: [
                      Expanded(child: Semantics(header: true, child: Text(s.communityPreview))),
                      const CloseButton(),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.all(ReadingLayout.faceInset),
                    itemCount: snapshot.cards.length + 1,
                    itemBuilder: (context, i) {
                      if (i == 0) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(snapshot.title, style: Theme.of(context).textTheme.titleLarge),
                            Text(_byline(context)),
                            if (snapshot.description.isNotEmpty) Text(snapshot.description),
                          ],
                        );
                      }
                      final card = snapshot.cards[i - 1];
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Divider(),
                          for (final block in [...card.front, ...card.back])
                            Padding(
                              padding: const EdgeInsets.only(bottom: ReadingLayout.gap),
                              child: ContentBlockView(
                                block: block.content,
                                accent: scheme.primary,
                                textAlign: TextAlign.start,
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      );
    } finally {
      release?.call();
    }
  }

  String _byline(BuildContext context) {
    final p = widget.preview;
    return '${p.snapshot.attribution.author.pseudonym} · ${stringsOf(context).communityVersion(p.publicVersion)}'
        ' · ${communityLicenseLabel(p.snapshot.attribution.license)}';
  }

  @override
  Widget build(BuildContext context) {
    final item = _item;
    final p = widget.preview;
    final s = stringsOf(context);
    if (item == null) return Center(child: Text(s.communityUnavailable));
    final scheme = Theme.of(context).colorScheme;
    final follow = widget.followed ? s.communityUnfollow : s.communityFollow;
    final communityLabel = DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border.all(color: scheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Text(
          s.communityTitle,
          style: ReadingLayout.metadata.copyWith(color: scheme.onSurface, fontWeight: FontWeight.w700),
        ),
      ),
    );
    final deckTitle = Text(
      p.snapshot.title,
      style: ReadingLayout.metadata,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
    // 大字号下共用一行标题，为卡面留出更多高度。
    final largeText = MediaQuery.textScalerOf(context).scale(12) >= 24;
    return LearnCardView(
      key: ValueKey(item.card.id),
      item: item,
      compact: widget.compact,
      isActive: widget.active,
      isFavorite: widget.followed,
      muted: false,
      buffering: false,
      canInteract: () => _available,
      onDoubleTap: () => _act(widget.followed ? CommunityAction.unfollow : CommunityAction.follow),
      onFlip: (back) {
        _stop();
        _back = back;
      },
      onLongPress: _openDeck,
      onToggleMute: _stop,
      onReplay: _speak,
      onPrevious: widget.onPrevious,
      onNext: widget.onNext,
      onPreviewDeck: _openDeck,
      favoriteLabel: follow,
      previewActions: [
        (s.communityPreview, Icons.menu_book_outlined, _openDeck),
        if (defaultTargetPlatform case TargetPlatform.android || TargetPlatform.iOS)
          (s.communityRead, Icons.volume_up_outlined, _speak),
        if (widget.onReaderOpened != null)
          (s.communityDeckDetails, Icons.info_outline, () => _act(CommunityAction.detail)),
        if (widget.onPrevious != null) (s.previousCard, Icons.arrow_upward, widget.onPrevious),
        if (widget.onNext != null) (s.nextCard, Icons.arrow_downward, widget.onNext),
      ],
      previewHeader: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (largeText)
            Row(
              spacing: ReadingLayout.gap,
              children: [
                communityLabel,
                Flexible(child: deckTitle),
              ],
            )
          else ...[
            communityLabel,
            deckTitle,
          ],
          Text(_byline(context), style: ReadingLayout.metadata, maxLines: 1, overflow: TextOverflow.ellipsis),
          if (widget.newVersion) Text(s.communityNew, style: ReadingLayout.metadata),
        ],
      ),
      previewFooter: Align(
        alignment: AlignmentDirectional.centerStart,
        child: FilledButton.tonal(
          key: const ValueKey('join-preview-deck'),
          style: ReadingLayout.buttonStyle.copyWith(
            padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 8, vertical: 4)),
          ),
          onPressed: () => _act(CommunityAction.add),
          child: Text(s.communityJoin, textAlign: TextAlign.center),
        ),
      ),
    );
  }
}

// 只为共享卡面构造展示数据，不进入学习记录或预加载池。
FeedItem? _displayItem(CommunityPreview preview) {
  final snapshot = preview.snapshot;
  final card = snapshot.cards.elementAtOrNull(preview.cardIndex);
  if (card == null) return null;
  final epoch = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
  return FeedItem(
    slot: preview.cardIndex,
    reason: FeedReason.new_,
    card: LearnCard(
      id: '${preview.publicDeckId}/${preview.publicVersion}/${preview.cardIndex}',
      deckId: preview.publicDeckId,
      language: snapshot.language,
      front: _face(card.front),
      back: _face(card.back),
      tags: snapshot.tags,
      createdAt: epoch,
      updatedAt: epoch,
    ),
  );
}

CardFace _face(List<PublicBlock> source) {
  final blocks = source.take(3).map((block) => block.content).toList();
  final lead = blocks.firstOrNull;
  if (lead case TextBlock(:final text) when text.length <= 80 && !text.contains('\n')) {
    return CardFace(title: text, blocks: blocks.skip(1).toList());
  }
  return CardFace(blocks: blocks);
}
