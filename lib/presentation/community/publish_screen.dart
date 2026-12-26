/// 公开卡组：先填必要信息，再逐张核对会公开的内容，确认后给出分享方式。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors.dart';
import '../../data/api/memoswish_api.dart';
import '../../domain/domain.dart';
import '../accessibility/motion.dart';
import '../l10n/app_localizations.dart';
import '../l10n/localization.dart';
import '../layout/app_sheet.dart';
import '../layout/confirm.dart';
import '../layout/deck_labels.dart';
import '../layout/form_page.dart';
import '../layout/labeled_field.dart';
import '../layout/notice.dart';
import '../layout/reading_layout.dart';
import '../layout/section_card.dart';
import '../layout/setting_row.dart';
import '../layout/status_badge.dart';
import '../providers.dart';
import '../settings/server_info_provider.dart';
import 'community_common.dart';
import 'community_providers.dart';
import 'deck_preview_screen.dart';
import 'preview_card.dart';

/// 服务端一次最多公开这么多张卡片。
const publicDeckCardLimit = 100;

/// 直接从某个卡组进入时传入 [deckId]；审核已暂存的提案时传入 [proposal]。
Future<void> openPublishScreen(BuildContext context, {String? deckId, CommunityProposalPreview? proposal}) =>
    Navigator.of(context).push(
      motionPageRoute<void>(
        context,
        builder: (_) => PublishScreen(deckId: deckId, proposal: proposal),
      ),
    );

enum _Origin { mine, others }

class PublishScreen extends ConsumerStatefulWidget {
  const PublishScreen({super.key, this.deckId, this.proposal});

  final String? deckId;
  final CommunityProposalPreview? proposal;

  @override
  ConsumerState<PublishScreen> createState() => _PublishScreenState();
}

class _PublishScreenState extends ConsumerState<PublishScreen> {
  final _name = TextEditingController(),
      _credits = TextEditingController(),
      _sources = TextEditingController(),
      _changes = TextEditingController();
  late final Session? _session;
  List<Deck> _decks = [];
  Map<String, PublishedDeck> _published = {};
  Deck? _deck;
  _Origin? _origin;

  /// 选中卡组里会公开的卡片数；还没读到时为空。
  int? _ready;
  DeckPack? _pack;
  CommunityProposalPreview? _preview;
  PublicDeckDetail? _done;
  final _deckKey = GlobalKey(),
      _nameKey = GlobalKey(),
      _originKey = GlobalKey(),
      _sourcesKey = GlobalKey(),
      _rightsKey = GlobalKey();
  final _nameFocus = FocusNode(), _sourcesFocus = FocusNode();
  bool _loaded = false, _busy = false, _rights = false, _missing = false, _allCards = false;

  /// 失败的步骤各有自己的提示和重试方式。
  Object? _error;
  bool _loadFailed = false;

  @override
  void initState() {
    super.initState();
    _session = ref.read(sessionProvider);
    _preview = widget.proposal;
    if (_preview == null) unawaited(_run(_load));
  }

  @override
  void dispose() {
    _nameFocus.dispose();
    _sourcesFocus.dispose();
    for (final field in [_name, _credits, _sources, _changes]) {
      field.dispose();
    }
    super.dispose();
  }

  CommunityRepository get _repo => ref.read(communityRepositoryProvider);

  Future<void> _run(Future<void> Function() work) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await work();
    } catch (error) {
      if (error is ApiException && error.statusCode == 409) _pack = null;
      if (mounted) _error = error;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _load() async {
    _loadFailed = true;
    final profile = await _repo.profile();
    final decks = (await ref.read(feedRepositoryProvider).fetchDecks()).requireValue();
    await _loadPublished();
    if (!mounted) return;
    _loadFailed = false;
    if (_name.text.isEmpty) _name.text = profile.author?.pseudonym ?? '';
    _decks = decks.where((deck) => deck.cardCount > 0 && deck.revision != null).toList();
    _loaded = true;
    final wanted = _decks.where((deck) => deck.id == widget.deckId).firstOrNull;
    final chosen = wanted ?? (_decks.length == 1 ? _decks.single : null);
    if (chosen != null) await _select(chosen);
  }

  Future<void> _loadPublished() async {
    if (!(ref.read(currentServerInfoProvider)?.supportsPublishedDecks ?? false)) return;
    final published = await _repo.published();
    // 同一卡组公开过多次时，更新最近的那一份。
    if (mounted) _published = {for (final item in published.reversed) item.sourceDeckId: item};
  }

  /// 选中后就读取内容，草稿和张数上限在填写前说清楚。
  Future<void> _select(Deck deck) async {
    _deck = deck;
    _ready = null;
    _pack = null;
    final pack = (await ref.read(feedRepositoryProvider).exportDeck(deck.id)).requireValue();
    if (!mounted || _deck?.id != deck.id) return;
    _pack = pack;
    _ready = pack.cards.where((card) => card.published).length;
  }

  Future<void> _chooseDeck() async {
    final s = stringsOf(context);
    final chosen = await showChoiceSheet<String>(
      context,
      title: s.selectDeck,
      selected: _deck?.id,
      options: [
        for (final deck in _decks)
          SheetOption(
            deck.id,
            shortDeckTitle(context, deck.title),
            hint: [
              s.deckCardCount(deck.cardCount),
              if (_published.containsKey(deck.id)) s.publishAlreadyPublic,
            ].join(' · '),
          ),
      ],
    );
    if (chosen == null || !mounted) return;
    final deck = _decks.firstWhere((deck) => deck.id == chosen.value);
    if (deck.id == _deck?.id && _pack != null) return;
    await _run(() => _select(deck));
  }

  List<String> get _sourceLines =>
      _sources.text.split('\n').map((line) => line.trim()).where((line) => line.isNotEmpty).toList();

  bool get _complete =>
      _deck != null &&
      _name.text.trim().isNotEmpty &&
      (_origin == _Origin.mine || (_origin == _Origin.others && _sourceLines.isNotEmpty));

  bool get _dirty => _done == null && widget.proposal == null && (_origin != null || _changes.text.trim().isNotEmpty);

  /// 提示写好后滚到那一栏，不让人自己找。
  Future<void> _reveal(GlobalKey key) async {
    await WidgetsBinding.instance.endOfFrame;
    final target = key.currentContext;
    if (!mounted || target == null || !target.mounted) return;
    await Scrollable.ensureVisible(
      target,
      alignment: .5,
      duration: reduceMotionOf(context) ? Duration.zero : const Duration(milliseconds: 200),
    );
  }

  /// 缺什么就在哪一栏提示，不用灰掉的按钮让人猜。
  Future<void> _stage() async {
    if (!_complete) {
      setState(() => _missing = true);
      if (_deck == null) return _reveal(_deckKey);
      final (key, focus) = _name.text.trim().isEmpty
          ? (_nameKey, _nameFocus)
          : _origin == null
          ? (_originKey, null)
          : (_sourcesKey, _sourcesFocus);
      // 获得焦点只保证光标可见，提示在输入框下方，仍要一起滚出来。
      focus?.requestFocus();
      return _reveal(key);
    }
    final s = stringsOf(context);
    await _run(() async {
      if (_pack == null) {
        await _loadPublished();
        await _select(_deck!);
      }
      final pack = _pack;
      if (!mounted || pack == null || _ready == 0 || pack.deck.revision == null) return;
      final name = _name.text.trim();
      final credits = _credits.text.trim();
      final existing = _published[pack.deck.id];
      final staged = await _repo.propose(
        CommunityProposalRequest(
          target: existing == null
              ? const PublishTarget()
              : UpdateTarget(existing.publicDeckId, existing.publicVersion),
          sourceDeckId: pack.deck.id,
          sourceDeckRevision: pack.deck.revision!,
          cards: [
            for (final card in pack.cards.where((card) => card.published).take(publicDeckCardLimit))
              CommunitySourceCard(cardId: card.id, revision: card.revision),
          ],
          title: pack.deck.title,
          description: pack.deck.description,
          tags: pack.deck.tags,
          language: pack.deck.language,
          pseudonym: name,
          // 服务端要求署名和来源都不为空：自己写的卡片署自己的名字。
          credits: _origin == _Origin.others && credits.isNotEmpty ? credits : name,
          sources: _origin == _Origin.others ? _sourceLines : [s.publishOwnSource(name)],
          rightsStatement: s.communityRights,
          modificationNote: _changes.text.trim(),
        ),
      );
      if (!mounted) return;
      _preview = staged;
      _rights = false;
      _missing = false;
      _allCards = false;
    });
  }

  Future<void> _publish() async {
    if (!_rights) {
      setState(() => _missing = true);
      return _reveal(_rightsKey);
    }
    final receipt = _preview!.receipt;
    await _run(() async {
      final detail = await _repo.approve(
        CommunityApproval(
          proposalId: receipt.proposalId,
          snapshotDigest: receipt.snapshotDigest,
          license: CommunityLicense.ccBySa40,
        ),
      );
      if (!mounted) return;
      _done = detail;
      ref.read(communityRevisionProvider.notifier).changed();
    });
  }

  /// 回去修改时撤掉刚才暂存的预览，不在待确认清单里留下一份。
  /// 卡组可能同时在别处改过，再次预览时重新读取，不沿用旧的修订号。
  void _edit() {
    final staged = _preview!;
    setState(() {
      _preview = null;
      _pack = null;
      _rights = false;
      _missing = false;
      _error = null;
    });
    unawaited(_repo.discardProposal(staged.receipt.proposalId).catchError((Object _) {}));
  }

  Future<void> _discard() async {
    if (!await confirmAction(
          context,
          title: (s) => s.publishDiscardTitle,
          message: (s) => s.publishDiscardMessage,
          action: (s) => s.communityDiscardProposal,
        ) ||
        !mounted) {
      return;
    }
    await _run(() async {
      await _repo.discardProposal(_preview!.receipt.proposalId);
      if (!mounted) return;
      ref.read(communityRevisionProvider.notifier).changed();
      communityToast(context, stringsOf(context).communityProposalDiscarded);
      Navigator.of(context).pop();
    });
  }

  String _message(Object error) {
    final s = stringsOf(context);
    return switch (error) {
      ApiException(statusCode: 400) => s.publishRefused,
      ApiException(statusCode: 409) => s.publishChanged,
      _ => communityError(context, error),
    };
  }

  Future<void> _back() async {
    if (_busy) return;
    if (_done == null && _preview != null && widget.proposal == null) return _edit();
    final navigator = Navigator.of(context);
    if (!_dirty || await confirmDiscard(context)) {
      if (navigator.mounted) navigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final session = ref.watch(sessionProvider);
    if (!identical(session, _session) || !{'owner', 'admin'}.contains(session?.user?.role)) {
      return FormPage(title: s.communityPublish, children: [Text(s.communityUnavailable)]);
    }
    return PopScope<Object?>(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) unawaited(_back());
      },
      child: switch ((_done, _preview)) {
        (final done?, _) => _donePage(s, done),
        (_, final preview?) => _previewPage(s, preview),
        _ => _formPage(s),
      },
    );
  }

  Widget _formPage(AppLocalizations s) {
    final theme = Theme.of(context);
    final deck = _deck;
    final existing = deck == null ? null : _published[deck.id];
    final ready = _ready;
    final blocked = ready == 0;
    final variant = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return FormPage(
      key: const ValueKey('publish-form'),
      scrollKey: const PageStorageKey('publish-form'),
      title: existing == null ? s.communityPublish : s.publishUpdateTitle,
      busy: _busy,
      error: _error == null ? null : _message(_error!),
      primary: _loadFailed && !_loaded
          ? FilledButton(onPressed: _busy ? null : () => _run(_load), child: Text(s.retry))
          : _loaded && _decks.isEmpty
          ? null
          : FilledButton(
              key: const ValueKey('publish-continue'),
              onPressed: _busy || !_loaded || blocked ? null : _stage,
              child: Text(s.publishContinue),
            ),
      children: [
        if (_loaded && _decks.isEmpty)
          Notice(message: s.publishNoDecks)
        else ...[
          Text(s.publishIntro, style: variant),
          SectionCard.rows(
            key: _deckKey,
            title: s.publishDeck,
            error: _missing && deck == null ? s.publishDeckMissing : null,
            children: [
              SettingRow(
                key: const ValueKey('publish-deck'),
                icon: Icons.style_outlined,
                title: deck == null ? s.selectDeck : shortDeckTitle(context, deck.title),
                hint: deck == null
                    ? null
                    : [
                        s.deckCardCount(ready == null || ready == 0 ? deck.cardCount : ready),
                        deckLanguageLabel(context, deck.language),
                      ].join(' · '),
                trailing: const Icon(Icons.unfold_more, size: 20),
                onTap: _busy || !_loaded ? null : _chooseDeck,
              ),
            ],
          ),
          if (blocked)
            Notice(message: s.communityNoSource, tone: NoticeTone.warning)
          else if (deck != null && ready != null && ready > publicDeckCardLimit)
            Notice(message: s.publishTooMany(publicDeckCardLimit, ready), tone: NoticeTone.warning)
          else if (deck != null && ready != null && ready < deck.cardCount)
            Notice(message: s.publishDraftsStay(deck.cardCount - ready)),
          if (existing != null) Notice(message: s.publishUpdateHint(existing.publicVersion)),
          KeyedSubtree(
            key: _nameKey,
            child: LabeledField(
              label: s.communityName,
              helper: s.publishNameHint,
              error: _missing && _name.text.trim().isEmpty ? s.publishNameMissing : null,
              child: TextField(
                key: const ValueKey('publish-name'),
                focusNode: _nameFocus,
                controller: _name,
                enabled: !_busy && _loaded,
                maxLength: 80,
                textInputAction: TextInputAction.done,
                buildCounter: LabeledField.counter,
                onChanged: (_) => setState(() {}),
              ),
            ),
          ),
          RadioGroup<_Origin>(
            groupValue: _origin,
            onChanged: (value) {
              if (!_busy) {
                setState(() {
                  _origin = value;
                  _missing = false;
                });
              }
            },
            child: SectionCard.rows(
              key: _originKey,
              title: s.publishOrigin,
              error: _missing && _origin == null ? s.publishOriginMissing : null,
              children: [
                for (final (value, key, title, hint) in [
                  (_Origin.mine, 'publish-mine', s.publishOriginMine, null),
                  (_Origin.others, 'publish-others', s.publishOriginOthers, s.publishOriginOthersHint),
                ])
                  RowLine(
                    child: RadioListTile<_Origin>(
                      key: ValueKey(key),
                      value: value,
                      title: Text(title),
                      subtitle: hint == null ? null : Text(hint),
                    ),
                  ),
              ],
            ),
          ),
          if (_origin == _Origin.others) ...[
            KeyedSubtree(
              key: _sourcesKey,
              child: LabeledField(
                label: s.communitySources,
                error: _missing && _sourceLines.isEmpty ? s.publishSourcesMissing : null,
                child: TextField(
                  key: const ValueKey('publish-sources'),
                  focusNode: _sourcesFocus,
                  controller: _sources,
                  enabled: !_busy,
                  minLines: 2,
                  maxLines: 5,
                  decoration: InputDecoration(hintText: s.publishSourcesHint),
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ),
            LabeledField(
              label: s.publishCredits,
              child: TextField(key: const ValueKey('publish-credits'), controller: _credits, enabled: !_busy),
            ),
          ],
          if (existing != null)
            LabeledField(
              label: s.publishChanges,
              child: TextField(
                key: const ValueKey('publish-changes'),
                controller: _changes,
                enabled: !_busy,
                minLines: 1,
                maxLines: 3,
              ),
            ),
        ],
      ],
    );
  }

  Widget _previewPage(AppLocalizations s, CommunityProposalPreview preview) {
    final snapshot = preview.snapshot;
    final update = preview.target is UpdateTarget;
    const shown = 5;
    final cards = _allCards ? snapshot.cards : snapshot.cards.take(shown).toList();
    return FormPage(
      key: const ValueKey('publish-preview'),
      scrollKey: PageStorageKey(('publish-preview', preview.receipt.proposalId)),
      title: s.publishReviewTitle,
      busy: _busy,
      leading: BackButton(onPressed: _busy ? null : _back),
      error: _error == null ? null : _message(_error!),
      primary: FilledButton(
        key: const ValueKey('publish-approve'),
        onPressed: _busy ? null : _publish,
        child: Text(update ? s.publishUpdateAction : s.communityApprove),
      ),
      secondary: widget.proposal == null
          ? null
          : OutlinedButton(
              key: const ValueKey('publish-discard'),
              onPressed: _busy ? null : _discard,
              child: Text(s.communityDiscardProposal),
            ),
      children: [
        if (preview.clientLabel case final client?) Notice(message: s.publishPreparedBy(client)),
        SectionCard(
          padding: const EdgeInsets.all(16),
          children: [PublicDeckSummaryView(snapshot: snapshot)],
        ),
        if (preview.omittedItems.isNotEmpty) Notice(message: s.communityOmitted),
        SectionCard(
          title: s.deckCardCount(snapshot.cards.length),
          spacing: 0,
          padding: EdgeInsets.zero,
          children: [
            for (final (index, card) in cards.indexed) ...[
              if (index > 0) const Divider(height: 1),
              PublicCardRow(card: card),
            ],
            if (cards.length < snapshot.cards.length) ...[
              const Divider(height: 1),
              TextButton(
                key: const ValueKey('publish-all-cards'),
                onPressed: () => setState(() => _allCards = true),
                child: Text(s.previewViewAll(snapshot.cards.length)),
              ),
            ],
          ],
        ),
        SectionCard.rows(
          key: _rightsKey,
          error: _missing && !_rights ? s.publishRightsMissing : null,
          children: [
            CheckboxListTile(
              key: const ValueKey('publish-rights'),
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(s.communityRights),
              subtitle: Text(s.publishLicence),
              value: _rights,
              onChanged: _busy ? null : (value) => setState(() => _rights = value ?? false),
            ),
          ],
        ),
      ],
    );
  }

  Widget _donePage(AppLocalizations s, PublicDeckDetail deck) {
    final theme = Theme.of(context);
    final link = _repo.shareLink(deck.publicDeckId);
    final title = shortDeckTitle(context, deck.snapshot.title);
    return FormPage(
      key: const ValueKey('publish-done'),
      title: deck.publicVersion > 1 ? s.publishUpdateTitle : s.communityPublish,
      leading: CloseButton(onPressed: _back),
      primary: FilledButton.icon(
        key: const ValueKey('publish-share'),
        onPressed: () => ref.read(communityLinkSharerProvider)(context, deck.snapshot.title, link),
        icon: const Icon(Icons.share_outlined),
        label: Text(s.communityShare),
      ),
      secondary: OutlinedButton(key: const ValueKey('publish-finish'), onPressed: _back, child: Text(s.doneAction)),
      children: [
        const SizedBox(height: 24),
        const Center(child: StatusBadge(Icons.check, done: true)),
        Semantics(
          liveRegion: true,
          child: Column(
            spacing: ReadingLayout.gap,
            children: [
              Text(
                deck.publicVersion > 1 ? s.publishUpdatedTitle : s.publishDoneTitle,
                style: theme.textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
              Text(
                s.publishDoneHint(title),
                style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
        SectionCard.rows(
          children: [
            SettingRow(
              key: const ValueKey('publish-copy'),
              icon: Icons.link,
              title: s.communityCopy,
              trailing: const SizedBox.shrink(),
              onTap: () => copyCommunityLink(context, link),
            ),
            if (ref.watch(communityVisibleProvider))
              SettingRow(
                key: const ValueKey('publish-open'),
                icon: Icons.groups_outlined,
                title: s.publishOpen,
                onTap: () => openCommunityDetail(context, deck.publicDeckId),
              ),
          ],
        ),
      ],
    );
  }
}

/// 会公开的卡组信息，按读者看到的样子排列。
class PublicDeckSummaryView extends StatelessWidget {
  const PublicDeckSummaryView({super.key, required this.snapshot});
  final PublicDeckSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final text = Theme.of(context).textTheme;
    final muted = text.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);
    final a = snapshot.attribution;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: ReadingLayout.gap,
      children: [
        Text(snapshot.title, style: text.titleLarge),
        if (snapshot.description.trim().isNotEmpty) Text(snapshot.description, style: text.bodyMedium),
        Text(
          [
            s.publishBy(a.author.pseudonym),
            deckLanguageLabel(context, snapshot.language),
            if (snapshot.tags.isNotEmpty) snapshot.tags.map((tag) => '#$tag').join(' '),
          ].join(' · '),
          style: muted,
        ),
        for (final (label, value) in [
          (s.communitySourceList, a.sources.join('\n')),
          if (a.credits.trim() != a.author.pseudonym) (s.communityCreditButton, a.credits),
          (s.publishChangesLabel, a.modificationNote),
        ])
          if (value.trim().isNotEmpty)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: text.labelMedium?.copyWith(color: muted?.color)),
                Text(value, style: text.bodyMedium),
              ],
            ),
      ],
    );
  }
}

class PublicCardRow extends StatelessWidget {
  const PublicCardRow({super.key, required this.card});
  final PublicCardSnapshot card;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final [front, ...details] = publicFaceText(card.front).split('\n\n');
    final back = [
      ...details,
      publicFaceText(card.back).replaceAll('\n\n', '\n'),
    ].where((part) => part.isNotEmpty).join('\n');
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: MergeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 4,
          children: [
            Text(front, style: text.titleSmall),
            if (back.isNotEmpty)
              Text(back, style: text.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ],
        ),
      ),
    );
  }
}
