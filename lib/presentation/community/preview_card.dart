import 'dart:async';

import 'package:flutter/material.dart';

import '../../domain/domain.dart';
import '../audio/pronunciation.dart';
import '../feed/widgets/card_action_bar.dart';
import '../feed/widgets/card_view.dart';
import '../l10n/localization.dart';
import '../layout/deck_labels.dart';
import '../layout/reading_layout.dart';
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
    _item = _displayItem(widget.preview);
  }

  @override
  void didUpdateWidget(CommunityPreviewCard old) {
    super.didUpdateWidget(old);
    if (old.preview != widget.preview) _item = _displayItem(widget.preview);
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

  @override
  Widget build(BuildContext context) {
    final item = _item;
    final p = widget.preview;
    final s = stringsOf(context);
    if (item == null) return Center(child: Text(s.communityUnavailable));
    final studyPrimary = widget.studyPrimary;
    final follow = widget.followed ? s.communityUnfollow : s.communityFollow;
    void toggleFollow() => _act(widget.followed ? CommunityAction.unfollow : CommunityAction.follow);
    // 未登录的预览与学习页共用底部操作栏：加入学习 / 翻面 / 更多；关注收进“更多”，
    // 不再使用宽窄不一的右侧竖排按钮。
    final PreviewPrimaryAction primary =
        studyPrimary ??
        (
          label: s.communityJoin,
          dockLabel: s.studyPreviewJoinShort,
          icon: Icons.add,
          onPressed: () => _act(CommunityAction.add),
        );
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
        (follow, widget.followed ? Icons.favorite : Icons.favorite_border, toggleFollow),
        if (widget.onPrevious != null) (s.previousCard, Icons.arrow_upward, widget.onPrevious),
        if (widget.onNext != null) (s.nextCard, Icons.arrow_downward, widget.onNext),
      ],
      // 作者、版本与许可由底部“来源”展示，页眉只标明社区与卡组，避免重复。
      previewHeader: Text(
        [s.communityTitle, shortDeckTitle(context, p.snapshot.title)].join(' · '),
        semanticsLabel: [s.communityTitle, p.snapshot.title].join(' · '),
        style: ReadingLayout.metadata.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      previewPrimary: (
        label: primary.label,
        dockLabel: primary.dockLabel,
        icon: primary.icon,
        onPressed: primary.onPressed == null
            ? null
            : () {
                if (_available) primary.onPressed!();
              },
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
      // 访客卡也带来源与署名，正反面的“来源”与登录后一致；访客预览不进入学习流，来源只用于展示。
      attributes: {
        'community_origin': CommunityFork(
          publicDeckId: preview.publicDeckId,
          publicVersion: preview.publicVersion,
        ).toJson(),
        'community_attribution': snapshot.attribution.toJson(),
      },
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
