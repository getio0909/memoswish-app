import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/clock.dart';
import '../../core/errors.dart';
import '../../domain/domain.dart';
import '../accessibility/motion.dart';
import '../l10n/localization.dart';
import '../layout/deck_labels.dart';
import '../layout/reading_layout.dart';
import '../providers.dart';
import 'community_common.dart';
import 'community_providers.dart';
import 'publish_sheet.dart' show snapshotWidgets;

class CommunityCatalogScreen extends ConsumerStatefulWidget {
  const CommunityCatalogScreen({super.key, this.embedded = false, this.observedCopies = const {}, this.onContinue});

  final bool embedded;
  final Map<String, CommunityCopy> observedCopies;
  final ValueChanged<String>? onContinue;

  @override
  ConsumerState<CommunityCatalogScreen> createState() => _CommunityCatalogState();
}

class _CommunityCatalogState extends ConsumerState<CommunityCatalogScreen> {
  static const _searchDelay = Duration(milliseconds: 300);
  static const _searchPageBudget = 4;
  final Map<String, int> _tagFrequency = {};
  final _search = TextEditingController();
  final _filterScroll = ScrollController();
  Cancelable? _debounce;
  String _query = '';
  String? _language, _tag;
  List<PublicDeckSummary> _items = [];
  String? _cursor;
  Object? _error;
  bool _busy = false, _following = false, _joining = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    if (ref.read(communityVisibleProvider)) _load();
  }

  bool _matches(PublicDeckSummary deck) {
    final family = deckLanguageFamily(deck.language);
    final language = const {'zh', 'en'}.contains(family) ? family : 'other';
    if (_language != null && language != _language) return false;
    return _query.isEmpty ||
        '${deck.title} ${deck.description} ${deck.tags.join(' ')} ${deck.author.pseudonym}'.toLowerCase().contains(
          _query,
        );
  }

  void _searchChanged(String value) {
    _debounce?.cancel();
    _debounce = ref.read(schedulerProvider).schedule(_searchDelay, () {
      if (!mounted) return;
      _applySearch(value);
    });
    setState(() {});
  }

  void _applySearch(String value) {
    _debounce?.cancel();
    setState(() => _query = value.trim().toLowerCase());
    unawaited(_findMatch());
  }

  Future<void> _findMatch() async {
    // 复用目录游标，按需查找后续页。大量结果仍由用户按页展开。
    for (var page = 0; page < _searchPageBudget; page++) {
      if (!mounted || _following || _busy || _error != null || _cursor == null || _items.any(_matches)) {
        return;
      }
      await _load(more: true, findMatch: false);
    }
  }

  Future<void> _load({bool more = false, bool findMatch = true}) async {
    final gen = ++_generation;
    final cursor = more ? _cursor : null;
    final tag = _tag;
    setState(() {
      _busy = true;
      _error = null;
      if (!more) {
        _items = [];
        _cursor = null;
        if (tag == null) _tagFrequency.clear();
      }
    });
    try {
      final page = await ref.read(communityRepositoryProvider).catalog(PublicCatalogQuery(tag: tag, cursor: cursor));
      if (!mounted || gen != _generation) return;
      if (cursor != null && cursor == page.nextCursor) throw const FormatException('Repeated catalog cursor');
      setState(() {
        _items = [..._items, ...page.items];
        _cursor = page.nextCursor;
        if (tag == null) {
          for (final deck in page.items) {
            for (final value in deck.tags.toSet()) {
              _tagFrequency.update(value, (count) => count + 1, ifAbsent: () => 1);
            }
          }
        }
      });
    } catch (e) {
      if (mounted && gen == _generation) setState(() => _error = e);
    } finally {
      if (mounted && gen == _generation) setState(() => _busy = false);
    }
    if (findMatch && mounted && gen == _generation && (_query.isNotEmpty || _language != null)) {
      unawaited(_findMatch());
    }
  }

  Future<void> _join(PublicDeckSummary deck, {required bool update, String? updateDeckId}) async {
    if (_joining || !ref.read(communityVisibleProvider)) return;
    setState(() => _joining = true);
    try {
      final command = CommunityFork(publicDeckId: deck.publicDeckId, publicVersion: deck.publicVersion);
      if (update) {
        await offerCommunityVersion(
          context,
          ref,
          command: command,
          updateDeckId: updateDeckId,
          title: shortDeckTitle(context, deck.title),
        );
      } else {
        await addCommunityDeck(context, ref, command);
      }
    } catch (error) {
      if (mounted) communityToast(context, communityError(context, error));
    } finally {
      if (mounted) setState(() => _joining = false);
    }
  }

  void _selectTag(String value) {
    _filterScroll.jumpTo(0);
    if (_following) {
      setState(() => _following = false);
    }
    _tag = _tag == value ? null : value;
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _filterScroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    ref.listen(communityVisibleProvider, (previous, allowed) {
      if (allowed) {
        unawaited(_load());
      } else {
        _generation++;
        _items = [];
        _cursor = null;
        _tagFrequency.clear();
      }
    });
    if (!ref.watch(communityVisibleProvider)) return Scaffold(appBar: AppBar(title: Text(s.communityTitle)));
    final subs = ref.watch(subscriptionsProvider);
    final receipts = ref.watch(communityCopiesProvider);
    ref.listen(communityRevisionProvider, (_, _) => _load());
    final source = _following
        ? [for (final e in subs.asData?.value.values ?? <CommunitySubscriptionEntry>[]) e.deck]
        : _items;
    final list = source.where(_matches);
    final titleCounts = <String, int>{};
    for (final deck in list) {
      titleCounts.update(deck.title, (count) => count + 1, ifAbsent: () => 1);
    }
    final actionNames = <String>{};
    final topTags = _tagFrequency.keys.toList()
      ..sort((a, b) {
        final rank = _tagFrequency[b]!.compareTo(_tagFrequency[a]!);
        return rank == 0 ? a.compareTo(b) : rank;
      });
    final tags = {if (!_following) ...topTags.take(6), ?_tag};
    final preparing = _following ? subs.isLoading : _busy;
    final canLoadMore = !_following && _cursor != null;
    Widget languageChip(String? language) {
      final selected = _language == language;
      return FilterChip(
        label: Text(language == null ? s.catalogAllLanguages : deckLanguageLabel(context, language)),
        selected: selected,
        showCheckmark: false,
        avatar: selected && language != null ? const Icon(Icons.close, size: 18) : null,
        onSelected: (_) {
          _filterScroll.jumpTo(0);
          setState(() => _language = selected ? null : language);
          unawaited(_findMatch());
        },
      );
    }

    Widget followingChip() => FilterChip(
      label: Text(s.communityFollowing),
      selected: _following,
      showCheckmark: false,
      avatar: _following ? const Icon(Icons.close, size: 18) : null,
      onSelected: (value) {
        _filterScroll.jumpTo(0);
        final resetTag = value && _tag != null;
        setState(() {
          _following = value;
          if (resetTag) _tag = null;
        });
        if (resetTag) {
          unawaited(_load());
        } else if (!value && (_query.isNotEmpty || _language != null)) {
          unawaited(_findMatch());
        }
      },
    );

    Widget tagChip(String tag) => FilterChip(
      label: Text('#$tag'),
      selected: tag == _tag,
      showCheckmark: false,
      avatar: tag == _tag ? const Icon(Icons.close, size: 18) : null,
      onSelected: (_) => _selectTag(tag),
    );

    final filters = [
      TextField(
        controller: _search,
        decoration: InputDecoration(
          labelText: s.catalogSearch,
          prefixIcon: const Icon(Icons.search),
          suffixIcon: _search.text.isEmpty
              ? null
              : IconButton(
                  tooltip: MaterialLocalizations.of(context).deleteButtonTooltip,
                  onPressed: () {
                    _search.clear();
                    _applySearch('');
                  },
                  icon: const Icon(Icons.clear),
                ),
        ),
        onChanged: _searchChanged,
        onSubmitted: _applySearch,
      ),
      const SizedBox(height: 8),
      SingleChildScrollView(
        key: const ValueKey('catalog-filters'),
        controller: _filterScroll,
        scrollDirection: Axis.horizontal,
        primary: false,
        child: Row(
          spacing: 8,
          children: [
            if (_language case final language?) languageChip(language),
            if (_following) followingChip(),
            if (_tag case final tag?) tagChip(tag),
            for (final language in <String?>[null, 'zh', 'en'])
              if (language != _language || language == null) languageChip(language),
            if (!_following) followingChip(),
            if (_language != 'other') languageChip('other'),
            for (final tag in tags)
              if (tag != _tag && !_following) tagChip(tag),
          ],
        ),
      ),
      const SizedBox(height: 8),
    ];

    Widget deckCard(PublicDeckSummary deck) {
      final id = deck.publicDeckId;
      final observed = widget.observedCopies[id];
      final receipt = receipts[id];
      final cachedCopy = (observed?.version ?? 0) > (receipt?.version ?? 0) ? observed : receipt;
      final canLookup = ref.watch(communityForkLookupProvider);
      final canUpdate = ref.watch(communityForkUpdatesProvider);
      final subscription = subs.asData?.value[id];
      final latest = subscription != null && subscription.deck.publicVersion > deck.publicVersion
          ? subscription.deck
          : deck;
      final name = titleCounts[deck.title] == 1 ? deck.title : '${deck.title} · ${deck.author.pseudonym}';
      var uniqueName = name;
      // 同名作者也可能发布多个同名卡组。
      for (var suffix = 2; !actionNames.add(uniqueName); suffix++) {
        uniqueName = '$name ($suffix)';
      }
      return Consumer(
        builder: (context, ref, _) {
          final lookup = canLookup ? ref.watch(currentCommunityForkProvider((publicDeckId: id, deckId: null))) : null;
          final found = lookup?.asData?.value;
          final copy = canLookup
              ? (found == null ? null : (deckId: found.deckId, version: found.publicVersion))
              : cachedCopy;
          final update = copy != null
              ? latest.publicVersion > copy.version
              : !canLookup && subscription?.hasNewVersion == true;
          final resume = widget.onContinue;
          final canContinue = copy != null && !update && resume != null;
          final failed = lookup?.hasError == true;
          return _CatalogDeckCard(
            deck: deck,
            actionName: uniqueName,
            onPreview: () => openCommunityDetail(context, id, observedCopy: cachedCopy),
            primaryLabel: failed
                ? s.retry
                : (update ? s.catalogUpdate : (canContinue ? s.catalogContinue : s.catalogJoin)),
            onPrimary: _joining || lookup?.isLoading == true
                ? null
                : failed
                ? () => ref.invalidate(currentCommunityForkProvider((publicDeckId: id, deckId: null)))
                : canContinue
                ? () => resume(copy.deckId)
                : () => _join(latest, update: update, updateDeckId: canUpdate && update ? copy?.deckId : null),
          );
        },
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(s.communityTitle), automaticallyImplyLeading: !widget.embedded),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: ReadingLayout.maxWidth),
            child: CustomScrollView(
              key: const PageStorageKey('community-catalog-list'),
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                  sliver: SliverList.list(children: filters),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  sliver: SliverList.list(
                    children: [
                      if (preparing) LinearProgressIndicator(semanticsLabel: s.loading),
                      if (_following && subs.hasError) ...[
                        Text(communityError(context, subs.error!)),
                        TextButton(onPressed: () => ref.invalidate(subscriptionsProvider), child: Text(s.retry)),
                      ],
                      if (!_following && _error != null) ...[
                        Text(communityError(context, _error!)),
                        TextButton(
                          onPressed: () => _load(more: canLoadMore),
                          child: Text(s.retry),
                        ),
                      ],
                      if (list.isEmpty && !preparing && (_following ? subs.hasValue : _error == null && !canLoadMore))
                        Text(
                          _query.isNotEmpty || _tag != null || _language != null
                              ? s.catalogNoSearchResults
                              : _following
                              ? s.communityFollowingEmpty
                              : s.communityEmpty,
                        ),
                      for (final deck in list) deckCard(deck),
                      if (canLoadMore && _error == null)
                        TextButton(onPressed: _busy ? null : () => _load(more: true), child: Text(s.communityMore)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CatalogDeckCard extends StatelessWidget {
  const _CatalogDeckCard({
    required this.deck,
    required this.actionName,
    required this.primaryLabel,
    required this.onPrimary,
    required this.onPreview,
  });

  final PublicDeckSummary deck;
  final String actionName;
  final String primaryLabel;
  final VoidCallback? onPrimary;
  final VoidCallback onPreview;

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final theme = Theme.of(context);
    final summary = deckSummary(deck.description);
    final title = shortDeckTitle(context, deck.title);
    final previewLabel = s.catalogDeckAction(s.communityPreview, actionName);
    final metaStyle = theme.textTheme.bodySmall!.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return Card(
      key: ValueKey('catalog-deck-${deck.publicDeckId}'),
      margin: const EdgeInsets.only(bottom: 8),
      elevation: 0,
      color: theme.colorScheme.surfaceContainer,
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 12, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 4,
          children: [
            Semantics(header: true, child: Text(title, style: theme.textTheme.titleMedium)),
            if (summary != null) Text(summary, maxLines: 1, overflow: TextOverflow.ellipsis),
            Wrap(
              spacing: 8,
              runSpacing: 2,
              children: [
                Text(
                  '${s.deckCardCount(deck.cardCount)} · ${deckLanguageLabel(context, deck.language)}',
                  style: metaStyle,
                ),
                for (final tag in deck.tags.toSet().take(2)) Text('#$tag', style: metaStyle),
                if (deck.addedByCount > 0) Text(s.catalogLearners(deck.addedByCount), style: metaStyle),
              ],
            ),
            Row(
              children: [
                Flexible(
                  child: FilledButton(
                    onPressed: onPrimary,
                    child: Text(primaryLabel, semanticsLabel: s.catalogDeckAction(primaryLabel, actionName)),
                  ),
                ),
                const SizedBox(width: 8),
                Tooltip(
                  message: previewLabel,
                  excludeFromSemantics: true,
                  child: IconButton(
                    style: ReadingLayout.buttonStyle,
                    onPressed: onPreview,
                    icon: Icon(Icons.menu_book_outlined, semanticLabel: previewLabel),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> openCommunityDetail(BuildContext context, String id, {CommunityCopy? observedCopy}) =>
    Navigator.of(context).push(
      motionPageRoute<void>(
        context,
        builder: (_) => CommunityDeckScreen(id: id, observedCopy: observedCopy),
      ),
    );

class CommunityDeckScreen extends ConsumerStatefulWidget {
  const CommunityDeckScreen({super.key, required this.id, this.observedCopy});
  final String id;
  final CommunityCopy? observedCopy;
  @override
  ConsumerState<CommunityDeckScreen> createState() => _CommunityDeckState();
}

class _CommunityDeckState extends ConsumerState<CommunityDeckScreen> {
  late Future<PublicDeckDetail> _detail;
  bool _busy = false;
  @override
  void initState() {
    super.initState();
    _detail = ref.read(communityRepositoryProvider).detail(widget.id);
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      if (mounted) communityToast(context, communityError(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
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

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    if (!ref.watch(communityVisibleProvider)) return Scaffold(appBar: AppBar());
    final repo = ref.watch(communityRepositoryProvider);
    final subs = ref.watch(subscriptionsProvider);
    return Scaffold(
      appBar: AppBar(title: Text(s.communityPreview)),
      body: FutureBuilder(
        future: _detail,
        builder: (ctx, snap) {
          if (snap.hasError) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(switch (snap.error!) {
                    ApiException(statusCode: 404) => s.communityDeckUnavailable,
                    final error => communityError(context, error),
                  }),
                  TextButton(onPressed: () => setState(() => _detail = repo.detail(widget.id)), child: Text(s.retry)),
                ],
              ),
            );
          }
          final deck = snap.data;
          if (deck == null) return const Center(child: CircularProgressIndicator());
          final id = deck.publicDeckId, version = deck.publicVersion;
          final followed = subs.asData?.value[id];
          final lookup = ref.watch(communityForkLookupProvider)
              ? ref.watch(currentCommunityForkProvider((publicDeckId: id, deckId: null)))
              : null;
          final copy = lookup?.asData?.value;
          final cachedVersion = ref.watch(communityCopiesProvider)[id]?.version;
          final knownVersion = max(widget.observedCopy?.version ?? 0, cachedVersion ?? 0);
          final update = lookup != null
              ? copy != null && copy.publicVersion < version
              : (knownVersion > 0 ? knownVersion < version : followed?.hasNewVersion == true);
          final canUpdate = ref.watch(communityForkUpdatesProvider);
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                [
                  s.communityVersion(version),
                  if (deck.addedByCount > 0) s.communityAddedCount(deck.addedByCount),
                ].join(' · '),
              ),
              if (followed?.hasNewVersion == true) Text(s.communityNew),
              Wrap(
                children: [
                  FilledButton(
                    onPressed: _busy || lookup?.isLoading == true
                        ? null
                        : lookup?.hasError == true
                        ? () => ref.invalidate(currentCommunityForkProvider((publicDeckId: id, deckId: null)))
                        : () => _run(
                            () => update
                                ? offerCommunityVersion(
                                    context,
                                    ref,
                                    command: CommunityFork(publicDeckId: id, publicVersion: version),
                                    updateDeckId: canUpdate ? copy?.deckId : null,
                                    title: shortDeckTitle(context, deck.snapshot.title),
                                  )
                                : addCommunityDeck(
                                    context,
                                    ref,
                                    CommunityFork(publicDeckId: id, publicVersion: version),
                                  ),
                          ),
                    child: Text(
                      lookup?.hasError == true ? s.retry : (update ? s.communityUpdateAction : s.communityAdd),
                    ),
                  ),
                  OutlinedButton(
                    onPressed: _busy || !subs.hasValue
                        ? null
                        : () => _run(() async {
                            await repo.subscribe(CommunitySubscription(publicDeckId: id, subscribed: followed == null));
                            if (mounted) ref.invalidate(subscriptionsProvider);
                          }),
                    child: Text(followed == null ? s.communityFollow : s.communityUnfollow),
                  ),
                  TextButton(
                    onPressed: () => _run(() => copyCommunityLink(context, repo.shareLink(id))),
                    child: Text(s.communityCopy),
                  ),
                ],
              ),
              if (subs.hasError)
                TextButton(onPressed: () => ref.invalidate(subscriptionsProvider), child: Text(s.retry)),
              ...snapshotWidgets(context, deck.snapshot),
              Wrap(
                children: [
                  for (final hide in [true, false])
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => _run(() async {
                              if (hide) {
                                await repo.hide(CommunityHide(publicDeckId: id, hidden: true));
                              } else {
                                await repo.block(
                                  CommunityBlock(
                                    publicAuthorId: deck.snapshot.attribution.author.publicAuthorId,
                                    blocked: true,
                                  ),
                                );
                              }
                              if (!context.mounted) return;
                              ref.invalidate(subscriptionsProvider);
                              ref.read(communityRevisionProvider.notifier).changed();
                              Navigator.pop(context);
                              communityToast(context, s.communityDone);
                            }),
                      child: Text(hide ? s.communityHide : s.communityBlock),
                    ),
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => _run(() async {
                            final reason = await _reason();
                            if (reason == null || !mounted) return;
                            await repo.report(
                              CommunityReport(publicDeckId: id, publicVersion: version, reason: reason),
                            );
                            if (context.mounted) communityToast(context, s.communityDone);
                          }),
                    child: Text(s.communityReport),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}
