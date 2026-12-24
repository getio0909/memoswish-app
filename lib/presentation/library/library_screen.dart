/// 有界资料库、服务器历史及本机投递状态，路由退役即丢弃私有展示。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/domain.dart';
import '../../domain/ports/learning_store.dart';
import '../accessibility/motion.dart';
import '../accessibility/study_actions.dart';
import '../feed/reader_screen.dart';
import '../l10n/localization.dart';
import '../layout/reading_layout.dart';
import '../layout/screen_list.dart';
import '../providers.dart';

class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key, this.onReaderOpened});
  final VoidCallback Function()? onReaderOpened;
  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  final _search = TextEditingController();
  late final SessionResources _resources;
  int _generation = 0;
  bool _retired = false, _busy = false;
  int _tab = 0;
  String? _cursor, _next;
  Object? _error;
  List<LibraryEntry> _cards = [];
  List<ReviewHistoryEntry> _history = [];
  List<DeliveryStatus> _delivery = [];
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
        _delivery = [];
      });
    }
  }

  @override
  void dispose() {
    _resources.unregister(_retire);
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({bool next = false}) async {
    if (_retired || _busy) return;
    if (_tab != 3 && ref.read(sessionProvider)?.serverInfo.supportsLibrary != true) return;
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
      if (_tab < 2) {
        final page = await repo.library(
          LibraryQuery(query: _search.text, starred: _tab == 1 ? true : null, cursor: _cursor),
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
      } else if (_tab == 2) {
        final page = await repo.history(LibraryQuery(cursor: _cursor));
        if (!mounted || _retired || generation != _generation) return;
        setState(() {
          _history = next ? [..._history, ...page.items] : page.items;
          _next = page.nextCursor;
        });
      } else {
        final store = ref.read(feedbackQueueStoreProvider);
        final rows = store is LearningOutbox ? await store.deliveryStatus() : <DeliveryStatus>[];
        if (!mounted || _retired || generation != _generation) return;
        setState(() {
          _delivery = rows;
          _next = null;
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
    } catch (e) {
      if (mounted && !_retired) setState(() => _error = e);
    }
  }

  String? _controlText(LearnerCardControl? control) {
    final s = stringsOf(context);
    if (control?.suspended == true) return s.hiddenSuspended;
    if (control?.buriedUntil?.isAfter(ref.read(clockProvider).nowUtc()) == true) return s.hiddenBuried;
    return null;
  }

  @override
  Widget build(BuildContext context) {
    if (_retired) return const Scaffold();
    final s = stringsOf(context);
    final favorites = ref.watch(favoriteStatesProvider);
    final supported = ref.watch(sessionProvider)?.serverInfo.supportsLibrary == true;
    return Scaffold(
      appBar: ReadingLayout.appBar(context, title: s.libraryTitle),
      body: !supported && _tab != 3
          ? Center(
              child: ScreenList(
                children: [
                  Text(s.libraryUnsupported),
                  TextButton(
                    onPressed: () {
                      setState(() => _tab = 3);
                      _load();
                    },
                    child: Text(s.deliveryHistory),
                  ),
                ],
              ),
            )
          : SafeArea(
              child: ScreenList(
                children: [
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final pair in [
                        (0, s.libraryTitle),
                        (1, s.starredLibraryTitle),
                        (2, s.reviewHistory),
                        (3, s.deliveryHistory),
                      ])
                        ChoiceChip(
                          label: Text(pair.$2),
                          selected: _tab == pair.$1,
                          onSelected: _busy || (!supported && pair.$1 != 3)
                              ? null
                              : (_) {
                                  setState(() {
                                    _tab = pair.$1;
                                    _next = null;
                                    _cards = [];
                                    _history = [];
                                    _delivery = [];
                                  });
                                  _load();
                                },
                        ),
                    ],
                  ),
                  if (_tab < 2)
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: TextField(
                        controller: _search,
                        enabled: !_busy,
                        onChanged: (_) => setState(() => _next = null),
                        decoration: InputDecoration(
                          labelText: s.librarySearch,
                          suffixIcon: IconButton(
                            tooltip: s.librarySearch,
                            onPressed: _busy ? null : _load,
                            icon: const Icon(Icons.search),
                          ),
                        ),
                        onSubmitted: (_) => _load(),
                      ),
                    ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(s.librarySyncError, semanticsLabel: s.librarySyncError),
                    ),
                  if (_busy) const LinearProgressIndicator(),
                  ...[
                    if (_tab < 2)
                      for (final entry in _cards)
                        Card(
                          child: ListTile(
                            title: Text(entry.card.front.title),
                            subtitle: Text([...entry.card.tags, ?_controlText(entry.control)].join(' · ')),
                            onTap: () {
                              final closeReader = widget.onReaderOpened?.call();
                              Navigator.of(context)
                                  .push(motionPageRoute<void>(context, builder: (_) => ReaderScreen(card: entry.card)))
                                  .whenComplete(() => closeReader?.call());
                            },
                            trailing: StudyActionButton(
                              label: (favorites[entry.card.id] ?? entry.favorite).starred ? s.unfavorite : s.favorite,
                              selected: (favorites[entry.card.id] ?? entry.favorite).starred,
                              onPressed: () => _favorite(entry),
                              icon: (favorites[entry.card.id] ?? entry.favorite).starred
                                  ? Icons.star
                                  : Icons.star_border,
                            ),
                          ),
                        ),
                    if (_tab == 2)
                      for (final item in _history)
                        ListTile(
                          title: Text(item.cardTitle ?? item.cardId),
                          subtitle: Text(
                            [
                              s.reviewDisposition(item.disposition),
                              localizedDateTime(context, item.receivedAt),
                              if (item.archived) s.archivedCard,
                              ?_controlText(item.control),
                            ].join(' · '),
                          ),
                        ),
                    if (_tab == 3)
                      for (final item in _delivery)
                        ListTile(
                          title: Text(
                            [
                              s.deliveryState(item.state),
                              if (item.disposition case final disposition?) s.reviewDisposition(disposition),
                            ].join(' · '),
                          ),
                          subtitle: Text(item.eventId),
                        ),
                    if (!_busy &&
                        (_tab < 2
                            ? _cards.isEmpty
                            : _tab == 2
                            ? _history.isEmpty
                            : _delivery.isEmpty))
                      Text(s.libraryEmpty),
                  ],
                  Wrap(
                    spacing: 12,
                    children: [
                      TextButton(onPressed: _busy ? null : _load, child: Text(s.retry)),
                      if (_next != null)
                        TextButton(onPressed: _busy ? null : () => _load(next: true), child: Text(s.libraryNext)),
                    ],
                  ),
                ],
              ),
            ),
    );
  }
}
