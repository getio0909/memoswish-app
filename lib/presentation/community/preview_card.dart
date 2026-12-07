import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../domain/domain.dart';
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
    this.showCommunityLabel = true,
    this.followed = false,
    this.newVersion = false,
    this.previous,
    this.next,
  });
  final CommunityPreview preview;
  final bool active;
  final bool showCommunityLabel;
  final bool followed;
  final bool newVersion;
  final ValueChanged<CommunityAction> onAction;
  final VoidCallback? previous;
  final VoidCallback? next;
  @override
  State<CommunityPreviewCard> createState() => _CommunityPreviewCardState();
}

class _CommunityPreviewCardState extends State<CommunityPreviewCard> {
  static const _speech = MethodChannel('com.memoswish.app/community-speech');
  late final AppLifecycleListener lifecycle;
  @override
  void initState() {
    super.initState();
    lifecycle = AppLifecycleListener(onInactive: stop, onHide: stop);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (ModalRoute.isCurrentOf(context) == false) stop();
  }

  bool back = false;
  bool speaking = false;
  void stop() {
    if (speaking) {
      speaking = false;
      unawaited(_speech.invokeMethod<void>('stop').catchError((Object _) {}));
    }
  }

  @override
  void didUpdateWidget(CommunityPreviewCard old) {
    super.didUpdateWidget(old);
    if (!widget.active || old.preview != widget.preview) stop();
    if (old.preview != widget.preview) back = false;
  }

  @override
  void dispose() {
    lifecycle.dispose();
    stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.preview;
    final s = stringsOf(context);
    final card = p.snapshot.cards.elementAtOrNull(p.cardIndex);
    if (card == null) return Center(child: Text(s.communityUnavailable));
    final scheme = Theme.of(context).colorScheme;
    final text = publicFaceText(back ? card.back : card.front);
    void action(CommunityAction a) {
      stop();
      widget.onAction(a);
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: SingleChildScrollView(
              key: const ValueKey('community-preview-body'),
              primary: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (widget.showCommunityLabel) ...[
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: scheme.secondaryContainer,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        child: Text(s.communityTitle, style: TextStyle(color: scheme.onSecondaryContainer)),
                      ),
                    ),
                    const SizedBox(height: 4),
                  ],
                  Text(
                    p.snapshot.title,
                    style: Theme.of(context).textTheme.titleLarge,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    '${p.snapshot.attribution.author.pseudonym} · ${s.communityVersion(p.publicVersion)}'
                    ' · ${communityLicenseLabel(p.snapshot.attribution.license)}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (widget.newVersion) Text(s.communityNew),
                  const SizedBox(height: 12),
                  Text(text, style: Theme.of(context).textTheme.headlineSmall),
                ],
              ),
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TextButton(
                style: ReadingLayout.buttonStyle,
                onPressed: () => setState(() {
                  stop();
                  back = !back;
                }),
                child: Text(back ? s.communityFront : s.communityBack),
              ),
              if (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS)
                IconButton(
                  constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                  tooltip: s.communityRead,
                  icon: const Icon(Icons.volume_up_outlined),
                  onPressed: widget.active
                      ? () async {
                          speaking = true;
                          try {
                            await _speech.invokeMethod<void>('speak', {'text': text, 'language': p.snapshot.language});
                          } catch (e) {
                            if (context.mounted && speaking) communityToast(context, s.communityUnavailable);
                          }
                        }
                      : null,
                ),
              IconButton(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                onPressed: widget.previous,
                tooltip: s.communityPrevious,
                icon: const Icon(Icons.keyboard_arrow_up),
              ),
              IconButton(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                onPressed: widget.next,
                tooltip: s.communityNext,
                icon: const Icon(Icons.keyboard_arrow_down),
              ),
              FilledButton.tonalIcon(
                style: ReadingLayout.buttonStyle,
                onPressed: () => action(CommunityAction.add),
                icon: const Icon(Icons.add),
                label: Text(s.communityAdd),
              ),
              IconButton(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                tooltip: s.communitySave,
                onPressed: () => action(CommunityAction.save),
                icon: const Icon(Icons.bookmark_add_outlined),
              ),
              IconButton(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                tooltip: widget.followed ? s.communityUnfollow : s.communityFollow,
                onPressed: () => action(widget.followed ? CommunityAction.unfollow : CommunityAction.follow),
                icon: const Icon(Icons.notifications_outlined),
              ),
              IconButton(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                tooltip: s.communityPreview,
                onPressed: () => action(CommunityAction.detail),
                icon: const Icon(Icons.menu_book_outlined),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
