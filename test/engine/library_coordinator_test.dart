import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/engine/library/library_coordinator.dart';

import '../support/library_fakes.dart';

void main() {
  test('unpublished favorite rejection stops replay and preserves the original intent', () async {
    final store = FavoriteMemory()..values['card'] = const FavoriteState(cardId: 'card', starred: false, revision: 0);
    final repo = LibraryFake()
      ..failure = const ApiException(statusCode: 404, code: 'not_found', message: 'Card not found');
    final coordinator = LibraryCoordinator(repository: repo, store: store, newId: () => 'unpublished');
    await coordinator.set('card', true);
    await expectLater(coordinator.flush(), throwsA(isA<ApiException>()));
    repo.failure = null;
    await coordinator.flush();
    expect(repo.commands.length, 1);
    expect(store.conflicts, {'card'});
    expect(store.queue.single.operationId, 'unpublished');
  });
  test('offline explicit intents retain order and retry same operation after lost response', () async {
    final store = FavoriteMemory()..values['card'] = const FavoriteState(cardId: 'card', starred: false, revision: 0);
    final repo = LibraryFake();
    var n = 0;
    final c = LibraryCoordinator(repository: repo, store: store, newId: () => '${++n}');
    await c.set('card', true);
    await c.set('card', false);
    expect(repo.commands, isEmpty);
    repo.failure = const NetworkException('Response lost');
    await expectLater(c.flush(), throwsA(isA<NetworkException>()));
    repo.failure = null;
    await c.flush();
    expect(repo.commands.map((v) => v.operationId), ['1', '1', '2']);
    expect(store.values['card']!.starred, false);
    expect(store.queue, isEmpty);
  });
  test('revision conflict is visible and cannot auto retry with a new revision', () async {
    final store = FavoriteMemory()..values['card'] = const FavoriteState(cardId: 'card', starred: true, revision: 4);
    final repo = LibraryFake()
      ..failure = const ApiException(statusCode: 409, code: 'conflict', message: 'Favorite revision conflict');
    final c = LibraryCoordinator(repository: repo, store: store, newId: () => 'id');
    await c.set('card', false);
    await expectLater(c.flush(), throwsA(isA<ApiException>()));
    repo.failure = null;
    await c.flush();
    expect(repo.commands.length, 1);
    expect(store.conflicts, {'card'});
    expect(store.queue.single.resolvedCommand!.expectedRevision, 4);
  });
}
