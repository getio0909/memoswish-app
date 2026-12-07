import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/localization.dart';
import '../../layout/deck_labels.dart';
import '../feed_controller.dart';

class DeckPicker extends ConsumerStatefulWidget {
  const DeckPicker({super.key, required this.controller});

  final FeedController controller;

  @override
  ConsumerState<DeckPicker> createState() => _DeckPickerState();
}

class _DeckPickerState extends ConsumerState<DeckPicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final state = ref.watch(feedControllerProvider);
    final decks = state.decks.where(
      (deck) => '${deck.title} ${deckSummary(deck.description) ?? ''}'.toLowerCase().contains(_query),
    );
    final color = Theme.of(context).colorScheme;
    void select(String? id) {
      Navigator.of(context).pop();
      widget.controller.selectDeck(id);
    }

    Widget option({required String? id, required String title, String? fullTitle, String? summary}) {
      final selected = state.selectedDeckId == id;
      return Semantics(
        selected: selected,
        child: ListTile(
          key: ValueKey(id == null ? 'deck-option-all' : 'deck-option-$id'),
          minTileHeight: 56,
          leading: Icon(
            selected ? Icons.radio_button_checked : Icons.radio_button_off,
            color: selected ? color.primary : color.onSurfaceVariant,
          ),
          title: Text(title, semanticsLabel: fullTitle),
          subtitle: summary == null ? null : Text(summary),
          onTap: () => select(id),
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
                summary: deckSummary(deck.description) ?? s.deckCardCount(deck.cardCount),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
