import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/domain.dart';
import '../accessibility/motion.dart';
import '../accessibility/motion_dropdown.dart';
import '../l10n/localization.dart';
import '../providers.dart';
import 'community_common.dart';
import 'community_providers.dart';
import 'owner_reports_screen.dart';
import 'preview_card.dart';

Future<void> openPublishSheet(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  sheetAnimationStyle: motionStyleOf(context),
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => const PublishSheet(),
);

class PublishSheet extends ConsumerStatefulWidget {
  const PublishSheet({super.key});
  @override
  ConsumerState<PublishSheet> createState() => _PublishSheetState();
}

class _PublishSheetState extends ConsumerState<PublishSheet> {
  final _name = TextEditingController(),
      _credits = TextEditingController(),
      _sources = TextEditingController(),
      _changes = TextEditingController();
  List<Deck> _decks = [];
  List<CommunityProposalPreview> _pending = [];
  Deck? _deck;
  CommunityProposalPreview? _preview;
  PublicDeckDetail? _published;
  bool _rights = false, _busy = false, _ready = false;
  Object? _error;
  @override
  void initState() {
    super.initState();
    _run(_load);
  }

  Future<void> _load() async {
    final repo = ref.read(communityRepositoryProvider);
    final feed = ref.read(feedRepositoryProvider);
    final profile = await repo.profile();
    final decks = (await feed.fetchDecks()).requireValue();
    final pending = await repo.pending();
    if (!mounted) return;
    _name.text = profile.author?.pseudonym ?? '';
    _decks = decks.where((d) => d.cardCount > 0 && d.revision != null).toList();
    _deck = _decks.firstOrNull;
    _pending = pending;
    _ready = true;
  }

  Future<void> _run(Future<void> Function() op) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await op();
    } catch (e) {
      if (mounted) _error = e;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _stage() async {
    final repo = ref.read(communityRepositoryProvider);
    final pack = (await ref.read(feedRepositoryProvider).exportDeck(_deck!.id)).requireValue();
    if (!mounted) return;
    final cards = pack.cards.where((c) => c.published);
    if (cards.isEmpty || pack.deck.revision == null) {
      communityToast(context, stringsOf(context).communityNoSource);
      return;
    }
    final request = CommunityProposalRequest(
      target: const PublishTarget(),
      sourceDeckId: pack.deck.id,
      sourceDeckRevision: pack.deck.revision!,
      cards: [for (final card in cards) CommunitySourceCard(cardId: card.id, revision: card.revision)],
      title: pack.deck.title,
      description: pack.deck.description,
      tags: pack.deck.tags,
      language: pack.deck.language,
      pseudonym: _name.text.trim(),
      credits: _credits.text.trim(),
      sources: _sources.text.split('\n').map((s) => s.trim()).where((s) => s.isNotEmpty).toList(),
      rightsStatement: stringsOf(context).communityRights,
      modificationNote: _changes.text.trim(),
    );
    await repo.rememberAuthor(request.pseudonym);
    if (!mounted) return;
    final staged = await repo.propose(request);
    if (mounted) {
      _preview = staged;
      _rights = false;
    }
  }

  Future<void> _approve() async {
    final receipt = _preview!.receipt;
    final detail = await ref
        .read(communityRepositoryProvider)
        .approve(
          CommunityApproval(
            proposalId: receipt.proposalId,
            snapshotDigest: receipt.snapshotDigest,
            license: CommunityLicense.ccBySa40,
          ),
        );
    if (mounted) {
      _published = detail;
      ref.read(communityRevisionProvider.notifier).changed();
    }
  }

  /// 拒绝暂存提案后从待审清单移除；已批准的公开版本不受影响。
  Future<void> _discard(CommunityProposalPreview proposal) async {
    final id = proposal.receipt.proposalId;
    await ref.read(communityRepositoryProvider).discardProposal(id);
    if (!mounted) return;
    _pending = _pending.where((pending) => pending.receipt.proposalId != id).toList();
    if (_preview?.receipt.proposalId == id) {
      _preview = null;
      _rights = false;
    }
    communityToast(context, stringsOf(context).communityProposalDiscarded);
  }

  Future<void> _unpublish(PublicDeckDetail published) async {
    if (!await confirmCommunityUnpublish(context) || !mounted) return;
    await ref
        .read(communityRepositoryProvider)
        .unpublish(CommunityUnpublish(publicDeckId: published.publicDeckId, expectedVersion: published.publicVersion));
    if (!mounted) return;
    _published = null;
    _preview = null;
    ref.read(communityRevisionProvider.notifier).changed();
    communityToast(context, stringsOf(context).communityUnpublished);
  }

  @override
  void dispose() {
    for (final c in [_name, _credits, _sources, _changes]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final p = _preview;
    final pub = _published;
    final mine = ref.watch(sessionProvider)?.user?.role;
    if (!{'owner', 'admin'}.contains(mine)) return Text(s.communityUnavailable);
    return FractionallySizedBox(
      heightFactor: .90,
      child: ListView(
        padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
        children: [
          Text(s.communityPublish, style: Theme.of(context).textTheme.headlineSmall),
          if (_busy) const LinearProgressIndicator(),
          if (_error != null) Text(communityError(context, _error!)),
          if (!_ready && !_busy) TextButton(onPressed: () => _run(_load), child: Text(s.retry)),
          if (pub != null) ...[
            Text(pub.snapshot.title),
            Text(s.communityVersion(pub.publicVersion)),
            FilledButton.icon(
              key: const ValueKey('publish-share'),
              onPressed: () => ref.read(communityLinkSharerProvider)(
                context,
                pub.snapshot.title,
                ref.read(communityRepositoryProvider).shareLink(pub.publicDeckId),
              ),
              icon: const Icon(Icons.share_outlined),
              label: Text(s.communityShare),
            ),
            TextButton(
              onPressed: () =>
                  copyCommunityLink(context, ref.read(communityRepositoryProvider).shareLink(pub.publicDeckId)),
              child: Text(s.communityCopy),
            ),
            TextButton(
              key: const ValueKey('publish-unpublish'),
              onPressed: _busy ? null : () => _run(() => _unpublish(pub)),
              child: Text(s.communityUnpublish),
            ),
          ] else if (p != null) ...[
            Text(s.communityAudience),
            if (p.clientLabel != null) Text(p.clientLabel!),
            ...snapshotWidgets(context, p.snapshot),
            if (p.omittedItems.isNotEmpty) ...[Text(s.communityOmitted), Text(p.omittedItems.join('\n'))],
            CheckboxListTile(
              title: Text(s.communityRights),
              value: _rights,
              onChanged: _busy ? null : (v) => setState(() => _rights = v ?? false),
            ),
            FilledButton(onPressed: _busy || !_rights ? null : () => _run(_approve), child: Text(s.communityApprove)),
            TextButton(
              onPressed: _busy
                  ? null
                  : () => setState(() {
                      _preview = null;
                      _rights = false;
                    }),
              child: Text(s.cancelAction),
            ),
            TextButton(
              key: const ValueKey('publish-discard'),
              onPressed: _busy ? null : () => _run(() => _discard(p)),
              child: Text(s.communityDiscardProposal),
            ),
          ] else if (_ready) ...[
            if (ref.watch(communityCardReportsProvider).asData?.value == true)
              ListTile(
                key: const ValueKey('owner-card-reports'),
                leading: const Icon(Icons.flag_outlined),
                title: Text(s.communityOwnerReports),
                onTap: _busy ? null : () => openOwnerCardReports(context),
              ),
            if (_pending.isNotEmpty) Text(s.communityPending),
            for (final proposal in _pending)
              ListTile(
                title: Text(proposal.snapshot.title),
                onTap: _busy
                    ? null
                    : () => setState(() {
                        _preview = proposal;
                        _rights = false;
                      }),
                trailing: TextButton(
                  onPressed: _busy ? null : () => _run(() => _discard(proposal)),
                  child: Text(s.communityDiscardProposal),
                ),
              ),
            if (_decks.isEmpty)
              Text(s.communityNoSource)
            else
              MotionDropdown<Deck>(
                value: _deck,
                isExpanded: true,
                decoration: InputDecoration(labelText: s.selectDeck),
                items: [for (final d in _decks) DropdownMenuItem(value: d, child: Text(d.title))],
                onChanged: _busy ? null : (d) => setState(() => _deck = d),
              ),
            TextField(
              controller: _name,
              enabled: !_busy,
              decoration: InputDecoration(
                labelText: s.communityName,
                suffixIcon: IconButton(
                  icon: const Icon(Icons.save_outlined),
                  tooltip: s.communitySavePseudonym,
                  onPressed: _busy || _name.text.trim().isEmpty
                      ? null
                      : () => _run(() async {
                          await ref.read(communityRepositoryProvider).rememberAuthor(_name.text.trim());
                          if (context.mounted) communityToast(context, s.contentSaved);
                        }),
                ),
              ),
              onChanged: (_) => setState(() {}),
            ),
            for (final field in [
              (_credits, s.communityCredits),
              (_sources, s.communitySources),
              (_changes, s.communityChanges),
            ])
              TextField(
                controller: field.$1,
                enabled: !_busy,
                maxLines: field.$1 == _sources ? 3 : 1,
                decoration: InputDecoration(labelText: field.$2),
                onChanged: (_) => setState(() {}),
              ),
            CheckboxListTile(
              title: Text(s.communityRights),
              value: _rights,
              onChanged: _busy ? null : (v) => setState(() => _rights = v ?? false),
            ),
            FilledButton(
              onPressed: _busy || !_rights || _deck == null || _name.text.trim().isEmpty ? null : () => _run(_stage),
              child: Text(s.communityStage),
            ),
          ],
        ],
      ),
    );
  }
}

Iterable<Widget> snapshotWidgets(BuildContext context, PublicDeckSnapshot snapshot) sync* {
  yield Text(snapshot.title, style: Theme.of(context).textTheme.titleLarge);
  final a = snapshot.attribution;
  yield Text(
    [
      snapshot.description,
      snapshot.language,
      snapshot.tags.join(' · '),
      a.author.pseudonym,
      'CC BY-SA 4.0',
      a.credits,
      ...a.sources,
      a.rightsStatement,
      a.modificationNote,
    ].where((s) => s.isNotEmpty).join('\n'),
  );
  for (final card in snapshot.cards) {
    yield const Divider();
    yield Text(publicFaceText(card.front));
    yield Text(publicFaceText(card.back));
  }
}
