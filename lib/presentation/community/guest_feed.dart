import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/domain.dart';
import '../accessibility/motion.dart';
import '../brand_mark.dart';
import '../connect/connect_controller.dart';
import '../feed/widgets/feed_end_card.dart';
import '../feed/widgets/study_loading_card.dart';
import '../feed/widgets/tiktok_viewport.dart';
import '../l10n/localization.dart';
import '../layout/main_navigation.dart';
import '../layout/reading_layout.dart';
import '../layout/screen_list.dart';
import '../providers.dart';
import 'card_report_sheet.dart';
import 'catalog_screen.dart';
import 'community_common.dart';
import 'community_providers.dart';
import 'deck_preview_screen.dart';
import 'preview_card.dart';

typedef _Position = ({CommunityPreview preview, String? cursor, int index});

class GuestFeed extends ConsumerStatefulWidget {
  const GuestFeed({super.key, required this.onConnect});
  final VoidCallback onConnect;
  @override
  ConsumerState<GuestFeed> createState() => _GuestFeedState();
}

class _GuestFeedState extends ConsumerState<GuestFeed> {
  MainDestination _destination = MainDestination.community;
  final _pages = PageController();
  final _items = <_Position>[];
  int _base = 0, _current = 0, _generation = 0;
  int get _end => _base + _items.length;
  String? _next;
  Object? _error;
  bool _busy = false;
  String get _key => '.community.position.${ref.read(publicServerUrlProvider)}';

  @override
  void initState() {
    super.initState();
    unawaited(_restore());
  }

  Future<void> _restore() async {
    String? cursor;
    var index = 0;
    try {
      final raw = ref.read(sharedPreferencesProvider).getString(_key);
      if (raw != null) {
        final value = jsonDecode(raw) as Map<String, Object?>;
        cursor = value['cursor'] as String?;
        index = value['index'] as int;
      }
    } catch (_) {}
    await _load(cursor, index: index);
    if (mounted && cursor != null && _items.isEmpty && _error != null) await _load(null);
  }

  Future<void> _load(String? cursor, {int index = 0, bool refresh = false}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await ref.read(guestRepositoryProvider).anonymousFeed(cursor: cursor);
      if (!mounted) return;
      if (cursor != null && cursor == result.nextCursor) throw const FormatException('Repeated anonymous cursor');
      final initial = _items.isEmpty;
      final end = _end;
      setState(() {
        if (refresh && result.items.isNotEmpty) {
          _items.clear();
          _base = _current = 0;
          _generation++;
        }
        _items.addAll([for (final (i, p) in result.items.indexed) (preview: p, cursor: cursor, index: i)]);
        _next = result.nextCursor;
        if (initial && _items.isNotEmpty) _current = index.clamp(0, _items.length - 1);
        final remove = (_current - _base - 12).clamp(0, _items.length);
        if (remove > 0) {
          _items.removeRange(0, remove);
          _base += remove;
        }
      });
      if (!refresh && _current == end && _current < _end) _savePosition(_items[_current - _base]);
      if (initial && _items.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _current > 0 && _pages.hasClients) _pages.jumpToPage(_current - _base);
          if (mounted && _current - _base >= _items.length - 2 && _next != null) unawaited(_load(_next));
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _settle(int i, double velocity) {
    final local = i - _base;
    if (local < 0 || i > _end) return;
    if (_current != i) setState(() => _current = i);
    if (i < _end) _savePosition(_items[local]);
    if (local >= _items.length - 2 && _next != null) unawaited(_load(_next));
  }

  void _savePosition(_Position p) {
    unawaited(ref.read(sharedPreferencesProvider).setString(_key, jsonEncode({'cursor': p.cursor, 'index': p.index})));
  }

  void _connect([CommunityAction? action, CommunityPreview? p]) =>
      _connectFor(action, deckId: p?.publicDeckId, version: p?.publicVersion);

  void _connectFor(CommunityAction? action, {String? deckId, int? version, String? cardId}) {
    if (action == CommunityAction.reportCard && ref.read(guestCardReportsProvider).asData?.value != true) return;
    ref
        .read(pendingCommunityIntentProvider.notifier)
        .set(
          action == null
              ? null
              : (
                  server: ref.read(publicServerUrlProvider)!,
                  action: action,
                  deckId: deckId,
                  version: version,
                  cardId: cardId,
                ),
        );
    widget.onConnect();
    if (action != null) unawaited(ref.read(connectControllerProvider.notifier).discoverPublicServer());
  }

  void _connectCardReport(CommunityCardTarget target) => _connectFor(
    CommunityAction.reportCard,
    deckId: target.publicDeckId,
    version: target.publicVersion,
    cardId: target.cardId,
  );

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(guestRepositoryProvider);
    final canReportCards = ref.watch(guestCardReportsProvider).asData?.value == true;
    final s = stringsOf(context);
    final preview = Scaffold(
      appBar: AppBar(
        leadingWidth: 44,
        leading: const Center(child: BrandMark(size: 28)),
        titleSpacing: 4,
        title: Text(s.communityTitle, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: s.catalogSearch,
            style: ReadingLayout.buttonStyle,
            icon: const Icon(Icons.search),
            onPressed: () => Navigator.of(context).push(
              motionPageRoute<void>(
                context,
                builder: (_) => CommunityCatalogScreen.guest(
                  onGuestPreview: (context, deck, search) {
                    final snapshot = _items
                        .map((entry) => entry.preview)
                        .where(
                          (preview) =>
                              preview.publicDeckId == deck.publicDeckId && preview.publicVersion == deck.publicVersion,
                        )
                        .firstOrNull;
                    void closeCatalog() {
                      final route = ModalRoute.of(context);
                      if (route != null && route.isActive) route.navigator!.removeRoute(route);
                    }

                    return openCommunityDetail(
                      context,
                      deck.publicDeckId,
                      preview: snapshot,
                      search: search,
                      guestSummary: deck,
                      onGuestAction: (action) {
                        closeCatalog();
                        _connectFor(action, deckId: deck.publicDeckId, version: deck.publicVersion);
                      },
                      onGuestReport: (target) {
                        closeCatalog();
                        _connectCardReport(target);
                      },
                    );
                  },
                ),
              ),
            ),
          ),
          const SizedBox(width: ReadingLayout.gap),
          IconButton(
            tooltip: s.selectDemo,
            style: ReadingLayout.buttonStyle,
            onPressed: () => ref.read(connectControllerProvider.notifier).selectDemo(),
            icon: const Icon(Icons.play_circle_outline),
          ),
        ],
      ),
      body: _items.isEmpty
          ? Center(
              child: _busy
                  ? const StudyLoadingCard()
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error == null ? s.communityEmpty : communityError(context, _error!)),
                        TextButton(
                          onPressed: () => _load(_next),
                          child: Text(_error != null ? s.retry : (_next == null ? s.controlsReload : s.communityMore)),
                        ),
                      ],
                    ),
            )
          : TikTokViewport(
              controller: _pages,
              itemCount: _items.length + 1,
              contextGeneration: _generation,
              baseOffset: _base,
              currentIndex: _current,
              onSwipeStarted: () {},
              onSettled: _settle,
              findChildIndexCallback: (key) {
                if (key == const ValueKey('guest-end')) return _items.length;
                if (key case ValueKey<(int, int)>(value: (final generation, final logical))) {
                  if (generation == _generation && logical >= _base && logical < _end) return logical - _base;
                }
                return null;
              },
              itemBuilder: (ctx, i) {
                final logical = _base + i;
                final active = _destination == MainDestination.community && _current == logical;
                final previous = active && i > 0 ? () => _pages.jumpToPage(logical - 1 - _base) : null;
                if (logical == _end) {
                  return FeedEndCard(
                    key: const ValueKey('guest-end'),
                    loading: _busy,
                    hasMore: _next != null,
                    error: _error == null ? null : communityError(context, _error!),
                    onRefresh: active && !_busy ? () => _load(_next, refresh: _next == null) : null,
                    onPrevious: previous,
                  );
                }
                final p = _items[i].preview;
                final next = active ? () => _pages.jumpToPage(logical + 1 - _base) : null;
                return LayoutBuilder(
                  key: ValueKey((_generation, logical)),
                  builder: (_, bounds) => CommunityPreviewCard(
                    compact: bounds.maxHeight <= 300,
                    active: _current == logical,
                    tabSelected: _destination == MainDestination.community,
                    preview: p,
                    onPrevious: previous,
                    onNext: next,
                    canInteract: () => mounted && _destination == MainDestination.community && _current == logical,
                    onReportCard: canReportCards
                        ? (target) async {
                            if (await confirmGuestCardReport(ctx) && mounted) {
                              _connectCardReport(target);
                            }
                          }
                        : null,
                    onAction: (action) {
                      if (action == CommunityAction.detail) {
                        return openGuestCommunityDetail(
                          ctx,
                          p,
                          (action) => _connect(action, p),
                          onReport: _connectCardReport,
                        );
                      }
                      _connect(action, p);
                    },
                  ),
                );
              },
            ),
    );
    return PopScope<void>(
      canPop: _destination == MainDestination.community,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _destination != MainDestination.community) {
          setState(() => _destination = MainDestination.community);
        }
      },
      child: Scaffold(
        body: IndexedStack(
          index: _destination.index,
          children: [
            Scaffold(
              appBar: AppBar(title: Text(s.navStudy)),
              body: ScreenList(
                children: [
                  Text(s.navSignInStudy),
                  FilledButton(onPressed: _connect, child: Text(s.communitySignIn)),
                  TextButton(
                    onPressed: () => ref.read(connectControllerProvider.notifier).selectDemo(),
                    child: Text(s.selectDemo),
                  ),
                ],
              ),
            ),
            preview,
            Scaffold(
              appBar: AppBar(title: Text(s.navProfile)),
              body: ScreenList(
                children: [
                  ListTile(leading: const Icon(Icons.login), title: Text(s.communitySignIn), onTap: _connect),
                  ListTile(
                    leading: const Icon(Icons.publish),
                    title: Text(s.communityPublish),
                    onTap: () => _connect(CommunityAction.publish),
                  ),
                  ListTile(
                    leading: const Icon(Icons.hub_outlined),
                    title: Text(s.communityAgent),
                    onTap: () => _connect(CommunityAction.agent),
                  ),
                ],
              ),
            ),
          ],
        ),
        bottomNavigationBar: MainNavigation(
          selected: _destination,
          onSelected: (value) => setState(() => _destination = value),
        ),
      ),
    );
  }
}
