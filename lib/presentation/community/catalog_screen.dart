import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/clock.dart';
import '../../core/errors.dart';
import '../../core/logging.dart';
import '../../domain/domain.dart';
import '../accessibility/motion.dart';
import '../l10n/localization.dart';
import '../layout/app_sheet.dart';
import '../layout/deck_labels.dart';
import '../layout/notice.dart';
import '../layout/paper.dart';
import '../layout/plain_chips.dart';
import '../layout/reading_layout.dart';
import '../layout/search_field.dart';
import '../layout/status_badge.dart';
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
    this.onPickStarter,
  }) : onGuestPreview = null;

  const CommunityCatalogScreen.guest({super.key, required GuestCatalogPreview this.onGuestPreview})
    : embedded = false,
      observedCopies = const {},
      onContinue = null,
      onBrowse = null,
      onPickStarter = null;

  final GuestCatalogPreview? onGuestPreview;
  final bool embedded;
  final Map<String, CommunityCopy> observedCopies;
  final ValueChanged<String>? onContinue;

  /// 逐张浏览社区卡片；服务端不支持时为空。
  final VoidCallback? onBrowse;

  /// 社区还是空的时，先去选现成的卡组；不能添加卡组时为空。
  final VoidCallback? onPickStarter;

  @override
  ConsumerState<CommunityCatalogScreen> createState() => _CommunityCatalogState();
}

class _CommunityCatalogState extends ConsumerState<CommunityCatalogScreen> {
  static const _log = Logger('community');
  static const _searchDelay = Duration(milliseconds: 300);
  static const _filteredPageBudget = 4;
  final _tagFrequency = <String, int>{};
  final _difficulties = {'introductory', 'intermediate', 'advanced'};
  final _search = TextEditingController();
  final _filterScroll = ScrollController();
  final _filterArea = GlobalKey();
  final _resultsScroll = ScrollController();
  Cancelable? _debounce;
  bool _resumeDebounce = false;
  CancelToken? _request;
  String _effectiveQuery = '';
  String _localQuery = '';
  CatalogSearch? _term;
  bool _invalid = false;
  String? _language, _tag, _difficulty;

  /// 默认先看很多人在学的卡组；旧服务端没有顺序可选。
  CatalogSort _sort = CatalogSort.popular;
  bool get _sortable => !_guest && ref.read(sessionProvider)?.serverInfo.supportsCatalogSort == true;
  List<PublicDeckSummary> _items = [];
  String? _cursor;
  Object? _error;
  bool _busy = false, _following = false;

  /// 正在后台加入或更新的卡组；其他卡组仍可操作。
  final _saving = <String>{};
  Future<void> _saves = Future.value();

  /// 多选加入后没有加入的卡组和原因，直接写在卡组上。
  Map<String, String> _problems = {};

  /// 多选栏里的说明；底部提示会盖住「加入」按钮，所以写在按钮上方。
  String? _pickNote;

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
      _removed.clear();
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
                PublicCatalogQuery(tag: tag, difficulty: difficulty, sort: _sortable ? _sort : null, cursor: cursor),
                cancelToken: request,
              )
            : await repo.search(term.query, tag: tag, difficulty: difficulty, cursor: cursor, cancelToken: request);
        if (!mounted || _request != request) return;
        if (cursor != null && cursor == page.nextCursor) throw const FormatException('Repeated catalog cursor');
        if (term != null && page.items.any((deck) => deck.searchMatch == null)) {
          throw const _ConceptSearchUnavailable();
        }
        setState(() {
          _items.addAll(page.items.where(_kept));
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

  /// 目录内容变化后原地换新：读取到原来的长度再一次替换，保留滚动位置和筛选。
  Future<void> _refresh() async {
    if (_items.isEmpty || _error != null) return _load();
    if (!_allowed || (_conceptSearch && (_debounce != null || _resumeDebounce || _invalid))) return;
    final term = _conceptSearch ? _term : null;
    _removed.clear();
    _cancelRequest();
    final request = _request = CancelToken();
    final repo = ref.read(communityRepositoryProvider);
    final fresh = <PublicDeckSummary>[];
    String? cursor;
    try {
      do {
        final page = term == null
            ? await repo.catalog(
                PublicCatalogQuery(tag: _tag, difficulty: _difficulty, sort: _sortable ? _sort : null, cursor: cursor),
                cancelToken: request,
              )
            : await repo.search(term.query, tag: _tag, difficulty: _difficulty, cursor: cursor, cancelToken: request);
        if (!mounted || _request != request) return;
        if (cursor != null && cursor == page.nextCursor) throw const FormatException('Repeated catalog cursor');
        fresh.addAll(page.items);
        cursor = page.nextCursor;
      } while (cursor != null && fresh.length < _items.length);
      setState(() {
        _items = [...fresh.where(_kept)];
        _cursor = cursor;
      });
    } catch (error, stack) {
      // 已显示的内容仍可使用，下次变化或手动筛选时再更新。
      if (_request == request) _log.warning('Failed to refresh the community list in place', error, stack);
    } finally {
      if (mounted && _request == request) setState(() => _request = null);
    }
  }

  /// 读取期间隐藏的卡组和作者；较早的响应里可能还有它们。
  final _removed = <CommunityRemoval>[];

  bool _kept(PublicDeckSummary deck) => !_removed.any(
    (removal) => deck.publicDeckId == removal.publicDeckId || deck.author.publicAuthorId == removal.publicAuthorId,
  );

  void _remove(CommunityRemoval removal) {
    _removed.add(removal);
    setState(() => _items = [..._items.where(_kept)]);
  }

  /// 只更新这一个卡组：按钮立即显示结果，保存依次在后台进行，失败时恢复并说明原因。
  void _join(PublicDeckSummary deck, {required bool update, String? updateDeckId}) {
    if (!ref.read(communityVisibleProvider) || !_saving.add(deck.publicDeckId)) return;
    setState(() => _problems = {..._problems}..remove(deck.publicDeckId));
    final host = _host;
    _saves = _saves.then((_) async {
      if (host.mounted) await _save(host, deck, update: update, updateDeckId: updateDeckId);
    });
  }

  /// 已经显示「已加入」的操作不随页面关闭而丢失，所以用导航器的 context 完成。
  BuildContext get _host => Navigator.of(context, rootNavigator: true).context;

  void _pick(PublicDeckSummary deck) {
    final picked = ref.read(catalogSelectionProvider) ?? const {};
    final full = !picked.containsKey(deck.publicDeckId) && picked.length >= communityBatchLimit;
    setState(() => _pickNote = full ? stringsOf(context).catalogSelectLimit(communityBatchLimit) : null);
    if (full) return;
    ref.read(catalogSelectionProvider.notifier).toggle(deck);
  }

  void _stopPicking() {
    setState(() => _pickNote = null);
    ref.read(catalogSelectionProvider.notifier).clear();
  }

  void _addPicked() {
    final picked = [...?ref.read(catalogSelectionProvider)?.values];
    if (picked.isEmpty || _saving.isNotEmpty || !ref.read(communityVisibleProvider)) return;
    setState(() {
      _problems = {};
      _pickNote = null;
      _saving.addAll(picked.map((deck) => deck.publicDeckId));
    });
    final host = _host;
    final selection = ref.read(catalogSelectionProvider.notifier);
    _saves = _saves.then((_) async {
      if (host.mounted) await _savePicked(host, selection, picked);
    });
  }

  Future<void> _savePicked(BuildContext host, CatalogSelection selection, List<PublicDeckSummary> picked) async {
    Map<String, String>? problems;
    try {
      problems = await addCommunityDecks(
        host,
        ref,
        [for (final deck in picked) CommunityFork(publicDeckId: deck.publicDeckId, publicVersion: deck.publicVersion)],
        onAdded: (id) {
          selection.remove(id);
          if (mounted) setState(() => _saving.remove(id));
        },
      );
    } catch (error) {
      if (host.mounted) communityToast(host, communityError(host, error));
    } finally {
      final note = problems == null || !host.mounted ? null : _batchNote(host, picked.length, problems.length);
      final failed = [
        for (final deck in picked)
          if (problems?.containsKey(deck.publicDeckId) ?? false) deck,
      ];
      if (failed.isNotEmpty) selection.keep(failed);
      if (!mounted) {
        // 页面已关闭，结果用提示告知。
        if (note != null && host.mounted) communityToast(host, note);
      } else {
        setState(() {
          _saving.removeAll(picked.map((deck) => deck.publicDeckId));
          _problems = problems ?? {};
          if (_problems.isNotEmpty) _pickNote = note;
        });
        // 没加入的，以及保存期间又选上的卡组都留在选择中，可以直接继续加入。
        if (note != null && _problems.isEmpty) {
          if (ref.read(catalogSelectionProvider)?.isNotEmpty ?? false) {
            setState(() => _pickNote = note);
          } else {
            selection.clear();
            ScaffoldMessenger.of(context).showMotionSnackBar(SnackBar(content: Text(note)), tone: MessageTone.success);
          }
        }
      }
    }
  }

  String _batchNote(BuildContext context, int picked, int failed) {
    final s = stringsOf(context);
    return failed == 0
        ? s.catalogBatchAdded(picked)
        : failed == picked
        ? s.catalogBatchNone
        : s.catalogBatchPartial(picked - failed, picked);
  }

  Future<void> _save(BuildContext host, PublicDeckSummary deck, {required bool update, String? updateDeckId}) async {
    try {
      final command = CommunityFork(publicDeckId: deck.publicDeckId, publicVersion: deck.publicVersion);
      if (update) {
        await offerCommunityVersion(
          host,
          ref,
          command: command,
          updateDeckId: updateDeckId,
          title: shortDeckTitle(host, deck.title),
        );
      } else {
        await addCommunityDeck(host, ref, command);
      }
    } catch (error) {
      if (host.mounted) communityToast(host, communityError(host, error));
    } finally {
      if (mounted) setState(() => _saving.remove(deck.publicDeckId));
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
      ref.listen(communityRemovalsProvider, (_, removal) {
        if (removal != null) _remove(removal);
      });
      ref.listen(communityRevisionProvider, (_, _) => unawaited(_refresh()));
    }
    final subs = _guest ? null : ref.watch(subscriptionsProvider);
    // 自己公开的卡组直接打开原来那一份学习，不再提示加入。
    final mine = _guest ? const <String, String>{} : ref.watch(ownSourceDecksProvider).value ?? const {};
    final receipts = _guest ? const <String, CommunityCopy>{} : ref.watch(communityCopiesProvider);
    final picked = _guest ? null : ref.watch(catalogSelectionProvider);
    if (picked == null) _pickNote = null;
    final followed = subs?.asData?.value ?? const <String, CommunitySubscriptionEntry>{};
    final browseFollowing = _following && _term == null && !_invalid;
    final source = browseFollowing ? [for (final e in followed.values) e.deck] : _items;
    final list = source
        .where((deck) => _matchesResult(deck) && (!_following || followed.containsKey(deck.publicDeckId)))
        .toList();
    final languages = {for (final deck in list) deck.language}.toList();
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
            label: PlainChips.label(context, label, selected: selected),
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

    String sortLabel(CatalogSort sort) => switch (sort) {
      CatalogSort.popular => s.catalogSortPopular,
      CatalogSort.newest => s.catalogSortNewest,
    };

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
                  // 合并成一项，读屏才会随名称说出哪一页已选中。
                  child: MergeSemantics(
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
                            side: WidgetStatePropertyAll(Paper.edgeSide(context)),
                            textStyle: WidgetStatePropertyAll(written(18)),
                            // 选中的一格反白，不靠红色。
                            backgroundColor: WidgetStatePropertyAll(
                              _following == following ? colors.inverseSurface : Colors.transparent,
                            ),
                            foregroundColor: WidgetStatePropertyAll(
                              _following == following ? colors.onInverseSurface : colors.onSurface,
                            ),
                          ),
                          onPressed: () => selectTab(following),
                          // 大字号时缩小而不折断。
                          child: FittedBox(fit: BoxFit.scaleDown, child: Text(label)),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      const SizedBox(height: ReadingLayout.gap),
      SearchField(controller: _search, label: s.catalogSearch, onSubmitted: (_) => _submitSearch()),
      const SizedBox(height: 8),
      Scrollbar(
        controller: _filterScroll,
        interactive: false,
        thickness: 3,
        child: SingleChildScrollView(
          key: const ValueKey('catalog-filters'),
          controller: _filterScroll,
          scrollDirection: Axis.horizontal,
          primary: false,
          child: PlainChips(
            child: Row(
              spacing: 8,
              children: [
                if (_sortable && !_following && search == null)
                  ActionChip(
                    key: const ValueKey('catalog-sort'),
                    tooltip: s.catalogSort,
                    materialTapTargetSize: MaterialTapTargetSize.padded,
                    avatar: const Icon(Icons.sort),
                    label: Text(sortLabel(_sort)),
                    onPressed: () async {
                      final chosen = await showChoiceSheet(
                        context,
                        title: s.catalogSort,
                        selected: _sort,
                        options: [for (final value in CatalogSort.values) SheetOption(value, sortLabel(value))],
                      );
                      if (chosen != null && mounted && chosen.value != _sort) _changeFilter(() => _sort = chosen.value);
                    },
                  ),
                if (_language case final language?) languageChip(language),
                if (_tag case final tag?) tagChip(tag),
                if (_difficulty case final difficulty?)
                  filterChip(
                    difficultyLabel(difficulty),
                    selected: true,
                    action: () => _changeFilter(() => _difficulty = null),
                  ),
                if (_search.text.isNotEmpty || _guest)
                  ActionChip(
                    tooltip: s.catalogDifficulty,
                    materialTapTargetSize: MaterialTapTargetSize.padded,
                    avatar: const Icon(Icons.expand_more),
                    label: Text(s.catalogDifficulty),
                    onPressed: () async {
                      final chosen = await showChoiceSheet<String?>(
                        context,
                        title: s.catalogDifficulty,
                        selected: _difficulty,
                        options: [
                          SheetOption(null, s.catalogAllDifficulties),
                          for (final value in _difficulties) SheetOption(value, difficultyLabel(value)),
                        ],
                      );
                      if (chosen != null && mounted) _changeFilter(() => _difficulty = chosen.value);
                    },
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
          position: languages.indexOf(deck.language),
          last: identical(deck, list.last),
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
          final found = lookup?.value;
          final confirmed = found == null ? null : (deckId: found.deckId, version: found.publicVersion);
          // 刚加入时先用本机回执，服务端确认前后按钮都不变。
          final pendingCopy = lookup?.isLoading == true || lookup?.hasError == true ? receipt : null;
          final copy = !canLookup
              ? cachedCopy
              : (pendingCopy?.version ?? 0) > (confirmed?.version ?? 0)
              ? pendingCopy
              : confirmed;
          final update = copy != null
              ? latest.publicVersion > copy.version
              : !canLookup && subscription?.hasNewVersion == true;
          final resume = widget.onContinue;
          final canContinue = copy != null && !update && resume != null;
          final failed = lookup?.hasError == true && copy == null;
          final saving = _saving.contains(id);
          // 没有「继续学习」入口的目录在保存后也停在已加入，不再显示可重复加入。
          final added = !update && !canContinue && (saving || copy != null);
          final own = mine[id];
          final canPick = own == null && copy == null && !update && !saving && !failed && lookup?.isLoading != true;
          return _CatalogDeckCard(
            position: languages.indexOf(deck.language),
            last: identical(deck, list.last),
            deck: deck,
            actionName: uniqueName,
            search: search,
            problem: _problems[id],
            picking: picked != null && (canPick || (saving && picked.containsKey(id))),
            picked: picked?.containsKey(id) ?? false,
            onPick: picked == null || !canPick ? null : () => _pick(latest),
            onLongPress: picked != null || !canPick
                ? null
                : () => ref.read(catalogSelectionProvider.notifier).start(latest),
            onPreview: () => openCommunityDetail(context, id, observedCopy: cachedCopy, search: search),
            added: added && own == null,
            primaryLabel: own != null && resume != null
                ? s.catalogOwn
                : added
                ? s.catalogAdded
                : failed
                ? s.retry
                : (update ? s.catalogUpdate : (canContinue ? s.catalogContinue : s.catalogJoin)),
            onPrimary: own != null && resume != null
                ? (picked != null ? null : () => resume(own))
                : picked != null ||
                      saving ||
                      added ||
                      (lookup?.isLoading == true && lookup?.hasValue != true && copy == null)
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
    // 列表已有内容时，进度和错误放在末尾，不把正在看的卡组推走。
    final keepsPlace = list.isNotEmpty && _debounce == null && !_resumeDebounce;
    // 还没有关注任何卡组时，指给他去哪里找。
    final noFollows = _following && followed.isEmpty && search == null && _localQuery.isEmpty;
    final message = status == null
        ? null
        : error != null
        ? Notice(
            key: const ValueKey('catalog-error'),
            message: status,
            tone: NoticeTone.error,
            action: error is _ConceptSearchUnavailable ? null : s.retry,
            onAction: _error == null ? () => ref.invalidate(subscriptionsProvider) : () => _load(more: canLoadMore),
          )
        : Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Column(
              spacing: 16,
              children: [
                StatusBadge(noFollows ? Icons.bookmark_outline : Icons.search),
                Semantics(
                  liveRegion: true,
                  child: Text(status, style: ReadingLayout.description, textAlign: TextAlign.center),
                ),
                if (status == s.communityEmpty && widget.onPickStarter != null)
                  FilledButton.tonal(onPressed: widget.onPickStarter, child: Text(s.contentStarter)),
                if (noFollows) FilledButton.tonal(onPressed: () => selectTab(false), child: Text(s.communityFindDecks)),
              ],
            ),
          );
    final results = SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      sliver: SliverList.list(
        children: [
          if (preparing && !keepsPlace)
            Semantics(
              liveRegion: true,
              label: s.loading,
              excludeSemantics: true,
              child: reduceMotionOf(context) ? Text(s.loading) : const LinearProgressIndicator(minHeight: 3),
            ),
          if (!keepsPlace) ?message,
          for (final deck in list) deckCard(deck),
          if (keepsPlace) ?message,
          if (canLoadMore && error == null)
            TextButton(
              style: ReadingLayout.buttonStyle,
              onPressed: preparing ? null : () => _load(more: true),
              child: Text(preparing ? s.loading : s.communityMore),
            ),
        ],
      ),
    );

    final selection = ref.read(catalogSelectionProvider.notifier);
    final scaffold = Scaffold(
      backgroundColor: Paper.desk(context),
      appBar: ReadingLayout.appBar(
        context,
        title: picked == null ? s.communityTitle : s.catalogSelected(picked.length),
        automaticallyImplyLeading: !widget.embedded,
        leading: picked == null
            ? null
            : IconButton(tooltip: s.cancelAction, onPressed: _stopPicking, icon: const Icon(Icons.close)),
        actions: [
          if (!_guest && picked == null && (list.isNotEmpty || widget.onBrowse != null))
            IconButton(
              key: const ValueKey('community-menu'),
              tooltip: s.cardMore,
              onPressed: () => showActionSheet(
                context,
                title: s.communityTitle,
                actions: [
                  if (list.isNotEmpty) SheetAction(s.catalogSelect, selection.start, icon: Icons.checklist),
                  if (widget.onBrowse case final browse?)
                    SheetAction(s.communitySwipe, browse, icon: Icons.swipe_vertical_outlined),
                ],
              ),
              icon: const Icon(Icons.more_horiz),
            ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: ReadingLayout.maxWidth),
            child: LayoutBuilder(
              builder: (context, constraints) {
                // 键盘或横屏压缩可用高度时，筛选区与列表一起滚动。
                // 换位置时保留同一个搜索框，否则键盘一弹出就失去焦点、又立刻收起。
                final pinFilters = constraints.maxHeight >= 420;
                const inset = EdgeInsets.symmetric(horizontal: ReadingLayout.faceInset);
                final filterArea = Column(
                  key: _filterArea,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: filters,
                );
                final resultsView = CustomScrollView(
                  key: const PageStorageKey('community-catalog-list'),
                  controller: _resultsScroll,
                  slivers: [
                    if (!pinFilters)
                      SliverPadding(
                        padding: inset,
                        sliver: SliverToBoxAdapter(child: filterArea),
                      ),
                    results,
                  ],
                );
                if (!pinFilters) return resultsView;
                return Column(
                  children: [
                    Padding(padding: inset, child: filterArea),
                    Expanded(child: resultsView),
                  ],
                );
              },
            ),
          ),
        ),
      ),
      bottomNavigationBar: picked == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 8,
                  children: [
                    if (_pickNote case final note?) Semantics(liveRegion: true, child: Text(note)),
                    FilledButton(
                      key: const ValueKey('catalog-add-selected'),
                      style: ReadingLayout.buttonStyle,
                      onPressed: picked.isEmpty || _saving.isNotEmpty ? null : _addPicked,
                      child: Text(
                        _saving.isNotEmpty ? s.catalogAdding : s.catalogAddSelected(picked.length),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
    // 作为单独页面打开时，返回先退出选择。学习首页内由首页处理返回。
    return widget.embedded || _guest
        ? scaffold
        : PopScope<void>(
            canPop: picked == null,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop) _stopPicking();
            },
            child: scaffold,
          );
  }
}

class _CatalogDeckCard extends StatelessWidget {
  const _CatalogDeckCard({
    required this.deck,
    required this.actionName,
    required this.position,
    required this.last,
    this.primaryLabel,
    this.added = false,
    this.onPrimary,
    this.search,
    this.problem,
    this.picking = false,
    this.picked = false,
    this.onPick,
    this.onLongPress,
    required this.onPreview,
  });

  /// 同一种语言的标签在同一个位置。
  final int position;
  final bool last;

  /// 没能加入的原因。
  final String? problem;

  /// 多选时用勾选框代替按钮；点按整张卡片也会勾选。
  final bool picking;
  final bool picked;
  final VoidCallback? onPick;
  final VoidCallback? onLongPress;
  final PublicDeckSummary deck;
  final String actionName;
  final String? primaryLabel;

  /// 正在保存的加入操作：先显示已加入，失败时恢复。
  final bool added;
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
    final learners = deck.addedByCount > 0 ? s.catalogLearners(deck.addedByCount) : null;
    final search = this.search;
    final evidence = search == null ? null : deck.searchMatch;
    final evidenceLabel = evidence == null
        ? previewLabel
        : [previewLabel, search!.summary(context, evidence), ...search.snippets(context, evidence)].join('. ');
    final onTap = picking ? onPick : onPreview;
    final metaStyle = theme.textTheme.bodySmall!.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final metadata = Text([count, deck.author.pseudonym, ?learners].join(' · '), style: metaStyle);
    return BoxCard(
      key: ValueKey('catalog-deck-${deck.publicDeckId}'),
      tab: language,
      position: position,
      last: last,
      selected: picked,
      builder: (context, onPressed) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            label: picking ? s.catalogDeckAction(s.catalogPick, actionName) : evidenceLabel,
            checked: picking ? picked : null,
            hint: [?summary, count, language, deck.author.pseudonym, ?learners].join(' · '),
            button: !picking,
            excludeSemantics: true,
            onTap: onTap,
            onLongPress: onLongPress,
            child: InkWell(
              onTap: onTap,
              onLongPress: onLongPress,
              onHighlightChanged: onPressed,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: ReadingLayout.touchTarget),
                child: Padding(
                  padding: EdgeInsetsDirectional.fromSTEB(16, 6, 16, primaryLabel == null ? 10 : 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(title, style: theme.textTheme.titleMedium),
                      const SizedBox(height: 4),
                      const HeadLine(),
                      const SizedBox(height: 6),
                      if (summary != null)
                        Text(
                          summary,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurface),
                        ),
                      if (primaryLabel == null) metadata,
                      if (evidence != null) CatalogEvidence(search: search!, evidence: evidence),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (primaryLabel case final label?) ...[
            Padding(
              // 与上面的点按区隔开，免得想预览时点到「加入学习」。
              padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 6, 2),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final details = ExcludeSemantics(child: metadata);
                  final button = _CatalogFocusTarget(
                    onActivate: onPrimary,
                    child: TextButton.icon(
                      style: ReadingLayout.compactButtonStyle.copyWith(
                        padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 10, vertical: 6)),
                      ),
                      onPressed: onPrimary,
                      icon: added ? const Icon(Icons.check, size: 18) : null,
                      label: Text(
                        label,
                        textAlign: TextAlign.center,
                        semanticsLabel: s.catalogDeckAction(label, actionName),
                      ),
                    ),
                  );
                  // 勾选框占用按钮原来的位置，进出多选时卡片高度和列表位置不变。
                  // 勾选状态由整张卡片播报，勾选框只供点按。
                  final action = !picking
                      ? button
                      : Stack(
                          alignment: AlignmentDirectional.centerEnd,
                          children: [
                            Visibility.maintain(visible: false, child: button),
                            ExcludeSemantics(
                              child: ExcludeFocus(
                                child: Checkbox(value: picked, onChanged: onPick == null ? null : (_) => onPick!()),
                              ),
                            ),
                          ],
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
          if (problem case final problem?)
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(12, 0, 12, 8),
              child: Semantics(
                liveRegion: true,
                child: Text(problem, style: theme.textTheme.bodySmall!.copyWith(color: theme.colorScheme.error)),
              ),
            ),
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
        borderRadius: BorderRadius.circular(ReadingLayout.fieldRadius),
        border: _highlight ? Border.all(color: Theme.of(context).colorScheme.primary, width: 2) : null,
      ),
      child: widget.child,
    ),
  );
}

class _ConceptSearchUnavailable implements Exception {
  const _ConceptSearchUnavailable();
}
