import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/core/json.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/domain/ports/study_backup.dart';
import 'package:memoswish/engine/backup/study_backup.dart';

import '../support/fakes.dart';

const _reviewed = CardProgress(
  cardId: 'c2',
  position: 1,
  stability: 8,
  difficulty: 5,
  reps: 3,
  exposures: 3,
  lastReview: '2026-12-20T08:00:00Z',
  due: '2026-12-28T08:00:00Z',
  lastRating: 3,
  starred: true,
);

JsonMap _card(String id, {String publication = 'published', String? text}) => {
  ...loadFixture('card.json'),
  'id': id,
  'revision': 1,
  'front': {
    'title': text ?? 'front $id',
    'blocks': [
      {'type': 'text', 'text': 'about $id', 'format': 'plain'},
      ...asJsonList(asJsonMap(loadFixture('card.json')['front'])['blocks']),
    ],
  },
  'content': {
    'publication': publication,
    'provenance': {'method': 'import', 'sources': <String>[], 'attribution': '', 'rights': ''},
  },
};

JsonMap _content(String title, List<JsonMap> cards) => {
  'version': '1.1',
  'deck': {...loadFixture('deck.json'), 'title': title, 'card_count': cards.length},
  'cards': cards,
  'exported_at': '2026-12-25T00:00:00Z',
};

/// 内容完全相同的卡片。
JsonMap _sameText(JsonMap card) => {
  ...card,
  'front': {'title': 'same', 'blocks': <Object?>[]},
};

class _Server implements StudyBackupRepository {
  _Server({this.supportsProgress = true});
  @override
  final bool supportsProgress;
  final held = <String, List<JsonMap>>{};
  final titles = <String, String>{};
  final saved = <String, DeckProgress>{};
  final paused = <String>{};

  /// 用户自己选过是否学习的卡组。
  final chosen = <String>{};
  final withdrawn = <String>[];
  final requests = <String>[];
  final tooLarge = <String>{};
  final broken = <String>{};
  int restoreFailures = 0;
  int publishFailures = 0;

  /// 已经用过的导入编号对应的卡组，删除卡组后仍在。
  final receipts = <String, String>{};

  /// 导出内容时发生的改动。
  void Function()? onExport;

  Deck _deck(String id) =>
      Deck.fromJson({...loadFixture('deck.json'), 'id': id, 'title': titles[id], 'card_count': held[id]!.length});

  void add(String id, String title, List<JsonMap> cards) {
    held[id] = cards;
    titles[id] = title;
  }

  @override
  Future<List<Deck>> decks() async => [for (final id in held.keys) _deck(id)];

  @override
  Future<JsonMap> exportForBackup(String deckId, {required bool media}) async {
    if (broken.contains(deckId)) throw const ApiException(statusCode: 500, code: 'internal', message: 'broken');
    if (!media) return _content(titles[deckId]!, held[deckId]!.take(5000).toList());
    onExport?.call();
    if (tooLarge.contains(deckId)) throw const ApiException(statusCode: 501, code: 'unsupported', message: 'too large');
    // 可移植内容包使用包内 ID，第一张卡片的是空字符串。
    final cards = [
      for (final (i, card) in held[deckId]!.indexed) {...card, 'id': i == 0 ? '' : '$i'},
    ];
    return {'version': '2.1', 'content': _content(titles[deckId]!, cards), 'media': <Object?>[]};
  }

  @override
  Future<Deck> importFromBackup(JsonMap pack, String requestId) async {
    requests.add(requestId);
    final title = asJsonMap(asJsonMap(pack['content'])['deck']).reqString('title');
    if (receipts[requestId] case final id?) {
      return Deck.fromJson({...loadFixture('deck.json'), 'id': id, 'title': title});
    }
    var id = 'new-$title';
    while (receipts.containsValue(id)) {
      id = '$id again';
    }
    receipts[requestId] = id;
    final cards = asJsonList(asJsonMap(pack['content'])['cards']).map(asJsonMap).toList();
    expect(cards.length, lessThanOrEqualTo(500));
    add(id, title, [
      for (final (i, card) in cards.indexed)
        {
          ...card,
          'id': '$id-$i',
          'revision': 1,
          'content': {
            'publication': 'published',
            'provenance': {'method': 'import', 'sources': <String>[], 'source_id': card['id']},
          },
        },
    ]);
    return _deck(id);
  }

  @override
  Future<DeckProgress> progress(String deckId) async => saved[deckId] ?? const DeckProgress(cardCount: 0, cards: []);

  @override
  Future<DeckProgressReceipt> restoreProgress(String deckId, DeckProgress progress) async {
    if (restoreFailures-- > 0) throw const NetworkException('offline');
    saved[deckId] = progress;
    return DeckProgressReceipt(restored: progress.cards.length, skipped: 0);
  }

  @override
  Future<List<LearnCard>> cards(String deckId, {int offset = 0, String query = ''}) async =>
      (held[deckId] ?? const <JsonMap>[]).skip(offset).take(50).map(LearnCard.fromJson).toList();

  @override
  Future<LearnCard> publish(LearnCard card, bool publish) async {
    if (publishFailures-- > 0) throw const NetworkException('offline');
    if (!publish) withdrawn.add(card.id);
    for (final cards in held.values) {
      final index = cards.indexWhere((held) => held['id'] == card.id);
      if (index < 0) continue;
      final content = {...asJsonMap(cards[index]['content']), 'publication': publish ? 'published' : 'draft'};
      cards[index] = {...cards[index], 'revision': card.revision + 1, 'content': content};
    }
    return card;
  }

  @override
  Future<StudyList> studyList() async => StudyList(
    decks: [
      for (final id in held.keys)
        StudyDeck(
          deckId: id,
          title: titles[id]!,
          inStudyList: !paused.contains(id),
          revision: chosen.contains(id) ? 1 : 0,
          totalCards: 0,
          dueCards: 0,
          newCards: 0,
        ),
    ],
  );

  @override
  Future<void> setStudyDeck(String deckId, StudyDeckCommand command) async {
    if (!command.inStudyList) paused.add(deckId);
  }
}

void main() {
  final now = DateTime.utc(2026, 12, 25, 12);
  Future<(List<String>, BackupSummary)> save(_Server server) async {
    final summary = BackupSummary();
    return (await StudyBackup(server).save(now, summary, (_) {}).toList(), summary);
  }

  test('decks, progress, drafts and paused decks arrive on another server', () async {
    final from = _Server()
      ..add('verbs', 'Verbs', [_card('c1'), _card('c2'), _card('c3', publication: 'draft')])
      ..add('nouns', 'Nouns', [_card('n1')])
      ..paused.add('nouns');
    from.saved['verbs'] = const DeckProgress(
      cardCount: 3,
      cards: [
        _reviewed,
        CardProgress(cardId: 'c1', position: 0, starred: true),
      ],
    );
    final (lines, summary) = await save(from);
    expect((summary.decks, summary.progressCards), (2, 1));
    expect(summary.failed, isEmpty);
    expect(lines, hasLength(3));

    final to = _Server();
    final steps = <BackupStep>[];
    final restored = await StudyBackup(to).restore(Stream.fromIterable(lines), steps.add);
    expect((restored.decks, restored.progressCards, restored.alreadyHere), (2, 2, 0));
    expect(steps.map((step) => (step.done, step.total, step.deck)), [(0, 2, 'Verbs'), (1, 2, 'Nouns')]);
    expect(to.saved['new-Verbs']!.cards.map((card) => card.cardId), ['', '1']);
    final card = to.saved['new-Verbs']!.cards.last;
    expect((card.cardId, card.position, card.due, card.starred), ('1', null, _reviewed.due, true));
    expect(to.withdrawn, ['new-Verbs-2']);
    expect(to.paused, {'new-Nouns'});
  });

  test('restoring twice adds nothing, and a retry reuses the same import', () async {
    final from = _Server()..add('verbs', 'Verbs', [_card('c1'), _card('c2')]);
    from.saved['verbs'] = const DeckProgress(cardCount: 2, cards: [_reviewed]);
    final (lines, _) = await save(from);
    final to = _Server()..restoreFailures = 1;
    await expectLater(StudyBackup(to).restore(Stream.fromIterable(lines), (_) {}), throwsA(isA<NetworkException>()));
    final again = await StudyBackup(to).restore(Stream.fromIterable(lines), (_) {});
    expect((again.decks, again.alreadyHere, again.progressCards), (0, 1, 1));
    expect(to.requests, hasLength(1));
    expect(to.requests.single.length, lessThanOrEqualTo(128));
  });

  test('a deck that is too large for its media is saved as text in parts', () async {
    final cards = [for (var i = 0; i < 501; i++) _card('c$i')];
    final from = _Server()
      ..add('big', 'Big', cards)
      ..tooLarge.add('big');
    from.saved['big'] = const DeckProgress(
      cardCount: 501,
      cards: [
        _reviewed,
        CardProgress(cardId: 'c500', position: 500, suspended: true),
      ],
    );
    final (lines, summary) = await save(from);
    expect(summary.withoutMedia, ['Big']);
    expect(lines, hasLength(3));
    final packs = lines.skip(1).map((line) => asJsonMap(jsonDecode(line))).toList();
    final decks = packs.map((entry) => asJsonMap(asJsonMap(asJsonMap(entry['pack'])['content'])['deck'])).toList();
    expect(decks.map((deck) => (deck['title'], deck['card_count'])), [('Big (1/2)', 500), ('Big (2/2)', 1)]);
    final progress = packs.map((entry) => DeckProgress.fromJson(asJsonMap(entry['progress']))).toList();
    expect(progress.map((deck) => deck.cards.single.cardId), ['c2', 'c500']);
    for (final key in ['"sha256"', '"tts"', '"bgm"']) {
      expect(lines.skip(1).any((line) => line.contains(key)), isFalse, reason: key);
    }
  });

  test('one broken deck does not stop the others', () async {
    final from = _Server()
      ..add('bad', 'Bad', [_card('c1')])
      ..add('good', 'Good', [_card('c2')])
      ..broken.add('bad');
    final (lines, summary) = await save(from);
    expect(summary.failed, ['Bad']);
    expect((summary.decks, lines.length), (1, 2));
  });

  test('a deck that changed while it was saved is read again', () async {
    final from = _Server()..add('verbs', 'Verbs', [_card('c1'), _card('c2'), _card('c3')]);
    from.saved['verbs'] = const DeckProgress(cardCount: 3, cards: [_reviewed]);
    from.onExport = () {
      from.onExport = null;
      from.held['verbs']!.removeAt(0);
      from.saved['verbs'] = DeckProgress(
        cardCount: 2,
        cards: [
          CardProgress.fromJson({..._reviewed.toJson(), 'position': 0}),
        ],
      );
    };
    final (lines, summary) = await save(from);
    expect(summary.progressCards, 1);
    expect(summary.failed, isEmpty);
    final entry = asJsonMap(jsonDecode(lines.last));
    expect(DeckProgress.fromJson(asJsonMap(entry['progress'])).cards.single.cardId, '');
    expect(asJsonList(asJsonMap(asJsonMap(entry['pack'])['content'])['cards']), hasLength(2));

    var count = 100;
    from.onExport = () => from.saved['verbs'] = DeckProgress(cardCount: count--, cards: const []);
    final (_, unstable) = await save(from);
    expect(unstable.decks, 0);
    expect(unstable.failed, ['Verbs']);
  });

  test('every card of a very large deck is saved', () async {
    final from = _Server()
      ..add('huge', 'Huge', [for (var i = 0; i < 5120; i++) _card('c$i')])
      ..tooLarge.add('huge');
    final (lines, _) = await save(from);
    final ids = [
      for (final line in lines.skip(1))
        for (final card in asJsonList(asJsonMap(asJsonMap(asJsonMap(jsonDecode(line))['pack'])['content'])['cards']))
          asJsonMap(card)['id'],
    ];
    expect(ids, [for (var i = 0; i < 5120; i++) 'c$i']);
  });

  test('long cards are split by size and part titles stay within the limit', () async {
    final from = _Server()
      ..add('long', 'L' * 200, [for (var i = 0; i < 5; i++) _card('c$i', text: 'x' * (2 * 1024 * 1024))])
      ..tooLarge.add('long');
    final (lines, _) = await save(from);
    expect(lines, hasLength(4));
    for (final line in lines.skip(1)) {
      expect(line.length, lessThan(8 * 1024 * 1024));
      final deck = asJsonMap(asJsonMap(asJsonMap(asJsonMap(jsonDecode(line))['pack'])['content'])['deck']);
      expect(deck.reqString('title').length, lessThanOrEqualTo(200));
      expect(deck.reqString('title'), endsWith('/3)'));
    }
  });

  test('another deck with the same name and size is not mistaken for the saved one', () async {
    final from = _Server()..add('unit', 'Unit 1', [_card('c1'), _card('c2')]);
    from.saved['unit'] = const DeckProgress(cardCount: 2, cards: [_reviewed]);
    final (lines, _) = await save(from);
    final to = _Server()
      ..add('other', 'Unit 1', [_card('x1'), _card('x2')])
      ..add('same', 'Unit 1', [_card('y2', text: 'front c2'), _card('y1', text: 'edited')]);
    to.held['same']![0]['front'] = from.held['unit']![1]['front'];
    final restored = await StudyBackup(to).restore(Stream.fromIterable(lines), (_) {});
    expect((restored.decks, restored.alreadyHere, to.requests.length), (0, 1, 0));
    // 进度落在内容相同的卡片上，不看顺序。
    expect(to.saved['same']!.cards.single.cardId, 'y2');

    to.held.remove('same');
    final imported = await StudyBackup(to).restore(Stream.fromIterable(lines), (_) {});
    expect((imported.decks, imported.alreadyHere), (1, 0));
    expect(to.saved.keys, isNot(contains('other')));
  });

  test('a deck saved in parts or changed since is found on the same server', () async {
    final server = _Server()
      ..add('big', 'B' * 200, [for (var i = 0; i < 501; i++) _sameText(_card('c$i'))])
      ..add('verbs', 'Verbs', [_card('v1'), _card('v2'), _card('v3')])
      ..tooLarge.add('big');
    server.saved['big'] = const DeckProgress(
      cardCount: 501,
      cards: [CardProgress(cardId: 'c500', position: 500, starred: true)],
    );
    final (lines, _) = await save(server);
    server.held['verbs']!
      ..removeAt(0)
      ..add(_card('v4'))
      ..add(_card('v5'));
    final restored = await StudyBackup(server).restore(Stream.fromIterable(lines), (_) {});
    expect((restored.decks, restored.alreadyHere, server.requests.length), (0, 3, 0));
    expect(server.saved['big']!.cards.single.cardId, 'c500');
    expect(server.held.keys, ['big', 'verbs']);
  });

  test('an interrupted restore finishes its drafts and paused decks the next time', () async {
    final from = _Server()
      ..add('verbs', 'Verbs', [_card('c1'), _card('c2', publication: 'draft')])
      ..paused.add('verbs');
    final (lines, _) = await save(from);
    final to = _Server()..publishFailures = 1;
    await expectLater(StudyBackup(to).restore(Stream.fromIterable(lines), (_) {}), throwsA(isA<NetworkException>()));
    expect([...to.withdrawn, ...to.paused], isEmpty);
    final again = await StudyBackup(to).restore(Stream.fromIterable(lines), (_) {});
    expect(again.alreadyHere, 1);
    expect([...to.withdrawn, ...to.paused], ['new-Verbs-1', 'new-Verbs']);

    // 之后自己发布的卡片和重新加入的卡组不再改动。
    await to.publish(LearnCard.fromJson(to.held['new-Verbs']![1]), true);
    to
      ..paused.clear()
      ..chosen.add('new-Verbs')
      ..withdrawn.clear();
    await StudyBackup(to).restore(Stream.fromIterable(lines), (_) {});
    expect([...to.withdrawn, ...to.paused], isEmpty);
  });

  test('a deck deleted after it was restored can be restored again', () async {
    final from = _Server()..add('verbs', 'Verbs', [_card('c1')]);
    final (lines, _) = await save(from);
    final to = _Server();
    await StudyBackup(to).restore(Stream.fromIterable(lines), (_) {});
    to.held.clear();
    final again = await StudyBackup(to).restore(Stream.fromIterable(lines), (_) {});
    expect((again.decks, again.failed.length), (1, 0));
    expect(to.held.keys, ['new-Verbs again']);
  });

  test('cards move without progress when the server cannot give it', () async {
    final from = _Server(supportsProgress: false)..add('verbs', 'Verbs', [_card('c1')]);
    final (lines, _) = await save(from);
    final restored = await StudyBackup(_Server()).restore(Stream.fromIterable(lines), (_) {});
    expect((restored.decks, restored.progressCards), (1, 0));
  });

  test('other files and newer backups are refused before anything changes', () async {
    final to = _Server();
    for (final (lines, newer) in [
      (<String>[], false),
      (['not json'], false),
      (['{"version":"2.1","content":{}}'], false),
      (['{"memoswish_backup":1}', '{"pack":3}'], false),
      (['{"memoswish_backup":2}'], true),
    ]) {
      await expectLater(
        StudyBackup(to).restore(Stream.fromIterable(lines), (_) {}),
        throwsA(isA<BackupUnreadable>().having((error) => error.newer, 'newer', newer)),
      );
    }
    expect(to.held, isEmpty);
  });
}
