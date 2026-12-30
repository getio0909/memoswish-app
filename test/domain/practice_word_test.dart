import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/domain/domain.dart';

LearnCard _card(CardFace front, CardFace back, {String language = 'zh-CN'}) => LearnCard(
  id: 'card',
  deckId: 'deck',
  language: language,
  front: front,
  back: back,
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
);

PracticeWord? _word(
  String front,
  String back, {
  String? lang,
  String? backLang,
  String? subtitle,
  String interface = 'zh',
  String? chosen,
  String language = 'zh-CN',
}) => practiceWord(
  _card(
    CardFace(title: front, titleLang: lang, subtitle: subtitle),
    CardFace(title: back, titleLang: backLang),
    language: language,
  ),
  interface: interface,
  chosen: chosen,
);

void main() {
  test('the side in the language being learned is the word', () {
    final marked = _word('house', '房子', lang: 'en-US', subtitle: '/haʊs/')!;
    expect((marked.text, marked.language, marked.meaning, marked.reading), ('house', 'en-US', '房子', '/haʊs/'));
    // 反过来问的卡片，词在背面。
    final reversed = _word('房子', 'house', lang: 'zh-CN', backLang: 'en-US')!;
    expect((reversed.text, reversed.meaning), ('house', '房子'));
    // 没有标记时看文字。
    expect(_word('serendipity', '意外发现')!.language, 'en-US');
    expect(_word('noon', '中午', interface: 'en', language: 'en')!.text, '中午');
    expect(_word('食べる', '吃')!.language, 'ja');
    expect(_word('학교', '学校')!.language, 'ko');
  });

  test('cards that are not about a language are left out', () {
    expect(_word('光合作用是什么？', '植物把光变成养分'), isNull);
    expect(_word('How do I unpack an archive?', 'tar -xzf file', interface: 'en', language: 'en'), isNull);
    expect(_word('', ''), isNull);
    expect(_word('The bank is ____ the two shops', '在……之间', lang: 'en-US'), isNull);
    expect(_word('word ' * 20, '很长的句子', lang: 'en-US'), isNull);
    expect(_word('42', '四十二', lang: 'en-US'), isNull);
    // 标了语言，但两面都是学习者自己的语言。
    expect(_word('光合作用', '植物把光变成养分', lang: 'zh-CN'), isNull);
    // 命令、状态码和代码不是外语词。
    expect(_word('docker ps -a', '列出全部容器'), isNotNull);
    expect(_word('git commit --amend=x', '修改上一次提交'), isNull);
    expect(_word('404', '未找到'), isNull);
    expect(_word('HTTP/2', '多路复用'), isNull);
    final command = _card(
      const CardFace(title: 'docker container rm'),
      const CardFace(
        title: '移除容器',
        blocks: [CodeBlock(source: 'docker container rm -f', language: 'shell')],
      ),
    );
    expect(practiceWord(command, interface: 'zh'), isNull);
    expect(practiceWord(command, interface: 'zh', chosen: 'en-US')!.text, 'docker container rm');
  });

  test('two sides in the same script need the learner to choose', () {
    expect(_word('madrugar', 'to get up early', interface: 'en', language: 'en'), isNull);
    final card = _card(
      const CardFace(title: 'madrugar'),
      const CardFace(title: 'to get up early'),
      language: 'en',
    );
    expect(mayBeWord(card, 'en'), isTrue);
    final chosen = _word('madrugar', 'to get up early', interface: 'en', chosen: 'es-ES')!;
    expect((chosen.text, chosen.language), ('madrugar', 'es-ES'));
    // 选过的语言优先于卡片上的标记。
    final british = _word('house', '房子', lang: 'en-US', chosen: 'en-GB')!;
    expect((british.language, british.sourceLanguage), ('en-GB', 'en-US'));
    // 两面都是拉丁字母时先看标记，没有标记的一面其次。
    expect(_word('house', 'la casa', lang: 'en-US', backLang: 'es-MX', chosen: 'es-ES')!.text, 'la casa');
    expect(_word('house', 'la casa', lang: 'en-US', chosen: 'es-ES')!.text, 'la casa');
    expect(mayBeWord(_card(const CardFace(title: '问'), const CardFace(title: '答')), 'zh'), isFalse);
  });

  test('notes beside the word are not part of what to write', () {
    expect(_word('**house** (n.)', '房子', lang: 'en-US')!.text, 'house');
    expect(_word('house /haʊs/', '房子', lang: 'en-US')!.text, 'house');
    expect(_word('house /haʊs/', '房子', lang: 'en-US')!.reading, '/haʊs/');
    expect(_word('colour / color', '颜色', lang: 'en-GB')!.answers, ['colour', 'color']);
    expect(_word('look  after', '照顾', lang: 'en-US')!.text, 'look after');
    expect(_word('noon', '中午', interface: 'en', language: 'en')!.source, '中午');
  });

  test('a meaning that gives the word away is not shown', () {
    expect(_word('the', 'the 表示特指', lang: 'en-US')!.meaning, isNull);
    expect(_word('the', '表示特指', lang: 'en-US')!.meaning, '表示特指');
  });
}
