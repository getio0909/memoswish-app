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
import '../layout/reading_layout.dart';
import '../layout/search_field.dart';
import '../layout/section_card.dart';
import '../layout/setting_row.dart';
import '../providers.dart';

class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key, this.onReaderOpened});
  final VoidCallback Function()? onReaderOpened;
  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

enum _Tab { all, saved, history }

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
        final store = ref.read(feedbackQueueStoreProvider);
        for (final entry in page.items) {
          if (store is FavoriteStore) {
            await (store as FavoriteStore).cacheFavorite(entry.favorite);
          }
          if (!mounted || _retired || generation != _generation) return;
          final value = store is FavoriteStore
              ? await (store as FavoriteStore).favorite(entry.card.id)
              : entry.favorite;
          if (!mounted || _retired || generation != _generation) return;
          ref.read(favoriteStatesProvider.notifier).put(value ?? entry.favorite);
        }
        setState(() {
          _cards = next ? [..._cards, ...page.items] : page.items;
          _next = page.nextCursor;
        });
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

  void _read(LibraryEntry entry) {
    final closeReader = widget.onReaderOpened?.call();
    Navigator.of(context)
        .push(motionPageRoute<void>(context, builder: (_) => ReaderScreen(card: entry.card)))
        .whenComplete(() => closeReader?.call());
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
        Wrap(
          spacing: ReadingLayout.gap,
          runSpacing: ReadingLayout.gap,
          children: [
            for (final (tab, label) in [
              (_Tab.all, s.libraryAll),
              (_Tab.saved, s.starredLibraryTitle),
              (_Tab.history, s.reviewHistory),
            ])
              ChoiceChip(label: Text(label), selected: _tab == tab, onSelected: (_) => _show(tab)),
          ],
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
                  hint: _join([
                    if (entry.card.back.title.isNotEmpty) entry.card.back.title else entry.card.back.primaryText,
                    ?_controlText(entry.control),
                  ]),
                  hintLines: 2,
                  trailing: _saveButton(s, entry, (favorites[entry.card.id] ?? entry.favorite).starred),
                  onTap: () => _read(entry),
                ),
            ],
          ),
        if (_history.isNotEmpty)
          SectionCard.rows(
            children: [
              for (final item in _history)
                SettingRow(
                  title: item.cardTitle ?? s.archivedCard,
                  hint: _join([
                    s.reviewDisposition(item.disposition),
                    localizedDateTime(context, item.receivedAt),
                    if (item.archived && item.cardTitle != null) s.archivedCard,
                    ?_controlText(item.control),
                  ]),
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
