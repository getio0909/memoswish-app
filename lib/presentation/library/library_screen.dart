/// 全部卡片、收藏和复习历史；路由退役即丢弃私有展示。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/domain.dart';
import '../../domain/ports/learning_store.dart';
import '../accessibility/motion.dart';
import '../accessibility/study_actions.dart';
import '../feed/reader_screen.dart';
import '../l10n/app_localizations.dart';
import '../l10n/localization.dart';
import '../layout/empty_state.dart';
import '../layout/form_page.dart';
import '../layout/notice.dart';
import '../layout/plain_chips.dart';
import '../layout/reading_layout.dart';
import '../layout/search_field.dart';
import '../layout/section_card.dart';
import '../layout/setting_row.dart';
import '../providers.dart';

class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key, this.onReaderOpened, this.onOpenContent});
  final VoidCallback Function()? onReaderOpened;

  /// 修改卡片或打开卡组；从那里去学习时返回 true。
  final Future<bool> Function({LearnCard? card, String? deckId})? onOpenContent;
  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

enum _Tab { all, saved, history }

/// 看完全文以后接着做什么。
enum _ReaderNext { edit, deck }

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  final _search = TextEditingController();
  late final SessionResources _resources;
  int _generation = 0;
  bool _retired = false, _busy = false;
  _Tab _tab = _Tab.all;
  Timer? _typing;
  String? _cursor, _next;
  Object? _error;
  List<LibraryEntry> _cards = [];
  List<ReviewHistoryEntry> _history = [];
  @override
  void initState() {
    super.initState();
    _resources = ref.read(sessionResourcesProvider);
    _resources.register(_retire);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  Future<void> _retire() async {
    ++_generation;
    if (mounted) {
      FocusScope.of(context).unfocus();
      setState(() {
        _retired = true;
        _cards = [];
        _history = [];
      });
    }
  }

  @override
  void dispose() {
    _typing?.cancel();
    _resources.unregister(_retire);
    _search.dispose();
    super.dispose();
  }

  /// 边写边找；停下来再发请求。
  void _searchChanged(String _) {
    _typing?.cancel();
    // 旧搜索的翻页位置对新文字无效，正在路上的结果也作废。
    _generation++;
    setState(() {
      _busy = true;
      _error = null;
      _next = null;
    });
    _typing = Timer(const Duration(milliseconds: 300), _load);
  }

  void _show(_Tab tab) {
    if (tab == _tab) return;
    setState(() {
      _tab = tab;
      _next = null;
      _cards = [];
      _history = [];
    });
    unawaited(_load());
  }

  /// 换标签或改搜索时，新的请求取代旧的；翻页则等当前请求结束。
  Future<void> _load({bool next = false}) async {
    _typing?.cancel();
    if (_retired || (next && _busy)) return;
    if (ref.read(sessionProvider)?.serverInfo.supportsLibrary != true) return;
    final generation = ++_generation;
    setState(() {
      _busy = true;
      _error = null;
      if (!next) {
        _cursor = null;
      } else {
        _cursor = _next;
      }
    });
    try {
      final repo = ref.read(libraryRepositoryProvider);
      if (_tab != _Tab.history) {
        final page = await repo.library(
          LibraryQuery(query: _search.text, starred: _tab == _Tab.saved ? true : null, cursor: _cursor),
        );
        if (!mounted || _retired || generation != _generation) return;
        setState(() {
          _cards = next ? [..._cards, ...page.items] : page.items;
          _next = page.nextCursor;
        });
        unawaited(_syncFavorites(page.items));
      } else {
        final page = await repo.history(LibraryQuery(cursor: _cursor));
        if (!mounted || _retired || generation != _generation) return;
        setState(() {
          _history = next ? [..._history, ...page.items] : page.items;
          _next = page.nextCursor;
        });
      }
    } catch (e) {
      if (mounted && !_retired && generation == _generation) setState(() => _error = e);
    } finally {
      if (mounted && !_retired && generation == _generation) setState(() => _busy = false);
    }
  }

  /// 逐张写入本机要花一两秒，卡片先显示出来，收藏状态随后对上。
  Future<void> _syncFavorites(List<LibraryEntry> entries) async {
    final store = ref.read(feedbackQueueStoreProvider);
    for (final entry in entries) {
      // 翻页后前几页还在，接着对；换了搜索或标签，不在清单里的就不用写了。
      if (!_cards.contains(entry)) continue;
      var value = entry.favorite;
      if (store case final FavoriteStore favorites) {
        try {
          await favorites.cacheFavorite(value);
          value = await favorites.favorite(entry.card.id) ?? value;
        } catch (_) {
          // 本机写不进去时显示服务器的状态。
        }
      }
      if (!mounted || _retired) return;
      if (_cards.contains(entry)) ref.read(favoriteStatesProvider.notifier).put(value);
    }
  }

  Future<void> _favorite(LibraryEntry entry) async {
    final c = ref.read(libraryCoordinatorProvider);
    if (c == null || _retired) return;
    final value = ref.read(favoriteStatesProvider)[entry.card.id] ?? entry.favorite;
    try {
      final state = await c.set(entry.card.id, !value.starred);
      if (!mounted || _retired) return;
      ref.read(favoriteStatesProvider.notifier).put(state);
      final result = await ref.read(feedbackUploaderProvider).flush(force: true);
      if (result.error != null) throw result.error!;
    } catch (_) {
      if (mounted && !_retired) {
        ScaffoldMessenger.of(context)
            .showMotionSnackBar(SnackBar(content: LocalizedText((s) => s.librarySaveError)), tone: MessageTone.error);
      }
    }
  }

  String? _controlText(LearnerCardControl? control) {
    final s = stringsOf(context);
    if (control?.suspended == true) return s.hiddenSuspended;
    if (control?.buriedUntil?.isAfter(ref.read(clockProvider).nowUtc()) == true) return s.hiddenBuried;
    return null;
  }

  bool get _canOpenContent {
    final session = ref.read(sessionProvider);
    return session != null && session.mode != ConnectionMode.demo && (session.serverInfo.contentLifecycle ?? false);
  }

  /// 先看全文；从那里可以接着修改卡片或打开它的卡组。
  Future<void> _read(LearnCard card) async {
    final openContent = widget.onOpenContent;
    final closeReader = widget.onReaderOpened?.call();
    final _ReaderNext? next;
    try {
      next = await Navigator.of(context).push(
        motionPageRoute<_ReaderNext>(
          context,
          builder: (reader) => ReaderScreen(
            card: card,
            actions: [
              if (openContent != null && _canOpenContent) ...[
                IconButton(
                  key: const ValueKey('reader-edit'),
                  tooltip: stringsOf(reader).contentEditCard,
                  onPressed: () => Navigator.pop(reader, _ReaderNext.edit),
                  icon: const Icon(Icons.edit_outlined),
                ),
                IconButton(
                  key: const ValueKey('reader-deck'),
                  tooltip: stringsOf(reader).contentOpenDeck,
                  onPressed: () => Navigator.pop(reader, _ReaderNext.deck),
                  icon: const Icon(Icons.style_outlined),
                ),
              ],
            ],
          ),
        ),
      );
    } finally {
      closeReader?.call();
    }
    if (next == null || openContent == null || !mounted || _retired) return;
    final studying = await (next == _ReaderNext.edit ? openContent(card: card) : openContent(deckId: card.deckId));
    if (!mounted || _retired) return;
    if (studying) return Navigator.of(context).popUntil((route) => route.isFirst);
    await (next == _ReaderNext.deck ? _load() : _refresh(card.id));
  }

  /// 改过一张卡片后只换掉它，已经翻开的清单留在原处。
  Future<void> _refresh(String cardId) async {
    final generation = _generation;
    try {
      final latest = (await ref.read(libraryRepositoryProvider).library(LibraryQuery(cardId: cardId)))
          .items
          .firstOrNull;
      if (!mounted || _retired || generation != _generation) return;
      setState(() {
        _cards = [
          for (final entry in _cards)
            if (entry.card.id != cardId) entry else ?latest,
        ];
      });
    } catch (_) {
      // 读不到时保留原来的显示，下次进入再读取。
    }
  }

  /// 复习记录只有标题，打开前先读取卡片。
  Future<void> _readFromHistory(String cardId) async {
    if (_busy) return;
    final generation = ++_generation;
    setState(() {
      _busy = true;
      _error = null;
    });
    LearnCard? card;
    try {
      card = (await ref.read(libraryRepositoryProvider).library(LibraryQuery(cardId: cardId))).items.firstOrNull?.card;
    } catch (error) {
      if (mounted && !_retired && generation == _generation) setState(() => _error = error);
    } finally {
      if (mounted && !_retired && generation == _generation) setState(() => _busy = false);
    }
    if (card != null && mounted && !_retired && generation == _generation) await _read(card);
  }

  @override
  Widget build(BuildContext context) {
    if (_retired) return const Scaffold();
    final s = stringsOf(context);
    if (ref.watch(sessionProvider)?.serverInfo.supportsLibrary != true) {
      return FormPage(
        title: s.libraryTitle,
        children: [Notice(message: s.libraryUnsupported)],
      );
    }
    final favorites = ref.watch(favoriteStatesProvider);
    final empty = _tab == _Tab.history ? _history.isEmpty : _cards.isEmpty;
    return FormPage(
      title: s.libraryTitle,
      busy: _busy,
      children: [
        PlainChips(
          child: Wrap(
            spacing: ReadingLayout.gap,
            runSpacing: ReadingLayout.gap,
            children: [
              for (final (tab, label) in [
                (_Tab.all, s.libraryAll),
                (_Tab.saved, s.starredLibraryTitle),
                (_Tab.history, s.reviewHistory),
              ])
                ChoiceChip(
                  label: PlainChips.label(context, label, selected: _tab == tab),
                  selected: _tab == tab,
                  onSelected: (_) => _show(tab),
                ),
            ],
          ),
        ),
        if (_tab != _Tab.history)
          SearchField(
            controller: _search,
            label: s.librarySearch,
            onChanged: _searchChanged,
            onSubmitted: (_) => _load(),
          ),
        if (_error != null)
          Notice(
            message: s.librarySyncError,
            tone: NoticeTone.error,
            action: s.retry,
            onAction: () => _load(next: _cursor != null),
          )
        else if (empty && !_busy)
          EmptyState(
            icon: Icons.style_outlined,
            message: switch (_tab) {
              _Tab.history => s.libraryHistoryEmpty,
              _ when _search.text.trim().isNotEmpty => s.libraryNoMatch,
              _Tab.saved => s.librarySavedEmpty,
              _Tab.all => s.libraryEmpty,
            },
          ),
        if (_cards.isNotEmpty)
          SectionCard.rows(
            children: [
              for (final entry in _cards)
                SettingRow(
                  key: ValueKey(('library-card', entry.card.id)),
                  title: entry.card.front.title.isEmpty ? entry.card.front.primaryText : entry.card.front.title,
                  handwritten: true,
                  hint: _join([
                    if (entry.card.back.title.isNotEmpty) entry.card.back.title else entry.card.back.primaryText,
                    ?_controlText(entry.control),
                  ]),
                  hintLines: 2,
                  trailing: _saveButton(s, entry, (favorites[entry.card.id] ?? entry.favorite).starred),
                  onTap: () => _read(entry.card),
                ),
            ],
          ),
        if (_history.isNotEmpty)
          SectionCard.rows(
            children: [
              for (final item in _history)
                SettingRow(
                  title: item.cardTitle ?? s.archivedCard,
                  handwritten: true,
                  hint: _join([
                    s.reviewDisposition(item.disposition),
                    localizedDateTime(context, item.receivedAt),
                    if (item.archived && item.cardTitle != null) s.archivedCard,
                    ?_controlText(item.control),
                  ]),
                  onTap: item.archived ? null : () => _readFromHistory(item.cardId),
                ),
            ],
          ),
        if (_next != null && _error == null)
          Center(
            child: TextButton(onPressed: _busy ? null : () => _load(next: true), child: Text(s.libraryNext)),
          ),
      ],
    );
  }

  Widget _saveButton(AppLocalizations s, LibraryEntry entry, bool saved) => StudyActionButton(
    label: saved ? s.unfavorite : s.favorite,
    selected: saved,
    onPressed: () => _favorite(entry),
    icon: saved ? Icons.favorite : Icons.favorite_border,
  );
}

String? _join(List<String> parts) {
  final text = parts.where((part) => part.isNotEmpty).join(' · ');
  return text.isEmpty ? null : text;
}
