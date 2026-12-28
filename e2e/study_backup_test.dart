@Tags(['integration'])
@Timeout(Duration(seconds: 90))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/data/api/content_repository.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/engine/backup/study_backup.dart';

import 'test_daemon.dart';

class _Server {
  _Server._(this._process, this._dir, this.api);
  final Process _process;
  final Directory _dir;
  final MemoswishApi api;
  late final repository = ApiContentRepository(api, onMutation: () async {}, supportsProgress: true);

  static Future<_Server> start() async {
    final dir = await Directory.systemTemp.createTemp('memoswish-backup-live-');
    final config = File('${dir.path}/test.toml');
    await config.writeAsString('[community]\nenabled=true\nseed_starters=true\n');
    final environment = Map<String, String>.from(Platform.environment)
      ..removeWhere((key, _) => key.startsWith('MEMOSWISH_') || key == 'DATABASE_URL')
      ..addAll({'NO_COLOR': '1', 'RUST_LOG': 'info,sqlx=warn,tower_http=warn'});
    final process = await Process.start(
      testDaemonPath,
      ['--config', config.path, '--data-dir', '${dir.path}/data', '--bind', '127.0.0.1:0', 'serve'],
      environment: environment,
      includeParentEnvironment: false,
    );
    final ready = Completer<String>();
    process.stdout.listen((_) {});
    process.stderr.transform(utf8.decoder).transform(const LineSplitter()).listen((line) {
      final match = RegExp(r'listening.*addr=([0-9.:]+)').firstMatch(line);
      if (match != null && !ready.isCompleted) ready.complete('http://${match.group(1)}');
    });
    unawaited(
      process.exitCode.then((_) {
        if (!ready.isCompleted) ready.completeError(StateError('Backup fixture exited before readiness'));
      }),
    );
    return _Server._(process, dir, MemoswishApi(baseUrl: await ready.future));
  }

  Future<void> stop() async {
    api.close();
    _process.kill(ProcessSignal.sigterm);
    await _process.exitCode;
    await _dir.delete(recursive: true);
  }

  Future<List<String>> titles() async => [for (final deck in await repository.decks()) deck.title]..sort();
}

void main() {
  test('a backup from one server restores on another, twice, and after a deck was deleted', () async {
    final from = await _Server.start();
    addTearDown(from.stop);
    final to = await _Server.start();
    addTearDown(to.stop);

    var next = 0;
    PortableDeckPack words(String title, List<WordListEntry> entries) => wordListPack(
      entries,
      title: title,
      language: 'en',
      newId: () => 'local-${next++}',
      now: DateTime.utc(2026, 12, 25),
    );
    final entries = [for (var i = 0; i < 60; i++) (front: 'word $i ', back: 'meaning\n of $i')];
    final deck = await from.api.importPortableDeck(words('Words', entries), requestId: 'words');
    // 目标服务端上另有一个同名、同数量的卡组。
    final other = [for (var i = 0; i < 60; i++) (front: 'other $i', back: 'thing $i')];
    await to.api.importPortableDeck(words('Words', other), requestId: 'other');

    final cards = [
      for (var offset = 0; offset < 60; offset += 50) ...await from.repository.cards(deck.id, offset: offset),
    ];
    await from.repository.publish(cards[58], false);
    final due = DateTime.utc(2027, 1, 20).toIso8601String();
    final reviewed = DateTime.utc(2026, 1, 1).toIso8601String();
    await from.repository.restoreProgress(
      deck.id,
      DeckProgress(
        cards: [
          for (final index in [3, 55])
            CardProgress(
              cardId: cards[index].id,
              stability: index.toDouble(),
              difficulty: 5,
              reps: 2,
              exposures: 2,
              lastReview: reviewed,
              due: due,
              lastRating: 3,
            ),
        ],
      ),
    );
    final shared = await from.titles();

    final saved = BackupSummary();
    final lines = await StudyBackup(from.repository).save(DateTime.utc(2026, 12, 25), saved, (_) {}).toList();
    expect((saved.decks, saved.progressCards, saved.failed.length), (shared.length, 2, 0));

    Future<BackupSummary> restore(_Server server) =>
        StudyBackup(server.repository).restore(Stream.fromIterable(lines), (_) {});
    // 同一服务端上什么都不多出来。
    final same = await restore(from);
    expect((same.decks, same.alreadyHere, same.progressCards), (0, shared.length, 0));
    expect(await from.titles(), shared);

    Future<Deck> restoredDeck() async {
      for (final candidate in (await to.repository.decks()).where((deck) => deck.title == 'Words')) {
        final first = await to.repository.cards(candidate.id);
        if (first.any((card) => card.front.title.trim() == 'word 3')) return candidate;
      }
      throw StateError('The deck was not restored');
    }

    Future<void> check() async {
      final deck = await restoredDeck();
      final cards = [
        for (var offset = 0; offset < 60; offset += 50) ...await to.repository.cards(deck.id, offset: offset),
      ];
      expect(cards, hasLength(60));
      expect(
        [
          for (final card in cards)
            if (card.content?.publication == 'draft') card.front.title.trim(),
        ],
        ['word 58'],
      );
      final progress = await to.repository.progress(deck.id);
      expect(
        {
          for (final card in progress.cards)
            cards.firstWhere((item) => item.id == card.cardId).front.title.trim(): card.stability,
        },
        {'word 3': 3, 'word 55': 55},
      );
    }

    final here = (await to.titles()).length;
    final first = await restore(to);
    expect((first.decks, first.alreadyHere, first.progressCards), (1, shared.length - 1, 2));
    await check();
    final again = await restore(to);
    expect((again.decks, again.alreadyHere, again.progressCards), (0, shared.length, 0));
    expect((await to.titles()).length, here + 1);
    await check();

    await to.api.deleteDeck((await restoredDeck()).id);
    final back = await restore(to);
    expect((back.decks, back.progressCards, back.failed.length), (1, 2, 0));
    await check();
  });

  test('a list joins an existing deck, cards are found, moved and listed for a spreadsheet', () async {
    final server = await _Server.start();
    try {
      if (!(await server.api.serverInfo()).supportsDeckLists) return markTestSkipped('needs protocol 2.44');
      final repository = server.repository;
      final list = parseWordList('apple - 苹果\npear - 梨\nplum - 李子').entries;
      final fruit = await repository.createDeck('Fruit', '', 'en-US');
      await repository.addCards(fruit.id, DeckCardsAdd(cards: wordListCards(list.take(2).toList()), publish: true));
      final batch = DeckCardsAdd(cards: wordListCards(list), publish: true);
      final added = await repository.addCards(fruit.id, batch);
      expect((added.added, added.skipped), (1, 2));
      expect((await repository.addCards(fruit.id, batch)).added, 0);

      final plum = (await repository.cards(fruit.id, query: '李子')).single;
      expect(plum.front.title, 'plum');
      final other = await repository.createDeck('Other', '', 'en-US');
      final moved = await repository.save(
        CardSave(
          card: CardDraft(
            id: plum.id,
            expectedRevision: plum.revision,
            deckId: other.id,
            language: plum.language,
            front: plum.front,
            back: plum.back,
          ),
          publish: true,
        ),
      );
      expect((moved.id, moved.deckId), (plum.id, other.id));
      expect({for (final card in await repository.allCards(fruit.id)) card.front.title}, {'apple', 'pear'});
      expect((await repository.allCards(other.id)).single.back.title, '李子');
    } finally {
      await server.stop();
    }
  });
}
