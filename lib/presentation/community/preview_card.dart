import 'dart:async';

import 'package:flutter/material.dart';

import '../../domain/domain.dart';
import '../audio/pronunciation.dart';
import '../feed/widgets/card_action_bar.dart';
import '../feed/widgets/card_view.dart';
import '../l10n/localization.dart';
import '../layout/deck_labels.dart';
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
    this.onReportCard,
    this.studyPrimary,
    this.studyHeader,
    this.studyNotices,
    this.readingState,
    this.backActions = const [],
    this.onFlip,
    this.onToggleTopBar,
    this.topBarShown = false,
    this.hasNextPage,
  });
  final CommunityPreview preview;
  final bool active;
  final bool tabSelected;
  final bool followed;
  final bool newVersion;
  final bool compact;
  final PreviewPrimaryAction? studyPrimary;
  final Widget? studyHeader;
  final Widget? studyNotices;
  final CardReadingState? readingState;
  final List<(String, IconData, VoidCallback?)> backActions;
  final ValueChanged<bool>? onFlip;
  final VoidCallback? onToggleTopBar;
  final bool topBarShown;
  final bool? hasNextPage;
  final FutureOr<void> Function(CommunityAction) onAction;
  final ValueChanged<CommunityCardTarget>? onReportCard;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
  final VoidCallback Function()? onReaderOpened;
  final bool Function()? canInteract;

  @override
  State<CommunityPreviewCard> createState() => _CommunityPreviewCardState();
}

class _CommunityPreviewCardState extends State<CommunityPreviewCard> {
  late FeedItem? _item;

  bool get _available => mounted && widget.active && widget.tabSelected && (widget.canInteract?.call() ?? true);

  @override
  void initState() {
    super.initState();
    _item = _displayItem(widget.preview, study: widget.studyPrimary != null);
  }

  @override
  void didUpdateWidget(CommunityPreviewCard old) {
    super.didUpdateWidget(old);
    if (old.preview != widget.preview || (old.studyPrimary == null) != (widget.studyPrimary == null)) {
      _item = _displayItem(widget.preview, study: widget.studyPrimary != null);
    }
  }

  void _act(CommunityAction action) {
    if (!_available) return;
    widget.onAction(action);
  }

  Future<void> _openDeck() async {
    if (!_available) return;
    final release = widget.onReaderOpened?.call();
    try {
      await widget.onAction(CommunityAction.detail);
    } finally {
      release?.call();
    }
  }

  String _byline(BuildContext context) {
    final p = widget.preview;
    return '${p.snapshot.attribution.author.pseudonym} · ${stringsOf(context).communityVersion(p.publicVersion)}'
        ' · ${communityLicenseLabel(p.snapshot.attribution.license)}';
  }

  Widget _guestProvenance(BuildContext context) {
    final p = widget.preview;
    final s = stringsOf(context);
    final scheme = Theme.of(context).colorScheme;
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
    return Column(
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
    );
  }

  @override
  Widget build(BuildContext context) {
    final item = _item;
    final p = widget.preview;
    final s = stringsOf(context);
    if (item == null) return Center(child: Text(s.communityUnavailable));
    final primary = widget.studyPrimary;
    final follow = widget.followed ? s.communityUnfollow : s.communityFollow;
    void toggleFollow() => _act(widget.followed ? CommunityAction.unfollow : CommunityAction.follow);
    return LearnCardView(
      key: ValueKey(item.card.id),
      item: item,
      compact: widget.compact,
      isActive: widget.active,
      isFavorite: widget.followed,
      muted: false,
      pronunciationActive: widget.tabSelected,
      publicPronunciationSource: publicPronunciationPath(p.publicDeckId, p.publicVersion, p.cardIndex),
      buffering: false,
      canInteract: () => _available,
      onDoubleTap: toggleFollow,
      onFlip: widget.onFlip ?? (_) {},
      onLongPress: _openDeck,
      onToggleMute: () {},
      onReplay: () {},
      onPrevious: widget.onPrevious,
      onNext: widget.onNext,
      hasNextPage: widget.hasNextPage,
      readingState: widget.readingState,
      studyHeader: widget.studyHeader,
      studyNotices: widget.studyNotices,
      backActions: widget.backActions,
      onToggleTopBar: widget.onToggleTopBar,
      topBarShown: widget.topBarShown,
      onPreviewDeck: _openDeck,
      onReportCard: widget.onReportCard == null
          ? null
          : () {
              if (!_available) return;
              widget.onReportCard!(CommunityCardTarget.atIndex(p.publicDeckId, p.publicVersion, p.cardIndex));
            },
      favoriteLabel: follow,
      previewActions: [
        (s.communityPreview, Icons.menu_book_outlined, _openDeck),
        if (primary != null) (follow, widget.followed ? Icons.favorite : Icons.favorite_border, toggleFollow),
        if (widget.onPrevious != null) (s.previousCard, Icons.arrow_upward, widget.onPrevious),
        if (widget.onNext != null) (s.nextCard, Icons.arrow_downward, widget.onNext),
      ],
      previewHeader: primary == null
          ? _guestProvenance(context)
          : Text(
              [s.communityTitle, shortDeckTitle(context, p.snapshot.title)].join(' · '),
              semanticsLabel: [s.communityTitle, p.snapshot.title].join(' · '),
              style: ReadingLayout.metadata.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
      previewPrimary: primary == null
          ? null
          : (
              label: primary.label,
              dockLabel: primary.dockLabel,
              icon: primary.icon,
              onPressed: primary.onPressed == null
                  ? null
                  : () {
                      if (_available) primary.onPressed!();
                    },
            ),
      previewFooter: primary != null
          ? null
          : Align(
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
FeedItem? _displayItem(CommunityPreview preview, {required bool study}) {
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
      attributes: study
          ? {
              'community_origin': CommunityFork(
                publicDeckId: preview.publicDeckId,
                publicVersion: preview.publicVersion,
              ).toJson(),
              'community_attribution': snapshot.attribution.toJson(),
            }
          : const {},
      createdAt: epoch,
      updatedAt: epoch,
    ),
  );
}

CardFace _face(List<PublicBlock> source) {
  final blocks = source.take(3).map((block) => block.content).toList();
  final lead = blocks.firstOrNull;
  final titleLang = source.firstOrNull?.titleLang;
  if (lead case TextBlock(:final text, lang: null) when titleLang != null || !text.contains('\n')) {
    return CardFace(
      title: text,
      titleLang: titleLang,
      titlePronunciationAudio: lead.assetRef,
      blocks: blocks.skip(1).toList(),
    );
  }
  return CardFace(blocks: blocks);
}
