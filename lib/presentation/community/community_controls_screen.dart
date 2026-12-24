/// 隐藏卡组与屏蔽作者清单；只展示服务端确认状态，失败不进入离线队列。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/api/memoswish_api.dart';
import '../../domain/domain.dart';
import '../l10n/localization.dart';
import '../layout/reading_layout.dart';
import '../layout/screen_list.dart';
import '../providers.dart';
import 'community_common.dart';
import 'community_providers.dart';

class CommunityControlsScreen extends ConsumerStatefulWidget {
  const CommunityControlsScreen({super.key});

  @override
  ConsumerState<CommunityControlsScreen> createState() => _CommunityControlsScreenState();
}

class _CommunityControlsScreenState extends ConsumerState<CommunityControlsScreen> {
  late final Session? original;

  @override
  void initState() {
    super.initState();
    original = ref.read(sessionProvider);
  }

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final session = ref.watch(sessionProvider);
    if (!identical(session, original) || !ref.watch(communityAccountProvider)) {
      return Scaffold(
        appBar: ReadingLayout.appBar(context, title: s.communityHiddenBlocked),
        body: Padding(padding: const EdgeInsets.all(24), child: Text(s.communityUnavailable)),
      );
    }
    return Scaffold(
      appBar: ReadingLayout.appBar(context, title: s.communityHiddenBlocked),
      body: CommunityControlsPanel(
        key: ObjectKey(session),
        repository: ref.watch(communityRepositoryProvider),
        onChanged: () => ref.read(communityRevisionProvider.notifier).changed(),
      ),
    );
  }
}

/// 两个清单各自按标识顺序分页；解除后原地移除，已读的页和游标继续有效。
class CommunityControlsPanel extends StatefulWidget {
  const CommunityControlsPanel({super.key, required this.repository, this.onChanged});

  final CommunityRepository repository;
  final VoidCallback? onChanged;

  @override
  State<CommunityControlsPanel> createState() => _CommunityControlsPanelState();
}

class _CommunityControlsPanelState extends State<CommunityControlsPanel> {
  List<String> decks = [], authors = [];

  // 旧服务端只返回标识；有名称时优先显示名称。
  Map<String, String> names = {};
  String? deckCursor, authorCursor;
  bool busy = false, loaded = false;
  final restoring = <String>{};

  /// 读取期间恢复的内容；较早的响应里可能还有它们。
  final _restored = <String>{};
  Object? error;
  int generation = 0;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    generation++;
    super.dispose();
  }

  Future<void> _guard(Future<void> Function(bool Function() current) work) async {
    final own = ++generation;
    bool current() => mounted && own == generation;
    _restored.clear();
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await work(current);
    } catch (e) {
      if (current()) setState(() => error = e);
    } finally {
      if (current()) setState(() => busy = false);
    }
  }

  Future<void> _reload() => _guard((current) async {
    final results = await Future.wait([widget.repository.hiddenDecks(), widget.repository.blockedAuthors()]);
    if (!current()) return;
    final hidden = results[0] as CommunityHiddenDecksPage;
    final blocked = results[1] as CommunityBlockedAuthorsPage;
    setState(() {
      decks = [...hidden.publicDeckIds.where((id) => !_restored.contains(id))];
      deckCursor = hidden.nextCursor;
      authors = [...blocked.publicAuthorIds.where((id) => !_restored.contains(id))];
      authorCursor = blocked.nextCursor;
      names = {...hidden.titles, ...blocked.pseudonyms};
      loaded = true;
    });
  });

  Future<void> _moreDecks() => _guard((current) async {
    final page = await widget.repository.hiddenDecks(cursor: deckCursor);
    if (!current()) return;
    setState(() {
      decks = [...decks, ...page.publicDeckIds.where((id) => !decks.contains(id) && !_restored.contains(id))];
      deckCursor = page.nextCursor;
      names = {...names, ...page.titles};
    });
  });

  Future<void> _moreAuthors() => _guard((current) async {
    final page = await widget.repository.blockedAuthors(cursor: authorCursor);
    if (!current()) return;
    setState(() {
      authors = [...authors, ...page.publicAuthorIds.where((id) => !authors.contains(id) && !_restored.contains(id))];
      authorCursor = page.nextCursor;
      names = {...names, ...page.pseudonyms};
    });
  });

  Future<void> _restore(String id, Future<void> Function() command) async {
    if (!restoring.add(id)) return;
    setState(() {});
    try {
      await command();
      if (!mounted) return;
      _restored.add(id);
      setState(() {
        decks = decks.where((deck) => deck != id).toList();
        authors = authors.where((author) => author != id).toList();
      });
      widget.onChanged?.call();
      communityToast(context, stringsOf(context).communityDone);
    } catch (e) {
      // 列表可能已滚动，原因直接显示在屏幕上，不只放在页首。
      if (mounted) communityToast(context, communityError(context, e));
    } finally {
      if (mounted) setState(() => restoring.remove(id));
    }
  }

  Widget _entry(String id, String action, VoidCallback onPressed) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SelectableText(names[id] ?? id),
        Tooltip(
          message: names[id] ?? id,
          child: OutlinedButton(
            style: ReadingLayout.buttonStyle,
            onPressed: busy || restoring.contains(id) ? null : onPressed,
            child: Text(action),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final theme = Theme.of(context);
    return ScreenList(
      padding: const EdgeInsets.all(16),
      children: [
        if (busy) LinearProgressIndicator(semanticsLabel: s.loading),
        if (error != null) ...[
          Semantics(liveRegion: true, child: Text(communityError(context, error!))),
          OutlinedButton(style: ReadingLayout.buttonStyle, onPressed: busy ? null : _reload, child: Text(s.retry)),
        ],
        Semantics(header: true, child: Text(s.communityHiddenDecks, style: theme.textTheme.titleLarge)),
        if (loaded && decks.isEmpty) Text(s.communityHiddenDecksEmpty),
        for (final id in decks)
          _entry(
            id,
            s.communityUnhide,
            () => _restore(id, () => widget.repository.hide(CommunityHide(publicDeckId: id, hidden: false))),
          ),
        if (deckCursor != null)
          TextButton(
            key: const ValueKey('hidden-decks-more'),
            style: ReadingLayout.buttonStyle,
            onPressed: busy ? null : _moreDecks,
            child: Text(s.communityLoadMore),
          ),
        const Divider(),
        Semantics(header: true, child: Text(s.communityBlockedAuthors, style: theme.textTheme.titleLarge)),
        if (loaded && authors.isEmpty) Text(s.communityBlockedAuthorsEmpty),
        for (final id in authors)
          _entry(
            id,
            s.communityUnblock,
            () => _restore(id, () => widget.repository.block(CommunityBlock(publicAuthorId: id, blocked: false))),
          ),
        if (authorCursor != null)
          TextButton(
            key: const ValueKey('blocked-authors-more'),
            style: ReadingLayout.buttonStyle,
            onPressed: busy ? null : _moreAuthors,
            child: Text(s.communityLoadMore),
          ),
      ],
    );
  }
}
