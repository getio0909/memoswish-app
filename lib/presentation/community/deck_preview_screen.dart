import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors.dart';
import '../../domain/domain.dart';
import '../accessibility/motion.dart';
import '../audio/pronunciation.dart';
import '../feed/widgets/code_block.dart';
import '../l10n/localization.dart';
import '../layout/deck_labels.dart';
import '../layout/reading_layout.dart';
import '../privacy/privacy_controller.dart';
import 'card_report_sheet.dart';
import 'catalog_search.dart';
import 'community_common.dart';
import 'community_providers.dart';
import 'deck_sample_cards.dart';

Future<void> openCommunityDetail(
  BuildContext context,
  String id, {
  CommunityPreview? preview,
  CommunityCopy? observedCopy,
  CatalogSearch? search,
  PublicDeckSummary? guestSummary,
  ValueChanged<CommunityAction>? onGuestAction,
  ValueChanged<CommunityCardTarget>? onGuestReport,
}) => Navigator.of(context).push(
  motionPageRoute<void>(
    context,
    builder: (_) => CommunityDeckScreen(
      id: id,
      preview: preview,
      observedCopy: observedCopy,
      search: search,
      guestSummary: guestSummary,
      onGuestAction: onGuestAction,
      onGuestReport: onGuestReport,
    ),
  ),
);

Future<void> openGuestCommunityDetail(
  BuildContext context,
  CommunityPreview preview,
  ValueChanged<CommunityAction> onAction, {
  ValueChanged<CommunityCardTarget>? onReport,
}) => openCommunityDetail(
  context,
  preview.publicDeckId,
  preview: preview,
  onGuestAction: onAction,
  onGuestReport: onReport,
);

class CommunityDeckScreen extends ConsumerStatefulWidget {
  const CommunityDeckScreen({
    super.key,
    required this.id,
    this.preview,
    this.observedCopy,
    this.search,
    this.guestSummary,
    this.onGuestAction,
    this.onGuestReport,
  }) : assert(onGuestAction == null || preview != null || guestSummary != null),
       assert(guestSummary == null || (onGuestAction != null && search != null));

  final String id;
  final CommunityPreview? preview;
  final CommunityCopy? observedCopy;
  final CatalogSearch? search;
  final PublicDeckSummary? guestSummary;
  final ValueChanged<CommunityAction>? onGuestAction;
  final ValueChanged<CommunityCardTarget>? onGuestReport;

  @override
  ConsumerState<CommunityDeckScreen> createState() => _CommunityDeckState();
}

enum _DeckAction { follow, copy, hide, block, report, unpublish }

class _CommunityDeckState extends ConsumerState<CommunityDeckScreen> {
  bool _busy = false;
  bool _moderating = false;

  Future<void> _run(Future<void> Function() action, {bool moderating = false}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _moderating = moderating;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) communityToast(context, communityError(context, e));
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _moderating = false;
        });
      }
    }
  }

  Future<String?> _reason() async {
    var reason = '';
    final s = stringsOf(context);
    return showDialog<String>(
      context: context,
      animationStyle: motionStyleOf(context),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          title: Text(s.communityReport),
          content: TextField(
            decoration: InputDecoration(labelText: s.communityReason),
            onChanged: (v) => update(() => reason = v.trim()),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(s.cancelAction)),
            FilledButton(
              onPressed: reason.isEmpty ? null : () => Navigator.pop(ctx, reason),
              child: Text(s.communityReport),
            ),
          ],
        ),
      ),
    );
  }

  void _guestAction(CommunityAction action) {
    Navigator.of(context).pop();
    widget.onGuestAction!(action);
  }

  Future<void> _reportSample(CommunityCardTarget target) async {
    if (widget.onGuestReport case final report?) {
      if (await confirmGuestCardReport(context) && mounted) {
        Navigator.of(context).pop();
        report(target);
      }
    } else {
      await _run(() => openCardReport(context, ref, target));
    }
  }

  Future<void> _more(PublicDeckDetail deck, bool? followed) async {
    final s = stringsOf(context);
    final guest = widget.onGuestAction != null;
    // 作者看到自己的作品时额外提供撤展。
    final own =
        !guest && ref.read(ownCommunityAuthorProvider).asData?.value == deck.snapshot.attribution.author.publicAuthorId;
    final options = [
      if (guest || followed != null)
        (_DeckAction.follow, followed == true ? s.communityUnfollow : s.communityFollow, Icons.bookmark_outline),
      (_DeckAction.copy, s.communityCopy, Icons.link),
      if (!guest) ...[
        (_DeckAction.hide, s.communityHide, Icons.visibility_off_outlined),
        (_DeckAction.block, s.communityBlock, Icons.block),
        (_DeckAction.report, s.communityReport, Icons.flag_outlined),
      ],
      if (own) (_DeckAction.unpublish, s.communityUnpublish, Icons.public_off),
    ];
    final action = await showModalBottomSheet<_DeckAction>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      sheetAnimationStyle: motionStyleOf(context),
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheet).height * .7),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            children: [
              Row(
                children: [
                  Expanded(child: Semantics(header: true, child: Text(s.previewMore))),
                  const CloseButton(),
                ],
              ),
              for (final (action, label, icon) in options) ...[
                const SizedBox(height: ReadingLayout.gap),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    style: ReadingLayout.buttonStyle,
                    onPressed: () => Navigator.pop(sheet, action),
                    icon: Icon(icon),
                    label: Text(label),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    if (!mounted || action == null || (!guest && !ref.read(communityVisibleProvider))) return;
    final repo = ref.read(guest ? guestRepositoryProvider : communityRepositoryProvider);
    final id = deck.publicDeckId;
    final previewRoute = ModalRoute.of(context);
    await _run(() async {
      switch (action) {
        case _DeckAction.follow:
          if (guest) {
            _guestAction(CommunityAction.follow);
          } else {
            await repo.subscribe(CommunitySubscription(publicDeckId: id, subscribed: followed != true));
            if (mounted) ref.invalidate(subscriptionsProvider);
          }
        case _DeckAction.copy:
          await copyCommunityLink(context, repo.shareLink(id));
        case _DeckAction.hide || _DeckAction.block:
          if (action == _DeckAction.hide) {
            await repo.hide(CommunityHide(publicDeckId: id, hidden: true));
          } else {
            await repo.block(
              CommunityBlock(publicAuthorId: deck.snapshot.attribution.author.publicAuthorId, blocked: true),
            );
          }
          if (!mounted) return;
          final removals = ref.read(communityRemovalsProvider.notifier);
          action == _DeckAction.hide
              ? removals.deck(id)
              : removals.author(deck.snapshot.attribution.author.publicAuthorId);
          ref.invalidate(subscriptionsProvider);
          ref.read(communityRevisionProvider.notifier).changed();
          communityToast(context, s.communityDone);
          // 请求完成时只移除发起操作的预览路由。
          if (previewRoute != null && previewRoute.isActive) {
            previewRoute.navigator!.removeRoute(previewRoute);
          }
        case _DeckAction.unpublish:
          if (!await confirmCommunityUnpublish(context) || !mounted) return;
          await repo.unpublish(CommunityUnpublish(publicDeckId: id, expectedVersion: deck.publicVersion));
          if (!mounted) return;
          ref.read(communityRemovalsProvider.notifier).deck(id);
          ref.invalidate(subscriptionsProvider);
          ref.read(communityRevisionProvider.notifier).changed();
          communityToast(context, s.communityUnpublished);
          if (previewRoute != null && previewRoute.isActive) {
            previewRoute.navigator!.removeRoute(previewRoute);
          }
        case _DeckAction.report:
          final reason = await _reason();
          if (reason == null || !mounted) return;
          await repo.report(CommunityReport(publicDeckId: id, publicVersion: deck.publicVersion, reason: reason));
          if (mounted) communityToast(context, s.communityDone);
      }
    }, moderating: {_DeckAction.hide, _DeckAction.block, _DeckAction.unpublish}.contains(action));
  }

  @override
  Widget build(BuildContext context) => PopScope(canPop: !_moderating, child: _buildPreview(context));

  Widget _buildPreview(BuildContext context) {
    final s = stringsOf(context);
    final guest = widget.onGuestAction != null;
    if (!guest && !ref.watch(communityVisibleProvider)) return Scaffold(appBar: AppBar());
    if (widget.guestSummary case final summary? when widget.preview == null) {
      return Scaffold(
        appBar: ReadingLayout.appBar(context, title: s.communityPreview),
        body: SafeArea(top: false, child: _guestSummaryBody(context, summary)),
      );
    }
    // Study 与访客入口都保留打开时正在阅读的公开版本。
    final result = switch (widget.preview) {
      final preview? => AsyncData(
        PublicDeckDetail(
          publicDeckId: preview.publicDeckId,
          publicVersion: preview.publicVersion,
          addedByCount: 0,
          snapshot: preview.snapshot,
        ),
      ),
      null => ref.watch(publicSourceProvider(widget.id)),
    };
    final deck = result.value;
    final subscriptions = guest ? null : ref.watch(subscriptionsProvider);
    if (!guest) ref.watch(ownCommunityAuthorProvider);
    final followed = subscriptions?.asData?.value[widget.id];
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      appBar: ReadingLayout.appBar(
        context,
        title: s.communityPreview,
        leading: _moderating ? const IconButton(onPressed: null, icon: BackButtonIcon()) : null,
        actions: [
          if (deck != null)
            IconButton(
              key: const ValueKey('share-deck'),
              style: ReadingLayout.buttonStyle,
              tooltip: s.communityShare,
              onPressed: _busy
                  ? null
                  : () => _run(() {
                      final repo = ref.read(guest ? guestRepositoryProvider : communityRepositoryProvider);
                      return ref.read(communityLinkSharerProvider)(
                        context,
                        deck.snapshot.title,
                        repo.shareLink(deck.publicDeckId),
                      );
                    }),
              icon: const Icon(Icons.share_outlined),
            ),
          if (deck != null)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: ReadingLayout.gap),
              child: IconButton(
                style: ReadingLayout.buttonStyle,
                tooltip: s.previewMore,
                onPressed: _busy
                    ? null
                    : () => _more(deck, subscriptions?.asData?.value.containsKey(deck.publicDeckId)),
                icon: const Icon(Icons.more_horiz),
              ),
            ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: result.when(
          loading: () => Center(child: CircularProgressIndicator(semanticsLabel: s.loading)),
          error: (error, _) => Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(switch (error) {
                  ApiException(statusCode: 404) => s.communityDeckUnavailable,
                  _ => communityError(context, error),
                }),
                TextButton(onPressed: () => ref.invalidate(publicSourceProvider(widget.id)), child: Text(s.retry)),
              ],
            ),
          ),
          data: (deck) => LayoutBuilder(
            builder: (context, constraints) => _deckBody(
              context,
              deck,
              guest: guest,
              hasNewVersion: followed?.hasNewVersion == true,
              availableHeight: constraints.maxHeight,
            ),
          ),
        ),
      ),
    );
  }

  Widget _guestSummaryBody(BuildContext context, PublicDeckSummary deck) {
    final s = stringsOf(context);
    final theme = Theme.of(context);
    final summary = deckSummary(deck.description);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: ReadingLayout.maxWidth),
        child: ListView(
          padding: const EdgeInsets.all(ReadingLayout.faceInset),
          children: [
            Semantics(
              header: true,
              child: Text(shortDeckTitle(context, deck.title), style: theme.textTheme.titleLarge),
            ),
            const SizedBox(height: ReadingLayout.gap),
            if (summary != null) Text(summary),
            Text(
              [
                deck.author.pseudonym,
                deckLanguageLabel(context, deck.language),
                s.deckCardCount(deck.cardCount),
              ].join(' · '),
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: ReadingLayout.sectionGap),
            if (deck.searchMatch case final evidence?) CatalogEvidence(search: widget.search!, evidence: evidence),
            const SizedBox(height: ReadingLayout.sectionGap),
            Text(s.catalogGuestPreviewSignIn),
            const SizedBox(height: ReadingLayout.gap),
            FilledButton(
              style: ReadingLayout.buttonStyle,
              onPressed: () => _guestAction(CommunityAction.add),
              child: Text(s.communitySignIn),
            ),
          ],
        ),
      ),
    );
  }

  Widget _deckBody(
    BuildContext context,
    PublicDeckDetail deck, {
    required bool guest,
    required bool hasNewVersion,
    required double availableHeight,
  }) {
    final s = stringsOf(context);
    final theme = Theme.of(context);
    final snapshot = deck.snapshot;
    final title = shortDeckTitle(context, snapshot.title);
    final summary = deckSummary(snapshot.description);
    final count = snapshot.cards.length;
    // 报告目标使用发布快照中的原始索引。
    final sampleIndices =
        widget.search?.sampleIndices(snapshot.cards) ?? List.generate(min(count, 3), (index) => index);
    // 缩紧样卡高度上限，为大字号下换行的报告操作留出空间。
    final sampleHeight = (availableHeight / 3).clamp(176.0, 204.0);
    final subs = guest ? null : ref.watch(subscriptionsProvider);
    final canReport = guest
        ? widget.onGuestReport != null && ref.watch(guestCardReportsProvider).asData?.value == true
        : ref.watch(communityCardReportsProvider).asData?.value == true;
    final id = deck.publicDeckId;
    final version = deck.publicVersion;
    final command = CommunityFork(publicDeckId: id, publicVersion: version);
    // 只有目录预览提供版本操作。Study 和访客继续加入正在预览的快照。
    final fromCatalog = widget.preview == null;
    final CommunityCopyLookup lookupKey = (publicDeckId: id, deckId: null);
    final lookup = fromCatalog && ref.watch(communityForkLookupProvider)
        ? ref.watch(currentCommunityForkProvider(lookupKey))
        : null;
    final copy = lookup?.asData?.value;
    final knownVersion = fromCatalog
        ? max(widget.observedCopy?.version ?? 0, ref.watch(communityCopiesProvider)[id]?.version ?? 0)
        : 0;
    final update =
        fromCatalog &&
        (lookup != null
            ? copy != null && copy.publicVersion < version
            : (knownVersion > 0 ? knownVersion < version : hasNewVersion));
    final failed = lookup?.hasError == true;
    final updateDeckId = update && ref.watch(communityForkUpdatesProvider) ? copy?.deckId : null;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: ListView(
          key: const ValueKey('community-deck-preview'),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            Semantics(
              header: true,
              child: Text(
                title,
                semanticsLabel: snapshot.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: ReadingLayout.sectionHeading,
              ),
            ),
            const SizedBox(height: ReadingLayout.gap / 2),
            if (summary != null)
              Text(
                summary,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: ReadingLayout.description.copyWith(color: theme.colorScheme.onSurface),
              )
            else
              Text(
                s.previewOutcomeFallback,
                style: theme.textTheme.bodyMedium,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            const SizedBox(height: ReadingLayout.gap / 2),
            Text(
              [
                snapshot.attribution.author.pseudonym,
                deckLanguageLabel(context, snapshot.language),
                s.deckCardCount(count),
              ].join(' · '),
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant, height: 1.2),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: ReadingLayout.gap),
            if (snapshot.cards.isNotEmpty)
              DeckSampleCards(
                key: ValueKey((deck.publicDeckId, deck.publicVersion)),
                cards: [for (final index in sampleIndices) snapshot.cards[index]],
                viewportHeight: sampleHeight,
                pronunciationSource: (index) => publicPronunciationPath(id, version, sampleIndices[index]),
                reportEnabled: !_busy,
                onReport: canReport
                    ? (index) => _reportSample(CommunityCardTarget.atIndex(id, version, sampleIndices[index]))
                    : null,
              ),
            const SizedBox(height: ReadingLayout.gap),
            FilledButton(
              style: ReadingLayout.buttonStyle,
              onPressed: _busy || count == 0 || lookup?.isLoading == true
                  ? null
                  : failed
                  ? () => ref.invalidate(currentCommunityForkProvider(lookupKey))
                  : guest
                  ? () => _guestAction(CommunityAction.add)
                  : () => _run(
                      () => update
                          ? offerCommunityVersion(
                              context,
                              ref,
                              command: command,
                              updateDeckId: updateDeckId,
                              title: title,
                            )
                          : addCommunityDeck(context, ref, command),
                    ),
              child: Text(
                failed ? s.retry : (update ? s.communityUpdateAction : s.previewStartLearning),
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: ReadingLayout.gap),
            OutlinedButton(
              style: ReadingLayout.buttonStyle,
              onPressed: _busy || count == 0
                  ? null
                  : () {
                      if (_busy || ModalRoute.of(context)?.isCurrent != true) return;
                      Navigator.of(context).push(
                        motionPageRoute<void>(
                          context,
                          builder: (_) => _AllDeckCards(snapshot: snapshot, id: id, version: version),
                        ),
                      );
                    },
              child: Text(s.previewViewAll(count), textAlign: TextAlign.center),
            ),
            const SizedBox(height: ReadingLayout.sectionGap),
            Text(s.previewPracticeOnly, style: theme.textTheme.bodySmall),
            const SizedBox(height: ReadingLayout.gap),
            _SourceAndLicence(
              snapshot: snapshot,
              linksEnabled: !_moderating,
              onOpenLink: (source) async {
                if (!_moderating && ModalRoute.of(context)?.isCurrent == true) {
                  await openContentLink(context, ref, source);
                }
              },
            ),
            const SizedBox(height: ReadingLayout.gap),
            Text(s.communityVersion(deck.publicVersion)),
            if (deck.addedByCount > 0) Text(s.communityAddedCount(deck.addedByCount)),
            if (hasNewVersion) Text(s.communityNew),
            if (subs?.hasError == true)
              TextButton(onPressed: () => ref.invalidate(subscriptionsProvider), child: Text(s.previewRetryFollowing)),
          ],
        ),
      ),
    );
  }
}

class _AllDeckCards extends StatelessWidget {
  const _AllDeckCards({required this.snapshot, required this.id, required this.version});

  final String id;
  final int version;

  final PublicDeckSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    return Scaffold(
      appBar: ReadingLayout.appBar(context, title: s.previewViewAll(snapshot.cards.length)),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView.separated(
              key: const ValueKey('all-deck-cards'),
              padding: const EdgeInsets.all(ReadingLayout.faceInset),
              itemCount: snapshot.cards.length,
              separatorBuilder: (_, _) => const Divider(height: 32),
              itemBuilder: (context, index) {
                final card = snapshot.cards[index];
                return PronunciationScope(
                  key: ObjectKey(card),
                  serverPath: publicPronunciationPath(id, version, index),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: ReadingLayout.sectionGap,
                    children: [
                      Semantics(header: true, child: Text(s.previewSamplePosition(index + 1, snapshot.cards.length))),
                      PublicStudyFace(card: card, back: false),
                      PublicStudyFace(card: card, back: true),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _SourceAndLicence extends StatelessWidget {
  const _SourceAndLicence({required this.snapshot, required this.linksEnabled, required this.onOpenLink});

  final PublicDeckSnapshot snapshot;
  final bool linksEnabled;
  final ValueChanged<String> onOpenLink;

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final theme = Theme.of(context);
    final attribution = snapshot.attribution;
    final sources = {...attribution.sources, ?attribution.sourceUrl};
    final licence = communityLicenseLabel(attribution.license);
    final licenceUrl = communityLicenseUrl(attribution.license);
    Widget link(String label, String url) => Align(
      alignment: AlignmentDirectional.centerStart,
      child: Semantics(
        link: true,
        child: TextButton(
          style: ReadingLayout.buttonStyle,
          onPressed: linksEnabled ? () => onOpenLink(url) : null,
          child: Text(label),
        ),
      ),
    );
    Widget title(String text) => Semantics(header: true, child: Text(text, style: theme.textTheme.titleSmall));
    return ExpansionTile(
      key: const ValueKey('deck-source-and-licence'),
      title: title(s.previewSourceLicence),
      expansionAnimationStyle: motionStyleOf(context),
      tilePadding: EdgeInsets.zero,
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      childrenPadding: const EdgeInsets.only(bottom: ReadingLayout.sectionGap),
      children: [
        SelectableText(attribution.author.pseudonym),
        if (licenceUrl == null) SelectableText(licence) else link(licence, licenceUrl),
        for (final (label, text) in [
          (s.communityCredits, attribution.credits),
          (s.communityRightsStatement, attribution.rightsStatement),
          (s.communityChanges, attribution.modificationNote),
          (s.previewDeckDescription, snapshot.description),
        ])
          if (text.isNotEmpty) ...[
            const SizedBox(height: ReadingLayout.sectionGap),
            title(label),
            SelectableText(text),
          ],
        if (sources.isNotEmpty) ...[
          const SizedBox(height: ReadingLayout.sectionGap),
          title(s.communitySourceList),
          for (final source in sources)
            if (policyDestination(source) != null)
              Padding(
                padding: const EdgeInsets.only(top: ReadingLayout.gap),
                child: link(source, source),
              )
            else
              SelectableText(source),
        ],
      ],
    );
  }
}
