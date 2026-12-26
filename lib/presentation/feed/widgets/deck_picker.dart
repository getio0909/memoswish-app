import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/domain.dart';
import '../../community/community_providers.dart';
import '../../l10n/localization.dart';
import '../../layout/app_sheet.dart';
import '../../layout/deck_labels.dart';
import '../../layout/notice.dart';
import '../../layout/reading_layout.dart';
import '../../layout/search_field.dart';
import '../../providers.dart';
import '../feed_controller.dart';

/// 学习清单中各卡组的状态；旧服务端没有该接口，返回空值。
final studyListProvider = FutureProvider.autoDispose<Map<String, StudyDeck>?>((ref) async {
  final session = ref.watch(sessionProvider);
  if (session == null || session.mode == ConnectionMode.demo || !session.serverInfo.supportsStudyList) return null;
  final list = await ref.watch(apiProvider)?.studyList();
  return list == null ? null : {for (final deck in list.decks) deck.deckId: deck};
}, retry: (_, _) => null);

typedef _Option = ({String? id, bool discover});

/// 搜索优先的卡组选择：输入即筛选，方向键移动，回车选中。
class DeckPicker extends ConsumerStatefulWidget {
  const DeckPicker({super.key, required this.controller, this.onStudyListChanged});

  final FeedController controller;
  final VoidCallback? onStudyListChanged;

  @override
  ConsumerState<DeckPicker> createState() => _DeckPickerState();
}

class _DeckPickerState extends ConsumerState<DeckPicker> {
  final _optionKeys = <_Option, GlobalKey>{};
  final _scroll = ScrollController();
  final _search = TextEditingController();
  String _query = '';
  bool _saving = false;
  bool _failed = false;

  Future<void> _setInStudyList(StudyDeck deck) async {
    if (_saving) return;
    // 保存期间选择器可能已关闭，结果仍须生效。
    final snapshots = ref.read(feedSnapshotStoreProvider);
    final onChanged = widget.onStudyListChanged;
    setState(() {
      _saving = true;
      _failed = false;
    });
    try {
      final command = StudyDeckCommand(expectedRevision: deck.revision, inStudyList: !deck.inStudyList);
      await ref.read(apiProvider)?.setStudyDeck(deck.deckId, command);
      // 离线快照可能仍含刚移出的卡组；删除失败时快照保持禁读。
      snapshots.invalidateCachedPages().ignore();
      onChanged?.call();
    } catch (_) {
      _failed = true;
    } finally {
      if (mounted) {
        // 失败时也重新读取，取得其他设备写入的最新版本号。
        ref.invalidate(studyListProvider);
        setState(() => _saving = false);
      }
    }
  }

  /// 键盘高亮的选项；null 表示还没用过方向键，回车取第一个匹配。
  int? _highlighted;

  @override
  void dispose() {
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  void _select(_Option option) {
    Navigator.of(context).pop();
    option.discover ? widget.controller.browseCommunity() : widget.controller.selectDeck(option.id);
  }

  void _move(int step, List<_Option> options) {
    if (options.isEmpty) return;
    final next = _highlighted == null ? (step > 0 ? 0 : options.length - 1) : (_highlighted! + step) % options.length;
    setState(() => _highlighted = next);
    unawaited(_reveal(next, options));
  }

  /// 长列表只构建可见的选项：从头绕到末尾时，逐屏滚动到目标出现，回车前总能看到它。
  Future<void> _reveal(int index, List<_Option> options) async {
    while (mounted && _highlighted == index && _scroll.hasClients) {
      final target = _optionKeys[options[index]]?.currentContext;
      if (target != null && target.mounted) return Scrollable.ensureVisible(target, alignment: 0.5);
      final position = _scroll.position;
      final shown = options.indexWhere((option) => _optionKeys[option]?.currentContext != null);
      final next = index == 0
          ? 0.0
          : index == options.length - 1
          ? position.maxScrollExtent
          : (position.pixels + (index > shown ? 1 : -1) * position.viewportDimension).clamp(
              0.0,
              position.maxScrollExtent,
            );
      if (next == position.pixels) return;
      position.jumpTo(next);
      await WidgetsBinding.instance.endOfFrame;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final theme = Theme.of(context);
    final color = theme.colorScheme;
    final state = ref.watch(feedControllerProvider);
    final studyList = ref.watch(studyListProvider).asData?.value;
    final canBrowse =
        ref.watch(communityVisibleProvider) && ref.watch(sessionProvider)?.serverInfo.supportsStudyList == true;
    final decks = [
      for (final deck in state.decks)
        if ('${deck.title} ${deckSummary(deck.description) ?? ''}'.toLowerCase().contains(_query)) deck,
    ];
    // 搜索时只留匹配的卡组，回车不会误选「全部卡组」。
    final options = <_Option>[
      if (_query.isEmpty) (id: null, discover: false),
      if (_query.isEmpty && canBrowse) (id: null, discover: true),
      for (final deck in decks) (id: deck.id, discover: false),
    ];
    final highlighted = _highlighted != null && _highlighted! < options.length ? _highlighted : null;

    Widget option(
      _Option value, {
      required String title,
      required IconData icon,
      String? fullTitle,
      String? summary,
      Widget? toggle,
    }) {
      final selected = state.selectedDeckId == value.id && state.discovering == value.discover;
      final active = highlighted != null && options[highlighted] == value;
      return Semantics(
        key: _optionKeys.putIfAbsent(value, GlobalKey.new),
        selected: selected,
        child: ListTile(
          key: ValueKey('deck-option-${value.id ?? (value.discover ? 'discover' : 'all')}'),
          minTileHeight: 56,
          contentPadding: EdgeInsetsDirectional.only(start: 12, end: toggle == null ? 12 : 4),
          leading: Icon(icon, color: color.onSurfaceVariant),
          trailing: !selected && toggle == null
              ? null
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (selected) Icon(Icons.check, color: color.primary),
                    if (selected && toggle != null) const SizedBox(width: ReadingLayout.gap),
                    ?toggle,
                  ],
                ),
          selected: selected,
          selectedColor: color.onSurface,
          selectedTileColor: color.secondaryContainer,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(ReadingLayout.fieldRadius),
            side: active ? BorderSide(color: color.onSurface, width: 2) : BorderSide.none,
          ),
          title: Text(title, semanticsLabel: fullTitle),
          subtitle: summary == null ? null : Text(summary, maxLines: 2, overflow: TextOverflow.ellipsis),
          onTap: () => _select(value),
        ),
      );
    }

    Widget deckOption(Deck deck) {
      final entry = studyList?[deck.id];
      return option(
        (id: deck.id, discover: false),
        title: shortDeckTitle(context, deck.title),
        icon: Icons.style_outlined,
        fullTitle: deck.title,
        summary: entry == null
            ? deckSummary(deck.description) ?? s.deckCardCount(deck.cardCount)
            : [
                if (!entry.inStudyList) s.studyListExcluded,
                s.studyListCounts(entry.dueCards, entry.newCards),
              ].join(' · '),
        toggle: entry == null
            ? null
            : Tooltip(
                message: entry.inStudyList ? s.studyListLeaveOut : s.studyListInclude,
                child: Switch(
                  key: ValueKey('deck-in-all-${deck.id}'),
                  value: entry.inStudyList,
                  onChanged: _saving ? null : (_) => _setInStudyList(entry),
                ),
              ),
      );
    }

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: ListView(
          key: const ValueKey('deck-picker'),
          controller: _scroll,
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
          children: [
            SheetHeader(title: s.selectDeck, inset: 12, closeKey: const ValueKey('deck-picker-close')),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
              child: CallbackShortcuts(
                bindings: {
                  const SingleActivator(LogicalKeyboardKey.arrowDown): () => _move(1, options),
                  const SingleActivator(LogicalKeyboardKey.arrowUp): () => _move(-1, options),
                },
                child: SearchField(
                  controller: _search,
                  label: s.searchDecks,
                  onChanged: (value) => setState(() {
                    _query = value.trim().toLowerCase();
                    _highlighted = null;
                  }),
                  onSubmitted: (_) {
                    final index = highlighted ?? (_query.isEmpty ? null : 0);
                    if (index != null && index < options.length) _select(options[index]);
                  },
                ),
              ),
            ),
            if (_query.isEmpty) option((id: null, discover: false), title: s.allDecks, icon: Icons.all_inbox_outlined),
            if (_query.isEmpty && canBrowse)
              option((id: null, discover: true), title: s.communityBrowse, icon: Icons.explore_outlined),
            if (_failed)
              Semantics(
                liveRegion: true,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(s.controlsUnsaved, style: TextStyle(color: color.error)),
                ),
              ),
            if (state.decksLoading) LinearProgressIndicator(semanticsLabel: s.loading),
            if (state.decksError != null) ...[
              Padding(
                padding: const EdgeInsets.all(4),
                child: Notice(
                  message: localizedError(s, state.decksError!),
                  tone: NoticeTone.error,
                  action: s.retry,
                  onAction: widget.controller.loadDecks,
                ),
              ),
            ] else if (!state.decksLoading && decks.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  _query.isEmpty ? s.emptyDecks : s.catalogNoSearchResults,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: color.onSurfaceVariant),
                ),
              ),
            if (_query.isEmpty && (studyList?.isNotEmpty ?? false))
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                child: Text(s.studyListHint, style: theme.textTheme.bodySmall?.copyWith(color: color.onSurfaceVariant)),
              ),
            for (final deck in decks) Padding(padding: const EdgeInsets.only(top: 4), child: deckOption(deck)),
          ],
        ),
      ),
    );
  }
}
