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

  Future<QueuedFavorite?> _unresolved(String card) async =>
      (await store.pendingFavorites()).where((item) => item.cardId == card && item.resolvedCommand == null).lastOrNull;

  Future<FavoriteState?> _remoteFavorite(String card) async {
    if (_retired) throw const LearningStoreException(LearningStoreFailure.retired);
    final page = await repository.library(LibraryQuery(cardId: card, limit: 1));
    if (_retired) throw const LearningStoreException(LearningStoreFailure.retired);
    final favorite = page.items.singleOrNull?.favorite;
    if (favorite != null && favorite.cardId != card) throw const FormatException('Favorite card does not match');
    return favorite;
  }

  Future<FavoriteState?> hydrate(String card) async {
    if (_retired) throw const LearningStoreException(LearningStoreFailure.retired);
    final intent = await _unresolved(card);
    final cached = await store.favorite(card);
    if (intent != null) {
      return FavoriteState(cardId: card, starred: intent.desiredState, revision: cached?.revision ?? 0);
    }
    return cached ?? _hydrateRemote(card);
  }

  Future<FavoriteState?> _hydrateRemote(String card) async {
    final remote = await _remoteFavorite(card);
    if (remote == null) return null;
    await store.cacheFavorite(remote);
    return store.favorite(card);
  }

  Future<FavoriteState> set(String card, bool desired, {bool Function()? canResolve}) {
    final task = _commands.then((_) async {
      if (_retired) throw const LearningStoreException(LearningStoreFailure.retired);
      final previous = await _unresolved(card);
      final cached = await store.favorite(card);
      if (previous != null || (cached == null && canResolve?.call() == false)) {
        if (_retired) throw const LearningStoreException(LearningStoreFailure.retired);
        await store.enqueueFavoriteIntent(QueuedFavorite.intent(card, newId(), desired));
        return FavoriteState(cardId: card, starred: desired, revision: cached?.revision ?? 0);
      }
      final current = cached ?? await _hydrateRemote(card);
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
        final command = item.resolvedCommand ?? await _resolve(item);
        if (_retired) return;
        final state = await repository.setFavorite(item.cardId, command);
        if (_retired) return;
        await store.settleFavorite(QueuedFavorite(item.cardId, command), state);
      } on ApiException catch (e) {
        if (e.statusCode == 409 || e.statusCode == 404 || e.statusCode == 400) {
          await store.conflictFavorite(item);
        }
        rethrow;
      }
    }
  }

  Future<FavoriteCommand> _resolve(QueuedFavorite item) async {
    final current = await _remoteFavorite(item.cardId);
    if (current == null) throw const ApiException(statusCode: 404, code: 'not_found', message: 'Card not available');
    final command = FavoriteCommand(
      operationId: item.operationId,
      desiredState: item.desiredState,
      expectedRevision: current.revision,
    );
    // 先保存解析出的 revision；重试必须使用同一个命令和操作 ID。
    await store.resolveFavorite(item, command);
    return command;
  }
}
