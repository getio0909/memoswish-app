/// 显式意图先持久化，按本机顺序上传；revision 冲突不自动改写重试。
library;

import '../../core/errors.dart';
import '../../domain/entities/library.dart';
import '../../domain/ports/learning_store.dart';
import '../../domain/repositories/library.dart';

class LibraryCoordinator {
  LibraryCoordinator({required this.repository, required this.store, required this.newId});
  final LibraryRepository repository;
  final FavoriteStore store;
  final String Function() newId;
  bool _retired = false;
  Future<void> _commands = Future.value();
  Future<void>? _flushing;
  void retire() {
    _retired = true;
  }

  Future<FavoriteState?> hydrate(String card) async {
    if (_retired) throw const LearningStoreException(LearningStoreFailure.retired);
    final cached = await store.favorite(card);
    if (cached != null) return cached;
    final page = await repository.library(LibraryQuery(cardId: card, limit: 1));
    if (_retired) throw const LearningStoreException(LearningStoreFailure.retired);
    if (page.items.isEmpty) return null;
    await store.cacheFavorite(page.items.single.favorite);
    return store.favorite(card);
  }

  Future<FavoriteState> set(String card, bool desired) {
    final task = _commands.then((_) async {
      final current = await hydrate(card);
      if (current == null) throw StateError('Card not available');
      if (_retired) throw const LearningStoreException(LearningStoreFailure.retired);
      final c = FavoriteCommand(operationId: newId(), desiredState: desired, expectedRevision: current.revision);
      await store.enqueueFavorite(card, c);
      return FavoriteState(cardId: card, starred: desired, revision: current.revision + 1);
    });
    _commands = task.then<void>((_) {}).catchError((Object _) {});
    return task;
  }

  Future<void> flush() => _flushing ??= _flush().whenComplete(() => _flushing = null);
  Future<void> _flush() async {
    await _commands;
    for (final item in await store.pendingFavorites()) {
      if (_retired) return;
      try {
        final state = await repository.setFavorite(item.cardId, item.command);
        if (_retired) return;
        await store.settleFavorite(item, state);
      } on ApiException catch (e) {
        if (e.statusCode == 409 || e.statusCode == 404 || e.statusCode == 400) {
          await store.conflictFavorite(item);
        }
        rethrow;
      }
    }
  }
}
