import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors.dart';
import '../../domain/domain.dart';
import '../accessibility/motion.dart';
import '../audio/pronunciation.dart';
import '../feed/widgets/code_block.dart';
import '../l10n/localization.dart';
import '../layout/app_sheet.dart';
import '../layout/deck_labels.dart';
import '../layout/form_page.dart';
import '../layout/labeled_field.dart';
import '../layout/notice.dart';
import '../layout/reading_layout.dart';
import '../layout/section_card.dart';
import '../privacy/privacy_controller.dart';
import '../providers.dart';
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
          content: LabeledField(
            label: s.communityReason,
            child: TextField(
              autofocus: true,
              minLines: 2,
              maxLines: 5,
              // 服务端只收一段 500 字以内的文字，粘贴来的换行改成空格。
              maxLength: 500,
              buildCounter: LabeledField.counter,
              keyboardType: TextInputType.text,
              textInputAction: TextInputAction.done,
              onChanged: (v) => update(() => reason = v.replaceAll(RegExp(r'\s+'), ' ').trim()),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(s.cancelAction)),
            FilledButton(
              onPressed: reason.isEmpty ? null : () => Navigator.pop(ctx, reason),
              child: Text(s.cardReportSend),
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
    _DeckAction? picked;
    SheetAction option(_DeckAction value, String label, IconData icon, {String? hint, bool danger = false}) =>
        SheetAction(label, () => picked = value, icon: icon, hint: hint, danger: danger);
    await showActionSheet(
      context,
      title: s.cardMoreActions,
      actions: [
        if (guest || followed != null)
          option(
            _DeckAction.follow,
            followed == true ? s.communityUnfollow : s.communityFollow,
            Icons.bookmark_outline,
          ),
        option(_DeckAction.copy, s.communityCopy, Icons.link),
        if (own)
          option(_DeckAction.unpublish, s.communityUnpublish, Icons.public_off, danger: true)
        else if (!guest) ...[
          option(_DeckAction.hide, s.communityHide, Icons.visibility_off_outlined, hint: s.communityHideHint),
          option(_DeckAction.block, s.communityBlock, Icons.block, hint: s.communityBlockHint),
          option(_DeckAction.report, s.communityReport, Icons.flag_outlined),
        ],
      ],
    );
    final action = picked;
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
            if (!mounted) return;
            ref.invalidate(subscriptionsProvider);
            communityToast(context, followed == true ? s.communityUnfollowed : s.communityFollowed);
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
          communityToast(context, s.communityHidden);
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
          if (mounted) communityToast(context, s.communityReported);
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
      return _guestSummaryBody(context, summary);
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
    final parts = deck == null
        ? null
        : _deckParts(context, deck, guest: guest, hasNewVersion: followed?.hasNewVersion == true);
    return FormPage(
      title: s.communityDeck,
      scrollKey: const ValueKey('community-deck-preview'),
      busy: deck == null && result.isLoading,
      leading: _moderating ? const IconButton(onPressed: null, icon: BackButtonIcon()) : null,
      primary: parts?.primary,
      secondary: parts?.secondary,
      actions: [
        if (deck != null) ...[
          IconButton(
            key: const ValueKey('share-deck'),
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
          IconButton(
            key: const ValueKey('deck-more'),
            tooltip: s.previewMore,
            onPressed: _busy ? null : () => _more(deck, subscriptions?.asData?.value.containsKey(deck.publicDeckId)),
            icon: const Icon(Icons.more_horiz),
          ),
        ],
      ],
      children: [
        ...?parts?.children,
        if (deck == null && result.hasError)
          Notice(
            message: switch (result.error!) {
              ApiException(statusCode: 404) => s.communityDeckUnavailable,
              final error => communityError(context, error),
            },
            tone: NoticeTone.error,
            action: s.retry,
            onAction: () => ref.invalidate(publicSourceProvider(widget.id)),
          ),
      ],
    );
  }

  Widget _guestSummaryBody(BuildContext context, PublicDeckSummary deck) {
    final s = stringsOf(context);
    final theme = Theme.of(context);
    final summary = deckSummary(deck.description);
    return FormPage(
      title: s.communityDeck,
      primary: FilledButton(onPressed: () => _guestAction(CommunityAction.add), child: Text(s.communitySignIn)),
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: ReadingLayout.gap / 2,
          children: [
            Semantics(
              header: true,
              child: Text(shortDeckTitle(context, deck.title), style: theme.textTheme.titleLarge),
            ),
            if (summary != null) Text(summary, style: ReadingLayout.description),
            Text(
              [
                deck.author.pseudonym,
                deckLanguageLabel(context, deck.language),
                s.deckCardCount(deck.cardCount),
              ].join(' · '),
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ],
        ),
        if (deck.searchMatch case final evidence?) CatalogEvidence(search: widget.search!, evidence: evidence),
        Notice(message: s.catalogGuestPreviewSignIn),
      ],
    );
  }

  ({List<Widget> children, Widget primary, Widget secondary}) _deckParts(
    BuildContext context,
    PublicDeckDetail deck, {
    required bool guest,
    required bool hasNewVersion,
  }) {
    final s = stringsOf(context);
    final theme = Theme.of(context);
    final snapshot = deck.snapshot;
    // 按钮的字本来就大；系统字号很大时少放一点，不让底栏盖住试学卡片。
    final barScaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.4);
    final title = shortDeckTitle(context, snapshot.title);
    final summary = deckSummary(snapshot.description);
    final count = snapshot.cards.length;
    // 报告目标使用发布快照中的原始索引。
    final sampleIndices =
        widget.search?.sampleIndices(snapshot.cards) ?? List.generate(min(count, 3), (index) => index);
    final sampleHeight = (MediaQuery.sizeOf(context).height / 3).clamp(176.0, 240.0);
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
    // 已经加入的，或原本就是自己的卡组，直接去学。
    final mine = guest || !fromCatalog ? null : ref.watch(ownSourceDecksProvider).value?[id];
    final studyDeckId =
        mine ??
        (update || !fromCatalog
            ? null
            : copy?.deckId ?? (lookup == null ? ref.watch(communityCopiesProvider)[id]?.deckId : null));
    final session = ref.watch(sessionProvider);
    final children = <Widget>[
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: ReadingLayout.gap / 2,
        children: [
          Semantics(
            header: true,
            child: Text(
              title,
              semanticsLabel: snapshot.title,
              style: theme.textTheme.titleLarge,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          // 完整简介在「来源与许可」里。
          Text(
            summary ?? s.previewOutcomeFallback,
            style: ReadingLayout.description,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            [
              snapshot.attribution.author.pseudonym,
              deckLanguageLabel(context, snapshot.language),
              s.deckCardCount(count),
              if (deck.addedByCount > 0) s.catalogLearners(deck.addedByCount),
            ].join(' · '),
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
      if (hasNewVersion) Notice(message: s.communityNew),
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
      _SourceAndLicence(
        snapshot: snapshot,
        version: deck.publicVersion,
        linksEnabled: !_moderating,
        onOpenLink: (source) async {
          if (!_moderating && ModalRoute.of(context)?.isCurrent == true) {
            await openContentLink(context, ref, source);
          }
        },
      ),
      if (subs?.hasError == true)
        TextButton(onPressed: () => ref.invalidate(subscriptionsProvider), child: Text(s.previewRetryFollowing)),
    ];
    final primary = studyDeckId != null && session != null
        ? FilledButton(
            key: const ValueKey('deck-primary'),
            onPressed: _busy
                ? null
                : () {
                    final selection = ref.read(communityStudySelectionProvider.notifier);
                    Navigator.of(context).popUntil((route) => route.isFirst);
                    selection.select(session, studyDeckId);
                  },
            child: Text(s.contentStudy, textAlign: TextAlign.center),
          )
        : FilledButton(
            key: const ValueKey('deck-primary'),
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
              failed ? s.retry : (update ? s.communityUpdateAction : s.catalogJoin),
              textAlign: TextAlign.center,
              textScaler: barScaler,
            ),
          );
    final secondary = OutlinedButton(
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
      child: Text(s.previewViewAll(count), textAlign: TextAlign.center, textScaler: barScaler),
    );
    return (children: children, primary: primary, secondary: secondary);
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
  const _SourceAndLicence({
    required this.snapshot,
    required this.version,
    required this.linksEnabled,
    required this.onOpenLink,
  });

  final PublicDeckSnapshot snapshot;
  final int version;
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
    return SectionCard.rows(
      children: [
        ExpansionTile(
          key: const ValueKey('deck-source-and-licence'),
          title: title(s.previewSourceLicence),
          expansionAnimationStyle: motionStyleOf(context),
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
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
            const SizedBox(height: ReadingLayout.sectionGap),
            Text(s.communityVersion(version), style: theme.textTheme.bodySmall),
          ],
        ),
      ],
    );
  }
}
