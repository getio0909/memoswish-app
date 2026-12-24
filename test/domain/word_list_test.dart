import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/domain/domain.dart';

void main() {
  test('one card per line accepts tabs, double colons and spaced dashes', () {
    final list = parseWordList(
      'serendipity\t意外之喜\r\n'
      '- well-known :: 众所周知\n'
      '2. ubiquitous — found everywhere\n'
      '\n'
      'ephemeral - short-lived - fleeting',
    );
    expect(list.entries, [
      (front: 'serendipity', back: '意外之喜'),
      (front: 'well-known', back: '众所周知'),
      (front: 'ubiquitous', back: 'found everywhere'),
      (front: 'ephemeral', back: 'short-lived - fleeting'),
    ]);
    expect(list.skipped, 0);
  });

  test('question and answer pairs keep several lines and end at a blank line', () {
    final list = parseWordList(
      'Q: What does FSRS stand for?\n\nA: Free Spaced\nRepetition Scheduler\n\n问：一\n答：二\nQ: open',
    );
    expect(list.entries, [
      (front: 'What does FSRS stand for?', back: 'Free Spaced\nRepetition Scheduler'),
      (front: '一', back: '二'),
    ]);
    expect(list.skipped, 1);
  });

  test('lines without a back are counted instead of imported', () {
    final list = parseWordList('Chapter 1\nterm ::\n:: meaning\nwell-known');
    expect(list.entries, isEmpty);
    expect(list.skipped, 4);
    final blank = parseWordList(' \n\n');
    expect(blank.entries, isEmpty);
    expect(blank.skipped, 0);
  });

  test('the pack matches the portable import contract', () {
    var next = 0;
    final long = 'x' * 201;
    final pack = wordListPack(
      [(front: 'term', back: 'meaning'), (front: long, back: 'first\nsecond')],
      title: 'Words',
      language: 'en-US',
      newId: () => 'id-${next++}',
      now: DateTime.utc(2026, 12, 24),
    );
    final content = pack.content;
    expect((pack.version, content.version, content.deck.cardCount), ('2.0', '1.0', 2));
    expect(content.cards.map((card) => (card.id, card.deckId)), [('id-1', 'id-0'), ('id-2', 'id-0')]);
    expect(content.cards.first.front.toJson(), const CardFace(title: 'term').toJson());
    final second = content.cards.last;
    expect(second.front.title.runes.length, 200);
    expect(second.front.primaryText, long);
    expect((second.back.title, second.back.primaryText), ('first', 'first\nsecond'));
    expect(PortableDeckPack.fromJson(pack.toJson()).toJson(), pack.toJson());
  });
}
