import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/domain/domain.dart';

void main() {
  test('CSV files keep quoted commas, quotes and line breaks and skip a header', () {
    final list = parseDelimitedList(
      '\uFEFFFront,Back,Example\r\n"a ""b""","one, two","line 1\nline 2"\r\n,missing front\r\n\r\nlast,row',
    );
    expect(list.entries, [(front: 'a "b"', back: 'one, two\nline 1\nline 2'), (front: 'last', back: 'row')]);
    expect(list.skipped, 1);
    expect(parseDelimitedList('uno;one, 1\ndos;two').entries.first, (front: 'uno', back: 'one, 1'));
  });

  test('the separator is chosen from whole rows outside quotes', () {
    for (final (text, entries) in [
      ('"a;b",c\n"d;e",f', [(front: 'a;b', back: 'c'), (front: 'd;e', back: 'f')]),
      ('one,first; or single\ntwo,second', [(front: 'one', back: 'first; or single'), (front: 'two', back: 'second')]),
      (
        'whisk - a tool, for eggs\npan - a dish\npot - a dish',
        [(front: 'whisk', back: 'a tool, for eggs'), (front: 'pan', back: 'a dish'), (front: 'pot', back: 'a dish')],
      ),
    ]) {
      expect(parseDelimitedList(text).entries, entries, reason: text);
    }
  });

  test('cards that start with # are kept and HTML characters are decoded once', () {
    expect(parseDelimitedList('#hash: a sign,pound\nb,c').entries.first, (front: '#hash: a sign', back: 'pound'));
    final list = parseDelimitedList(
      '#separator:tab\n#html:true\n#columns:Front\tBack\ncaf&#233;\tit&#x27;s &amp;lt; &#0; &unknown;\n',
    );
    expect(list.entries, [(front: 'café', back: "it's &lt; &#0; &unknown;")]);
  });

  test('numbered parts of a long title stay within the limit', () {
    var next = 0;
    final packs = wordListPacks(
      List.filled(501, (front: 'a', back: 'b')),
      title: 'é' * 200,
      language: 'fr',
      newId: () => 'id-${next++}',
      now: DateTime.utc(2026, 12, 25),
    );
    expect(packs.map((pack) => pack.content.deck.title.runes.length), [200, 200]);
    expect(packs.last.content.deck.title, endsWith('é (2/2)'));
  });

  test('Anki text exports follow their directives', () {
    final list = parseDelimitedList(
      '#separator:tab\n#html:true\n#deck column:1\n#tags column:4\n'
      'Spanish\t<b>hola</b>\thello<br>hi &amp; hey\tgreeting\n',
    );
    expect(list.entries, [(front: 'hola', back: 'hello\nhi & hey')]);
  });

  test('text without columns is read like a pasted list', () {
    expect(parseDelimitedList('whisk :: 打蛋器').entries, [(front: 'whisk', back: '打蛋器')]);
    expect(parseDelimitedList('').entries, isEmpty);
  });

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

  test('lists without a standard separator split where the language changes or at a colon', () {
    for (final (line, front, back) in [
      ('apple 苹果', 'apple', '苹果'),
      ('take off 起飞；脱下', 'take off', '起飞；脱下'),
      ('banana: 香蕉', 'banana', '香蕉'),
      ('cherry, 樱桃', 'cherry', '樱桃'),
      ('date=枣', 'date', '枣'),
      ('fig：无花果', 'fig', '无花果'),
      ('grape-葡萄', 'grape', '葡萄'),
      ('abandon v. 放弃', 'abandon', 'v. 放弃'),
      ('record n. & v. 记录', 'record', 'n. & v. 记录'),
      ('苹果 apple', '苹果', 'apple'),
      ('食べる to eat', '食べる', 'to eat'),
      ('capital of France: Paris', 'capital of France', 'Paris'),
      ('hola = hello', 'hola', 'hello'),
    ]) {
      final list = parseWordList(line);
      expect(list.entries, [(front: front, back: back)], reason: line);
      expect(list.skipped, 0, reason: line);
    }
    for (final line in ['apple', 'AA制', '苹果', 'https://example.com', '12:30', 'Hello, how are you?']) {
      final list = parseWordList(line);
      expect(list.entries, isEmpty, reason: line);
      expect(list.skipped, 1, reason: line);
    }
    final mixed = parseWordList('Unit 1 水果\napple - 苹果\npear - 梨');
    expect(mixed.entries.map((entry) => entry.front), ['apple', 'pear']);
    expect(mixed.skipped, 1);
    expect(parseWordList('apple 苹果\npear - 梨\nplum 李子').entries.map((e) => e.front), ['apple', 'pear', 'plum']);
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
