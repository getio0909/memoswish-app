import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/domain/ports/learning_store.dart';
import 'package:memoswish/domain/repositories/library.dart';

import 'fakes.dart';

class FavoriteMemory implements FavoriteStore {
  final values = <String, FavoriteState>{};
  final queue = <QueuedFavorite>[];
  final conflicts = <String>{};
  @override
  Future<FavoriteState?> favorite(String card) async => values[card];
  @override
  Future<void> cacheFavorite(FavoriteState state) async {
    if (!queue.any((q) => q.cardId == state.cardId)) values[state.cardId] = state;
  }

  @override
  Future<void> enqueueFavorite(String card, FavoriteCommand c) async {
    queue.add(QueuedFavorite(card, c));
    values[card] = FavoriteState(cardId: card, starred: c.desiredState, revision: c.expectedRevision + 1);
  }

  @override
  Future<List<QueuedFavorite>> pendingFavorites() async => queue.where((q) => !conflicts.contains(q.cardId)).toList();
  @override
  Future<void> settleFavorite(QueuedFavorite q, FavoriteState state) async {
    queue.removeWhere((i) => i.command.operationId == q.command.operationId);
    if (!queue.any((q) => q.cardId == state.cardId)) values[state.cardId] = state;
  }

  @override
  Future<void> conflictFavorite(QueuedFavorite q) async {
    conflicts.add(q.cardId);
  }
}

class LibraryFake implements LibraryRepository {
  Object? failure;
  LearnerCardControl? control;
  int reads = 0;
  final commands = <FavoriteCommand>[];
  @override
  Future<LibraryPage> library(LibraryQuery q) async {
    reads++;
    if (failure != null) throw failure!;
    return LibraryPage(
      items: [
        LibraryEntry(
          card: testCard('card'),
          control: control,
          favorite: const FavoriteState(cardId: 'card', starred: false, revision: 0),
        ),
      ],
    );
  }

  @override
  Future<ReviewHistoryPage> history(LibraryQuery q) async => ReviewHistoryPage(
    items: [
      ReviewHistoryEntry(
        eventId: 'e',
        cardId: control?.cardId ?? 'archived',
        control: control,
        receivedAt: DateTime.utc(2026),
        disposition: 'late_not_scheduled',
        archived: control == null,
      ),
    ],
  );
  @override
  Future<FavoriteState> setFavorite(String card, FavoriteCommand c) async {
    commands.add(c);
    if (failure != null) throw failure!;
    return FavoriteState(cardId: card, starred: c.desiredState, revision: c.expectedRevision + 1);
  }
}
