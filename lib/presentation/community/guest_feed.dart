import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/domain.dart';
import '../brand_mark.dart';
import '../connect/connect_controller.dart';
import '../feed/widgets/tiktok_viewport.dart';
import '../l10n/localization.dart';
import '../providers.dart';
import 'community_common.dart';
import 'community_providers.dart';
import 'preview_card.dart';

typedef _Position = ({CommunityPreview preview, String? cursor, int index});

class GuestFeed extends ConsumerStatefulWidget {
  const GuestFeed({super.key, required this.onConnect});
  final VoidCallback onConnect;
  @override
  ConsumerState<GuestFeed> createState() => _GuestFeedState();
}

class _GuestFeedState extends ConsumerState<GuestFeed> {
  final _pages = PageController();
  final _items = <_Position>[];
  int _base = 0, _current = 0;
  String? _next;
  Object? _error;
  bool _busy = false;
  String get _key =>
      '${ref.read(editionProvider).preferencePrefix}.community.position.${ref.read(publicServerUrlProvider)}';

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

  Future<void> _load(String? cursor, {int index = 0}) async {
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
      setState(() {
        _items.addAll([for (final (i, p) in result.items.indexed) (preview: p, cursor: cursor, index: i)]);
        _next = result.nextCursor;
        if (initial && _items.isNotEmpty) _current = index.clamp(0, _items.length - 1);
        final remove = (_current - _base - 12).clamp(0, _items.length);
        if (remove > 0) {
          _items.removeRange(0, remove);
          _base += remove;
        }
      });
      if (initial && _current > 0) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _pages.hasClients) _pages.jumpToPage(_current - _base);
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
    if (local < 0 || local >= _items.length) return;
    setState(() => _current = i);
    final p = _items[local];
    unawaited(ref.read(sharedPreferencesProvider).setString(_key, jsonEncode({'cursor': p.cursor, 'index': p.index})));
    if (local >= _items.length - 2 && _next != null) unawaited(_load(_next));
  }

  void _connect([CommunityAction? action, CommunityPreview? p]) {
    ref
        .read(pendingCommunityIntentProvider.notifier)
        .set(
          action == null
              ? null
              : (
                  server: ref.read(publicServerUrlProvider)!,
                  action: action,
                  deckId: p?.publicDeckId,
                  version: p?.publicVersion,
                ),
        );
    widget.onConnect();
    if (action != null) unawaited(ref.read(connectControllerProvider.notifier).discoverPublicServer());
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(guestRepositoryProvider);
    final s = stringsOf(context);
    return Scaffold(
      appBar: AppBar(
        leadingWidth: 44,
        leading: const Center(child: BrandMark(size: 28)),
        titleSpacing: 4,
        title: Text(s.communityTitle, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: s.communityPublish,
            onPressed: () => _connect(CommunityAction.publish),
            icon: const Icon(Icons.publish),
          ),
          IconButton(
            tooltip: s.communityAgent,
            onPressed: () => _connect(CommunityAction.agent),
            icon: const Icon(Icons.hub_outlined),
          ),
          IconButton(tooltip: s.communitySignIn, onPressed: _connect, icon: const Icon(Icons.login)),
        ],
      ),
      extendBodyBehindAppBar: true,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (_items.isEmpty)
            Center(
              child: _busy
                  ? const CircularProgressIndicator()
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
          else
            TikTokViewport(
              controller: _pages,
              itemCount: _items.length,
              baseOffset: _base,
              currentIndex: _current,
              onSwipeStarted: () {},
              onSettled: _settle,
              itemBuilder: (ctx, i) {
                final p = _items[i].preview;
                return SafeArea(
                  key: ValueKey(_base + i),
                  child: Padding(
                    padding: const EdgeInsets.only(top: kToolbarHeight, bottom: kMinInteractiveDimension),
                    child: Column(
                      children: [
                        if (_error != null) Text(communityError(context, _error!)),
                        if (_error != null || (i == _items.length - 1 && _next != null))
                          TextButton(
                            onPressed: _busy ? null : () => _load(_next),
                            child: Text(_error == null ? s.communityMore : s.retry),
                          ),
                        Expanded(
                          child: CommunityPreviewCard(
                            showCommunityLabel: false,
                            active: _current == _base + i,
                            preview: p,
                            previous: i > 0 ? () => _pages.jumpToPage(i - 1) : null,
                            next: i + 1 < _items.length ? () => _pages.jumpToPage(i + 1) : null,
                            onAction: (a) => _connect(a, p),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          Align(
            alignment: Alignment.bottomCenter,
            child: SafeArea(
              top: false,
              child: TextButton(
                onPressed: () => ref.read(connectControllerProvider.notifier).selectDemo(),
                child: Text(s.selectDemo),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
