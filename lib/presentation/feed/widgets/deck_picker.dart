import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/domain.dart';
import '../../community/community_providers.dart';
import '../../l10n/localization.dart';
import '../../layout/deck_labels.dart';
import '../../providers.dart';
import '../feed_controller.dart';

/// 学习清单中各卡组的状态；旧服务端没有该接口，返回空值。
final studyListProvider = FutureProvider.autoDispose<Map<String, StudyDeck>?>((ref) async {
  final session = ref.watch(sessionProvider);
  if (session == null || session.mode == ConnectionMode.demo || !session.serverInfo.supportsStudyList) return null;
  final list = await ref.watch(apiProvider)?.studyList();
  return list == null ? null : {for (final deck in list.decks) deck.deckId: deck};
}, retry: (_, _) => null);

class DeckPicker extends ConsumerStatefulWidget {
  const DeckPicker({super.key, required this.controller, this.onStudyListChanged});

  final FeedController controller;
  final VoidCallback? onStudyListChanged;

  @override
  ConsumerState<DeckPicker> createState() => _DeckPickerState();
}

class _DeckPickerState extends ConsumerState<DeckPicker> {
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

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final state = ref.watch(feedControllerProvider);
    final decks = state.decks.where(
      (deck) => '${deck.title} ${deckSummary(deck.description) ?? ''}'.toLowerCase().contains(_query),
    );
    final color = Theme.of(context).colorScheme;
    final studyList = ref.watch(studyListProvider).asData?.value;
    final canBrowse =
        ref.watch(communityVisibleProvider) && ref.watch(sessionProvider)?.serverInfo.supportsStudyList == true;
    void select(String? id) {
      Navigator.of(context).pop();
      widget.controller.selectDeck(id);
    }

    void browse() {
      Navigator.of(context).pop();
      widget.controller.browseCommunity();
    }

    Widget option({
      required String? id,
      required String title,
      String? fullTitle,
      String? summary,
      Widget? trailing,
      bool discover = false,
    }) {
      final selected = state.selectedDeckId == id && state.discovering == discover;
      return Semantics(
        selected: selected,
        child: ListTile(
          key: ValueKey('deck-option-${id ?? (discover ? 'discover' : 'all')}'),
          minTileHeight: 56,
          leading: Icon(
            selected ? Icons.radio_button_checked : Icons.radio_button_off,
            color: selected ? color.primary : color.onSurfaceVariant,
          ),
          title: Text(title, semanticsLabel: fullTitle),
          subtitle: summary == null ? null : Text(summary),
          trailing: trailing,
          onTap: discover ? browse : () => select(id),
        ),
      );
    }

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: ListView(
          key: const ValueKey('deck-picker'),
          shrinkWrap: true,
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(s.selectDeck, style: Theme.of(context).textTheme.titleLarge),
                  ),
                ),
                IconButton(
                  tooltip: s.closeDeckPicker,
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              decoration: InputDecoration(labelText: s.searchDecks, prefixIcon: const Icon(Icons.search)),
              onChanged: (value) => setState(() => _query = value.trim().toLowerCase()),
            ),
            const SizedBox(height: 8),
            option(id: null, title: s.allDecks),
            if (canBrowse) option(id: null, title: s.communityBrowse, discover: true),
            if (_failed) Semantics(liveRegion: true, child: Text(s.controlsUnsaved)),
            if (state.decksLoading) LinearProgressIndicator(semanticsLabel: s.loading),
            if (state.decksError != null) ...[
              Text(localizedError(s, state.decksError!)),
              TextButton(onPressed: widget.controller.loadDecks, child: Text(s.retry)),
            ] else if (!state.decksLoading && decks.isEmpty)
              Text(_query.isEmpty ? s.emptyDecks : s.catalogNoSearchResults),
            for (final deck in decks) ...[
              const SizedBox(height: 8),
              option(
                id: deck.id,
                title: shortDeckTitle(context, deck.title),
                fullTitle: deck.title,
                summary: switch (studyList?[deck.id]) {
                  final entry? => [
                    if (!entry.inStudyList) s.studyListExcluded,
                    s.studyListCounts(entry.dueCards, entry.newCards),
                  ].join(' · '),
                  null => deckSummary(deck.description) ?? s.deckCardCount(deck.cardCount),
                },
                trailing: switch (studyList?[deck.id]) {
                  final entry? => IconButton(
                    key: ValueKey('deck-in-all-${deck.id}'),
                    isSelected: entry.inStudyList,
                    tooltip: entry.inStudyList ? s.studyListLeaveOut : s.studyListInclude,
                    icon: const Icon(Icons.playlist_add),
                    selectedIcon: const Icon(Icons.playlist_add_check),
                    onPressed: _saving ? null : () => _setInStudyList(entry),
                  ),
                  null => null,
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}
