import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors.dart';
import '../../domain/domain.dart';
import '../accessibility/motion.dart';
import '../brand_mark.dart';
import '../connect/connect_controller.dart';
import '../feed/widgets/feed_end_card.dart';
import '../feed/widgets/study_loading_card.dart';
import '../feed/widgets/tiktok_viewport.dart';
import '../l10n/interface_language_tile.dart';
import '../l10n/localization.dart';
import '../layout/main_navigation.dart';
import '../layout/reading_layout.dart';
import '../layout/screen_list.dart';
import '../layout/section_card.dart';
import '../layout/setting_row.dart';
import '../providers.dart';
import '../settings/app_version.dart';
import 'card_report_sheet.dart';
import 'catalog_screen.dart';
import 'community_common.dart';
import 'community_providers.dart';
import 'deck_preview_screen.dart';
import 'preview_card.dart';

typedef _Position = ({CommunityPreview preview, String? cursor, int index, String? language});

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
        // 游标绑定加载时的语言。旧版本保存的位置没有语言，或语言已变，都从头按当前语言加载。
        final language = interfaceLanguageCode(ref.read(settingsProvider).locale);
        if (!value.containsKey('language') || value['language'] != language) {
          cursor = null;
          index = 0;
        } else {
          _feedLanguage = language;
        }
      }
    } catch (_) {}
    await _load(cursor, index: index);
    if (mounted && cursor != null && _items.isEmpty && _error != null) await _load(null);
  }

  /// 服务端是否接受访客刷流的语言参数；null 表示尚未确认。
  bool? _sendLanguage;

  /// 当前列表及其游标所属的语言；null 表示不带语言加载。后续分页必须沿用它。
  String? _feedLanguage;

  /// 加载进行中又要求从头刷新（例如切换了界面语言）时，结束后补做一次。
  bool _refreshPending = false;

  Future<void> _load(String? cursor, {int index = 0, bool refresh = false}) async {
    if (_busy) {
      if (refresh) _refreshPending = true;
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final fresh = cursor == null;
      // 首页按当前界面语言请求（首次加载由 initState 触发，不读取 context，按与 MaterialApp 相同的规则解析）；
      // 后续分页沿用列表的语言，游标才有效。
      final wanted = fresh
          ? (_sendLanguage == false ? null : interfaceLanguageCode(ref.read(settingsProvider).locale))
          : _feedLanguage;
      final repository = ref.read(guestRepositoryProvider);
      AnonymousCommunityFeed result;
      var sent = wanted;
      try {
        result = await repository.anonymousFeed(cursor: cursor, preferredLanguage: wanted);
        if (wanted != null) _sendLanguage = true;
      } on ApiException catch (e) {
        // 2.36 起服务端接受语言参数。只有带语言的首页请求被 400 拒绝，才能确定是旧服务端；
        // 带游标的 400 多半是游标失效，交给调用方从头加载。
        if (!fresh || wanted == null || e.statusCode != 400 || _sendLanguage == true) rethrow;
        _sendLanguage = false;
        sent = null;
        result = await repository.anonymousFeed();
      }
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
        if (fresh) _feedLanguage = sent;
        _items.addAll([
          for (final (i, p) in result.items.indexed) (preview: p, cursor: cursor, index: i, language: sent),
        ]);
        _next = result.nextCursor;
        if (initial && _items.isNotEmpty) _current = index.clamp(0, _items.length - 1);
        final remove = (_current - _base - 12).clamp(0, _items.length);
        if (remove > 0) {
          _items.removeRange(0, remove);
          _base += remove;
        }
      });
      if (!refresh && _current == end && _current < _end) _savePosition(_items[_current - _base]);
      // 刷新后旧位置属于另一份列表，改存新列表的当前位置。
      if (refresh && _items.isNotEmpty) _savePosition(_items[_current - _base]);
      if (initial && _items.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _current > 0 && _pages.hasClients) _pages.jumpToPage(_current - _base);
          if (mounted && _current - _base >= _items.length - 2 && _next != null) unawaited(_load(_next));
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        if (_refreshPending) {
          _refreshPending = false;
          unawaited(_load(null, refresh: true));
        }
      }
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
    unawaited(
      ref
          .read(sharedPreferencesProvider)
          .setString(_key, jsonEncode({'cursor': p.cursor, 'index': p.index, 'language': p.language})),
    );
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
    // 访客看的就是公共服务器的内容，直接打开它的表单。想加入或关注卡组的多半还没有账户，先显示注册。
    final register = action != null && action != CommunityAction.reportCard;
    unawaited(ref.read(connectControllerProvider.notifier).discoverPublicServer(register: register));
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
    // 切换界面语言后从头加载，让新语言的卡组排到前面；等新语言生效后的下一帧再请求。
    ref.listen(settingsProvider.select((v) => v.locale), (previous, next) {
      if (previous == next) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_load(null, refresh: true));
      });
    });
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
              // 与学习页一致：长卡在卡内滚到底后，继续上滑进入下一张。
              chainInnerScrolls: _destination == MainDestination.community,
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
              body: _GuestEmptyState(
                icon: Icons.style_outlined,
                title: s.guestStudyTitle,
                body: s.guestStudyBody,
                actions: [
                  FilledButton(onPressed: _connect, child: Text(s.communitySignIn)),
                  OutlinedButton(
                    onPressed: () => setState(() => _destination = MainDestination.community),
                    child: Text(s.guestBrowseCommunity),
                  ),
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
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                children: [
                  // 顶部说明未登录能做什么，并给出唯一主要操作。
                  Card(
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(s.guestProfileTitle, style: Theme.of(context).textTheme.titleMedium),
                          const SizedBox(height: 4),
                          Text(s.guestProfileBody),
                          const SizedBox(height: 12),
                          FilledButton(onPressed: _connect, child: Text(s.communitySignIn)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  SectionCard.rows(
                    children: [
                      SettingRow(
                        icon: Icons.public,
                        title: s.communityPublish,
                        hint: s.guestAfterSignIn,
                        onTap: () => _connect(CommunityAction.publish),
                      ),
                      SettingRow(
                        icon: Icons.hub_outlined,
                        title: s.communityAgent,
                        hint: s.guestAfterSignIn,
                        onTap: () => _connect(CommunityAction.agent),
                      ),
                      InterfaceLanguageTile(
                        key: const ValueKey('guest-interface-language'),
                        value: ref.watch(settingsProvider).locale,
                        onChanged: ref.read(settingsProvider.notifier).setLocale,
                      ),
                      const AppVersionTile(),
                    ],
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

/// 未登录页面的空状态：图标、标题、说明和一组纵向按钮，垂直居中且大字号时可滚动。
class _GuestEmptyState extends StatelessWidget {
  const _GuestEmptyState({required this.icon, required this.title, required this.body, required this.actions});
  final IconData icon;
  final String title;
  final String body;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: (constraints.maxHeight - 32).clamp(0, double.infinity)),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: DecoratedBox(
                        decoration: BoxDecoration(color: colors.primaryContainer, shape: BoxShape.circle),
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Icon(icon, size: 36, color: colors.onPrimaryContainer),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(title, textAlign: TextAlign.center, style: theme.textTheme.headlineSmall),
                    const SizedBox(height: 8),
                    Text(
                      body,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyLarge?.copyWith(color: colors.onSurfaceVariant),
                    ),
                    const SizedBox(height: 28),
                    for (final (i, action) in actions.indexed) ...[if (i > 0) const SizedBox(height: 12), action],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
