import 'dart:async';

import 'package:dio/dio.dart';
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
import 'catalog_search.dart';
import 'community_common.dart';
import 'community_providers.dart';
import 'deck_preview_screen.dart';

typedef GuestCatalogPreview = Future<void> Function(BuildContext, PublicDeckSummary, CatalogSearch);

class CommunityCatalogScreen extends ConsumerStatefulWidget {
  const CommunityCatalogScreen({
    super.key,
    this.embedded = false,
    this.observedCopies = const {},
    this.onContinue,
    this.onBrowse,
  }) : onGuestPreview = null;

  const CommunityCatalogScreen.guest({super.key, required GuestCatalogPreview this.onGuestPreview})
    : embedded = false,
      observedCopies = const {},
      onContinue = null,
      onBrowse = null;

  final GuestCatalogPreview? onGuestPreview;
  final bool embedded;
  final Map<String, CommunityCopy> observedCopies;
  final ValueChanged<String>? onContinue;

  /// 逐张浏览社区卡片；服务端不支持时为空。
  final VoidCallback? onBrowse;

  @override
  ConsumerState<CommunityCatalogScreen> createState() => _CommunityCatalogState();
}

class _CommunityCatalogState extends ConsumerState<CommunityCatalogScreen> {
  static const _searchDelay = Duration(milliseconds: 300);
  static const _filteredPageBudget = 4;
  static const _chipPadding = EdgeInsets.symmetric(horizontal: 8, vertical: 3);
  final _tagFrequency = <String, int>{};
  final _difficulties = {'introductory', 'intermediate', 'advanced'};
  final _search = TextEditingController();
  final _filterScroll = ScrollController();
  final _resultsScroll = ScrollController();
  Cancelable? _debounce;
  bool _resumeDebounce = false;
  CancelToken? _request;
  bool _inputEmpty = true;
  String _effectiveQuery = '';
  String _localQuery = '';
  CatalogSearch? _term;
  bool _invalid = false;
  String? _language, _tag, _difficulty;
  List<PublicDeckSummary> _items = [];
  String? _cursor;
  Object? _error;
  bool _busy = false, _following = false, _joining = false;

  bool get _guest => widget.onGuestPreview != null;
  bool get _conceptSearch => _guest || ref.read(sessionProvider)?.serverInfo.supportsCommunityConceptSearch == true;
  bool get _allowed => _guest || ref.read(communityVisibleProvider);

  @override
  void initState() {
    super.initState();
    _search.addListener(_searchChanged);
    if (!_guest && _allowed) unawaited(_load());
  }

  bool _matchesFilters(PublicDeckSummary deck) {
    final family = deckLanguageFamily(deck.language);
    final language = const {'zh', 'en'}.contains(family) ? family : 'other';
    return (_language == null || language == _language) &&
        (_difficulty == null || deck.difficulty == _difficulty) &&
        (_tag == null || deck.tags.contains(_tag));
  }

  void _cancelRequest() {
    _request?.cancel();
    _request = null;
    _busy = false;
  }

  void _clearResults() {
    _cancelRequest();
    _items = [];
    _cursor = null;
    _error = null;
  }

  bool _matchesMetadata(PublicDeckSummary deck) =>
      _localQuery.isEmpty ||
      '${deck.title} ${deck.description} ${deck.tags.join(' ')} ${deck.author.pseudonym}'.toLowerCase().contains(
        _localQuery,
      );

  void _searchChanged() {
    final value = _search.value;
    if (_inputEmpty != value.text.isEmpty) setState(() => _inputEmpty = value.text.isEmpty);
    if (value.isComposingRangeValid && !value.composing.isCollapsed) {
      // 输入法提交时，即使查询未变，也要重新排期被取消的搜索。
      _resumeDebounce = _resumeDebounce || _debounce != null;
      _debounce?.cancel();
      _debounce = null;
      return;
    }
    final concept = _conceptSearch;
    final normalized = CatalogSearch.normalize(value.text);
    final effective = concept ? normalized : normalized.toLowerCase();
    final invalid = concept && effective.isNotEmpty && !CatalogSearch.isValid(effective);
    if (!_resumeDebounce && effective == _effectiveQuery && invalid == _invalid) return;
    _resumeDebounce = false;
    if (_resultsScroll.hasClients) _resultsScroll.jumpTo(0);
    _debounce?.cancel();
    setState(() {
      _effectiveQuery = effective;
      _invalid = invalid;
      if (concept) {
        _clearResults();
        _term = invalid || effective.isEmpty ? null : CatalogSearch(effective);
      }
      _debounce = invalid ? null : ref.read(schedulerProvider).schedule(_searchDelay, _submitSearch);
    });
  }

  void _submitSearch() {
    if (!mounted || _debounce == null) return;
    _debounce?.cancel();
    setState(() {
      _debounce = null;
      if (!_conceptSearch) _localQuery = _effectiveQuery;
    });
    if (_conceptSearch) {
      unawaited(_load());
    } else if (!_following && !_busy && _error == null && _cursor != null && !_items.any(_matchesResult)) {
      // 旧版目录保留已加载的页，仅在没有匹配项时继续查找。
      unawaited(_load(more: true));
    }
  }

  bool _matchesResult(PublicDeckSummary deck) => _matchesFilters(deck) && _matchesMetadata(deck);

  Future<void> _load({bool more = false}) async {
    if (!_allowed || (_conceptSearch && (_debounce != null || _resumeDebounce || _invalid))) return;
    final term = _conceptSearch ? _term : null;
    if (term == null && (_guest || _following)) return;
    if (!more) {
      _clearResults();
    } else {
      _cancelRequest();
    }
    final request = _request = CancelToken();
    final repo = ref.read(_guest ? guestRepositoryProvider : communityRepositoryProvider);
    final tag = _tag;
    final difficulty = _difficulty;
    final followed = _following ? ref.read(subscriptionsProvider).asData?.value : null;
    var cursor = _cursor;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_guest) {
        final info = await (ref.read(guestServerInfoProvider).hasError
            ? ref.refresh(guestServerInfoProvider.future)
            : ref.read(guestServerInfoProvider.future));
        if (!mounted || _request != request) return;
        if (!info.supportsCommunityConceptSearch) throw const _ConceptSearchUnavailable();
      }
      // 语言家族包含多个地区标签；服务端的 language 筛选只接受精确值。
      for (var i = 0; i < _filteredPageBudget; i++) {
        if (i > 0 && _language == null && followed == null && _localQuery.isEmpty) break;
        final page = term == null
            ? await repo.catalog(
                PublicCatalogQuery(tag: tag, difficulty: difficulty, cursor: cursor),
                cancelToken: request,
              )
            : await repo.search(term.query, tag: tag, difficulty: difficulty, cursor: cursor, cancelToken: request);
        if (!mounted || _request != request) return;
        if (cursor != null && cursor == page.nextCursor) throw const FormatException('Repeated catalog cursor');
        if (term != null && page.items.any((deck) => deck.searchMatch == null)) {
          throw const _ConceptSearchUnavailable();
        }
        setState(() {
          _items.addAll(page.items);
          _cursor = page.nextCursor;
          for (final deck in page.items) {
            if (deck.difficulty case final difficulty?) _difficulties.add(difficulty);
            if (tag == null) {
              for (final value in deck.tags.toSet()) {
                _tagFrequency.update(value, (count) => count + 1, ifAbsent: () => 1);
              }
            }
          }
        });
        cursor = page.nextCursor;
        if (cursor == null ||
            page.items.any((deck) => _matchesResult(deck) && (followed?.containsKey(deck.publicDeckId) ?? true))) {
          break;
        }
      }
    } catch (error) {
      if (mounted && _request == request) setState(() => _error = error);
    } finally {
      if (mounted && _request == request) {
        setState(() {
          _request = null;
          _busy = false;
        });
      }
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

  void _changeFilter(VoidCallback change) {
    if (_filterScroll.hasClients) _filterScroll.jumpTo(0);
    if (_resultsScroll.hasClients) _resultsScroll.jumpTo(0);
    setState(() {
      change();
      _clearResults();
    });
    unawaited(_load());
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _cancelRequest();
    _search.dispose();
    _filterScroll.dispose();
    _resultsScroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    if (_guest) {
      ref.watch(guestRepositoryProvider);
      ref.listen(guestServerInfoProvider, (_, _) {});
    } else {
      ref.listen(communityVisibleProvider, (_, allowed) {
        if (allowed) {
          unawaited(_load());
        } else {
          _clearResults();
        }
      });
      if (!ref.watch(communityVisibleProvider)) return Scaffold(appBar: AppBar(title: Text(s.communityTitle)));
      ref.listen(communityRevisionProvider, (_, _) => _load());
    }
    final subs = _guest ? null : ref.watch(subscriptionsProvider);
    final receipts = _guest ? const <String, CommunityCopy>{} : ref.watch(communityCopiesProvider);
    final followed = subs?.asData?.value ?? const <String, CommunitySubscriptionEntry>{};
    final browseFollowing = _following && _term == null && !_invalid;
    final source = browseFollowing ? [for (final e in followed.values) e.deck] : _items;
    final list = source.where(
      (deck) => _matchesResult(deck) && (!_following || followed.containsKey(deck.publicDeckId)),
    );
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
    final tags = {if (!_following || _term != null) ...topTags.take(6), ?_tag};
    final preparing = _busy || _debounce != null || _resumeDebounce || (_following && subs!.isLoading);
    final canLoadMore = _cursor != null;
    final search = _conceptSearch ? _term : null;
    Widget filterChip(String label, {required bool selected, bool removable = true, required VoidCallback action}) =>
        _CatalogFocusTarget(
          onActivate: action,
          child: FilterChip(
            materialTapTargetSize: MaterialTapTargetSize.padded,
            visualDensity: VisualDensity.standard,
            padding: _chipPadding,
            label: Text(label),
            selected: selected,
            showCheckmark: false,
            avatar: selected && removable ? const Icon(Icons.close, size: 18) : null,
            onSelected: (_) => action(),
          ),
        );

    Widget languageChip(String? language) {
      final selected = _language == language;
      return filterChip(
        language == null ? s.catalogAllLanguages : deckLanguageLabel(context, language),
        selected: selected,
        removable: language != null,
        action: () => _changeFilter(() => _language = selected ? null : language),
      );
    }

    Widget tagChip(String tag) =>
        filterChip('#$tag', selected: tag == _tag, action: () => _changeFilter(() => _tag = _tag == tag ? null : tag));

    String difficultyLabel(String value) => switch (value) {
      'introductory' => s.catalogIntroductory,
      'intermediate' => s.catalogIntermediate,
      'advanced' => s.catalogAdvanced,
      _ => value,
    };

    void selectTab(bool following) {
      if (_following == following) return;
      _changeFilter(() {
        _following = following;
        if (following && search == null) _tag = null;
      });
    }

    final colors = Theme.of(context).colorScheme;
    final filters = [
      if (!_guest)
        Semantics(
          container: true,
          child: Row(
            key: const ValueKey('catalog-tabs'),
            spacing: ReadingLayout.gap,
            children: [
              for (final (label, following) in [(s.catalogDiscover, false), (s.communityFollowing, true)])
                Expanded(
                  child: Semantics(
                    inMutuallyExclusiveGroup: true,
                    selected: _following == following,
                    child: _CatalogFocusTarget(
                      onActivate: () => selectTab(following),
                      child: TextButton(
                        style: ReadingLayout.compactButtonStyle.copyWith(
                          animationDuration: reduceMotionOf(context)
                              ? Duration.zero
                              : const Duration(milliseconds: 100),
                          shape: WidgetStatePropertyAll(
                            RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          backgroundColor: WidgetStatePropertyAll(
                            _following == following ? colors.secondaryContainer : colors.surfaceContainerLow,
                          ),
                          foregroundColor: WidgetStatePropertyAll(
                            _following == following ? colors.onSecondaryContainer : colors.onSurface,
                          ),
                        ),
                        onPressed: () => selectTab(following),
                        child: Text(label, textAlign: TextAlign.center),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      const SizedBox(height: ReadingLayout.gap),
      Row(
        spacing: ReadingLayout.gap,
        children: [
          Expanded(
            child: Semantics(
              // 输入后装饰标签隐藏，仍在同一个编辑节点上播报用途。
              hint: _inputEmpty ? null : s.catalogSearch,
              child: TextField(
                controller: _search,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  labelText: s.catalogSearch,
                  floatingLabelBehavior: FloatingLabelBehavior.never,
                  isDense: true,
                  constraints: const BoxConstraints(minHeight: ReadingLayout.touchTarget),
                  contentPadding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
                  prefixIcon: const Icon(Icons.search, size: 22),
                ),
                onSubmitted: (_) => _submitSearch(),
              ),
            ),
          ),
          if (!_inputEmpty)
            IconButton(
              style: ReadingLayout.buttonStyle,
              tooltip: s.catalogClearSearch,
              onPressed: _search.clear,
              icon: const Icon(Icons.clear),
            ),
        ],
      ),
      const SizedBox(height: 8),
      Scrollbar(
        controller: _filterScroll,
        thumbVisibility: true,
        interactive: false,
        thickness: 3,
        child: SingleChildScrollView(
          key: const ValueKey('catalog-filters'),
          controller: _filterScroll,
          scrollDirection: Axis.horizontal,
          primary: false,
          child: Row(
            spacing: 8,
            children: [
              if (_language case final language?) languageChip(language),
              if (_tag case final tag?) tagChip(tag),
              if (_difficulty case final difficulty?)
                filterChip(
                  difficultyLabel(difficulty),
                  selected: true,
                  action: () => _changeFilter(() => _difficulty = null),
                ),
              if (_search.text.isNotEmpty || _guest)
                PopupMenuButton<String>(
                  tooltip: s.catalogDifficulty,
                  popUpAnimationStyle: motionStyleOf(context),
                  onSelected: (value) => _changeFilter(() => _difficulty = value.isEmpty ? null : value),
                  itemBuilder: (_) => [
                    PopupMenuItem(value: '', child: Text(s.catalogAllDifficulties)),
                    for (final value in _difficulties) ...[
                      const PopupMenuDivider(height: ReadingLayout.gap, color: Colors.transparent),
                      PopupMenuItem(value: value, child: Text(difficultyLabel(value))),
                    ],
                  ],
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minHeight: ReadingLayout.touchTarget,
                      minWidth: ReadingLayout.touchTarget,
                    ),
                    child: Center(
                      child: Chip(
                        padding: _chipPadding,
                        label: Text(s.catalogDifficulty),
                        avatar: const Icon(Icons.arrow_drop_down),
                      ),
                    ),
                  ),
                ),
              for (final language in <String?>[null, 'zh', 'en'])
                if (language != _language || language == null) languageChip(language),
              if (_language != 'other') languageChip('other'),
              for (final tag in tags)
                if (tag != _tag) tagChip(tag),
            ],
          ),
        ),
      ),
      const SizedBox(height: 8),
    ];

    Widget deckCard(PublicDeckSummary deck) {
      final id = deck.publicDeckId;
      final observed = widget.observedCopies[id];
      final receipt = receipts[id];
      final cachedCopy = (observed?.version ?? 0) > (receipt?.version ?? 0) ? observed : receipt;
      final subscription = followed[id];
      final latest = subscription != null && subscription.deck.publicVersion > deck.publicVersion
          ? subscription.deck
          : deck;
      final name = titleCounts[deck.title] == 1 ? deck.title : '${deck.title} · ${deck.author.pseudonym}';
      var uniqueName = name;
      // 同名作者也可能发布多个同名卡组。
      for (var suffix = 2; !actionNames.add(uniqueName); suffix++) {
        uniqueName = '$name ($suffix)';
      }
      if (widget.onGuestPreview case final preview?) {
        return _CatalogDeckCard(
          deck: deck,
          actionName: uniqueName,
          search: search,
          onPreview: () => preview(context, deck, search!),
        );
      }
      final canLookup = ref.watch(communityForkLookupProvider);
      final canUpdate = ref.watch(communityForkUpdatesProvider);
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
            search: search,
            onPreview: () => openCommunityDetail(context, id, observedCopy: cachedCopy, search: search),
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

    final error = _error ?? (_following ? subs!.error : null);
    final status = switch (error) {
      ApiException(statusCode: 429) when search != null => s.catalogSearchRateLimited,
      _ConceptSearchUnavailable() => s.catalogSearchUnavailable,
      final error? => communityError(context, error),
      null when _invalid => s.catalogSearchInvalid,
      null when _guest && search == null => s.catalogSearchHint,
      null when list.isEmpty && !preparing && !canLoadMore =>
        search != null || _localQuery.isNotEmpty || _tag != null || _language != null || _difficulty != null
            ? s.catalogNoSearchResults
            : _following
            ? s.communityFollowingEmpty
            : s.communityEmpty,
      _ => null,
    };
    final results = SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      sliver: SliverList.list(
        children: [
          if (preparing)
            Semantics(
              liveRegion: true,
              label: s.loading,
              excludeSemantics: true,
              child: reduceMotionOf(context) ? Text(s.loading) : const LinearProgressIndicator(),
            ),
          if (status != null)
            Column(
              key: error == null ? null : const ValueKey('catalog-error'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(liveRegion: true, child: Text(status)),
                if (error != null && error is! _ConceptSearchUnavailable)
                  TextButton(
                    style: ReadingLayout.buttonStyle,
                    onPressed: _error == null
                        ? () => ref.invalidate(subscriptionsProvider)
                        : () => _load(more: canLoadMore),
                    child: Text(s.retry),
                  ),
              ],
            ),
          for (final deck in list) deckCard(deck),
          if (canLoadMore && error == null)
            TextButton(
              style: ReadingLayout.buttonStyle,
              onPressed: preparing ? null : () => _load(more: true),
              child: Text(s.communityMore),
            ),
        ],
      ),
    );

    return Scaffold(
      appBar: ReadingLayout.appBar(
        context,
        title: s.communityTitle,
        automaticallyImplyLeading: !widget.embedded,
        actions: [
          if (widget.onBrowse case final browse?)
            IconButton(tooltip: s.communityBrowse, onPressed: browse, icon: const Icon(Icons.swipe_vertical_outlined)),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: ReadingLayout.maxWidth),
            child: LayoutBuilder(
              builder: (context, constraints) {
                // 键盘或横屏压缩可用高度时，筛选区与列表一起滚动。
                final pinFilters = constraints.maxHeight >= 420;
                const inset = EdgeInsets.symmetric(horizontal: ReadingLayout.faceInset);
                final resultsView = CustomScrollView(
                  key: const PageStorageKey('community-catalog-list'),
                  controller: _resultsScroll,
                  slivers: [
                    if (!pinFilters)
                      SliverPadding(
                        padding: inset,
                        sliver: SliverList.list(children: filters),
                      ),
                    results,
                  ],
                );
                if (!pinFilters) return resultsView;
                return Column(
                  children: [
                    Padding(
                      padding: inset,
                      child: Column(children: filters),
                    ),
                    Expanded(child: resultsView),
                  ],
                );
              },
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
    this.primaryLabel,
    this.onPrimary,
    this.search,
    required this.onPreview,
  });

  final PublicDeckSummary deck;
  final String actionName;
  final String? primaryLabel;
  final CatalogSearch? search;
  final VoidCallback? onPrimary;
  final VoidCallback onPreview;

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final theme = Theme.of(context);
    final summary = deckSummary(deck.description);
    final title = shortDeckTitle(context, deck.title);
    final previewLabel = s.catalogDeckAction(s.communityPreview, actionName);
    final count = s.deckCardCount(deck.cardCount);
    final language = deckLanguageLabel(context, deck.language);
    final tags = deck.tags.toSet();
    final learners = deck.addedByCount > 0 ? s.catalogLearners(deck.addedByCount) : null;
    final search = this.search;
    final evidence = search == null ? null : deck.searchMatch;
    final evidenceLabel = evidence == null
        ? previewLabel
        : [previewLabel, search!.summary(context, evidence), ...search.snippets(context, evidence)].join('. ');
    final metaStyle = theme.textTheme.bodySmall!.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final metadata = Wrap(
      spacing: 8,
      runSpacing: 2,
      children: [
        Text('$count · $language', style: metaStyle),
        for (final tag in tags.take(2)) Text('#$tag', style: metaStyle),
        if (learners != null) Text(learners, style: metaStyle),
      ],
    );
    return Card(
      key: ValueKey('catalog-deck-${deck.publicDeckId}'),
      margin: const EdgeInsets.only(bottom: 8),
      elevation: 0,
      color: theme.colorScheme.surfaceContainer,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            label: evidenceLabel,
            hint: [?summary, count, language, ?learners].join(' · '),
            button: true,
            excludeSemantics: true,
            onTap: onPreview,
            child: InkWell(
              onTap: onPreview,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: ReadingLayout.touchTarget),
                child: Padding(
                  padding: EdgeInsetsDirectional.fromSTEB(12, 4, 12, primaryLabel == null ? 8 : 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      Text(title, style: theme.textTheme.titleSmall),
                      if (summary != null) Text(summary, maxLines: 1, overflow: TextOverflow.ellipsis),
                      if (primaryLabel == null) metadata,
                      if (evidence != null) CatalogEvidence(search: search!, evidence: evidence),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (primaryLabel case final label?) ...[
            const SizedBox(height: ReadingLayout.gap),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(12, 0, 12, 4),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final details = ExcludeSemantics(child: metadata);
                  final action = _CatalogFocusTarget(
                    onActivate: onPrimary,
                    child: FilledButton.tonal(
                      style: ReadingLayout.compactButtonStyle,
                      onPressed: onPrimary,
                      child: Text(
                        label,
                        textAlign: TextAlign.center,
                        semanticsLabel: s.catalogDeckAction(label, actionName),
                      ),
                    ),
                  );
                  // 两列过窄时让元数据占满一行，避免把标签和按钮拆成零碎的行。
                  if (constraints.maxWidth < MediaQuery.textScalerOf(context).scale(12) * 18) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 4,
                      children: [
                        details,
                        Align(alignment: AlignmentDirectional.centerEnd, child: action),
                      ],
                    );
                  }
                  return Row(
                    spacing: ReadingLayout.gap,
                    children: [
                      Expanded(child: details),
                      ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: constraints.maxWidth * 0.55),
                        child: action,
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 紧凑的可见表面保留整块触达区域作为键盘焦点。
class _CatalogFocusTarget extends StatefulWidget {
  const _CatalogFocusTarget({required this.onActivate, required this.child});

  final VoidCallback? onActivate;
  final Widget child;

  @override
  State<_CatalogFocusTarget> createState() => _CatalogFocusTargetState();
}

class _CatalogFocusTargetState extends State<_CatalogFocusTarget> {
  bool _highlight = false;

  @override
  Widget build(BuildContext context) => FocusableActionDetector(
    enabled: widget.onActivate != null,
    descendantsAreFocusable: false,
    onShowFocusHighlight: (show) => setState(() => _highlight = show),
    actions: {
      ActivateIntent: CallbackAction<ActivateIntent>(
        onInvoke: (_) {
          widget.onActivate?.call();
          return null;
        },
      ),
    },
    child: DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: _highlight ? Border.all(color: Theme.of(context).colorScheme.primary, width: 2) : null,
      ),
      child: widget.child,
    ),
  );
}

class _ConceptSearchUnavailable implements Exception {
  const _ConceptSearchUnavailable();
}
