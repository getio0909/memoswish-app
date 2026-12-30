/// 从学习卡片里找出可以听写和跟读的词。
library;

import 'dart:math' as math;

import 'entities/card.dart';

class PracticeWord {
  const PracticeWord({
    required this.card,
    required this.text,
    required this.source,
    required this.sourceLanguage,
    required this.language,
    required this.answers,
    this.audio,
    this.reading,
    this.meaning,
  });

  final LearnCard card;

  /// 去掉音标、词性等注释后的词或句子。
  final String text;

  /// 卡片上的原文，朗读时用来找对应的录音。
  final String source;

  /// 卡片上注明的语言；[language] 可能是学习者另外指定的。
  final String sourceLanguage;
  final String language;

  /// 都算写对的写法，第一个就是 [text]。
  final List<String> answers;
  final AssetRef? audio;

  /// 卡片上写的音标或拼音。
  final String? reading;

  /// 另一面的解释；里面出现这个词时不提供，免得泄露答案。
  final String? meaning;
}

/// 字数再多就不适合手写和逐音核对。
const practiceMaxLength = 48;

final _latin = RegExp(r'\p{Script=Latin}', unicode: true);
final _han = RegExp(r'\p{Script=Han}', unicode: true);
final _kana = RegExp(r'[\p{Script=Hiragana}\p{Script=Katakana}]', unicode: true);
final _hangul = RegExp(r'\p{Script=Hangul}', unicode: true);
final _letter = RegExp(r'\p{L}', unicode: true);
final _brackets = RegExp(r'\([^()]*\)|（[^（）]*）|\[[^\[\]]*\]|【[^【】]*】|〔[^〔〕]*〕');
final _phonetic = RegExp(r'/[^/\s][^/]*/|\[[^\[\]]+\]');
final _toned = RegExp('[āáǎàēéěèīíǐìōóǒòūúǔùǖǘǚǜ]', caseSensitive: false);

String _primary(String tag) {
  final first = tag.toLowerCase().split(RegExp('[-_]')).first;
  return first == 'cmn' || first == 'yue' ? 'zh' : first;
}

/// 这段文字可能是哪种语言写的；[language] 只看文字，分不清英语和西班牙语。
bool _writtenIn(String text, String language) => switch (_primary(language)) {
  'zh' => _han.hasMatch(text) && !_kana.hasMatch(text),
  'ja' => _kana.hasMatch(text) || _han.hasMatch(text),
  'ko' => _hangul.hasMatch(text),
  final tag when _otherScripts.contains(tag) => _letter.hasMatch(text) && !_latin.hasMatch(text),
  _ => _latin.hasMatch(text) && !_han.hasMatch(text) && !_kana.hasMatch(text) && !_hangul.hasMatch(text),
};
const _otherScripts = {
  'ru', 'uk', 'bg', 'sr', 'mk', 'be', 'kk', 'mn', 'el', 'ar', 'fa', 'ur', 'he', 'yi', 'hi', 'mr', 'ne', 'bn', 'ta', //
  'te', 'kn', 'ml', 'gu', 'pa', 'th', 'lo', 'km', 'my', 'ka', 'hy', 'am',
};

/// [chosen] 是学习者为这个卡组指定的语言，优先于卡片上的标记；[interface] 是界面语言，也就是学习者已经会的语言。
///
/// 找不到时返回 null：两面都是同一种文字、又没有注明语言的卡片，多半不是在学语言。
PracticeWord? practiceWord(LearnCard card, {required String interface, String? chosen}) {
  final faces = [card.front, card.back];
  (CardFace, String)? found;
  if (chosen != null) {
    bool marked(CardFace face) => face.titleLang != null && _primary(face.titleLang!) == _primary(chosen);
    // 英语和西班牙语只看文字分不开，先看标记，再看没有标记的一面。
    final face =
        faces.where(marked).firstOrNull ??
        faces.where((face) => face.titleLang == null && _writtenIn(face.title, chosen)).firstOrNull ??
        faces.where((face) => _writtenIn(face.title, chosen)).firstOrNull;
    if (face != null) found = (face, chosen);
  } else {
    final tagged = [
      for (final face in faces)
        if (face.titleLang case final language? when !const {'und', 'mul', 'zxx', 'mis'}.contains(_primary(language)))
          (face, language),
    ];
    found =
        tagged.where((side) => _primary(side.$2) != _primary(interface)).firstOrNull ??
        // 界面也用要学的语言：另一面是别的文字时，标记的这一面仍是要学的词。
        tagged.where((side) => !_writtenIn(_body(_across(card, side.$1)), side.$2)).firstOrNull ??
        (_technical(card) ? null : _guess(card, interface));
  }
  if (found == null) return null;
  final (face, language) = found;
  final answers = _answers(face.title);
  if (answers.isEmpty) return null;
  final text = answers.first;
  // 挖空的句子和问句题面没有一个确定的词可写。
  if (text.runes.length > practiceMaxLength || RegExp('__|…').hasMatch(face.title)) return null;
  final other = _across(card, face);
  final meaning = _plain(_body(other)).split('\n').first.trim();
  final hidden = meaning.toLowerCase().contains(text.toLowerCase());
  return PracticeWord(
    card: card,
    text: text,
    source: face.title,
    language: language,
    sourceLanguage: face.titleLang ?? language,
    answers: answers,
    audio: face.titlePronunciationAudio,
    reading: _reading(face, language),
    meaning: meaning.isEmpty || hidden ? null : meaning,
  );
}

/// 两面都像一个词，却看不出是哪种语言：界面文字和要学的词都用拉丁字母时会这样。
bool mayBeWord(LearnCard card, String interface) {
  final front = card.front.title.trim();
  final back = card.back.title.trim();
  return front.isNotEmpty &&
      back.isNotEmpty &&
      math.max(front.runes.length, back.runes.length) <= practiceMaxLength &&
      !_technical(card) &&
      [front, back].every((title) => _writtenIn(title, interface)) &&
      _latin.hasMatch(front);
}

CardFace _across(LearnCard card, CardFace face) => identical(face, card.front) ? card.back : card.front;

String _body(CardFace face) => face.title.trim().isNotEmpty ? face.title : face.primaryText;

/// 命令、公式和问答里的拉丁字母不是要学的外语。
bool _technical(LearnCard card) =>
    const {'code', 'formula', 'qa'}.contains(card.template) ||
    [...card.front.blocks, ...card.back.blocks].any((block) => block is CodeBlock || block is MathBlock);

/// 没有注明语言时看两面的文字：不是界面语言的那一面是要学的词。
(CardFace, String)? _guess(LearnCard card, String interface) {
  final front = _body(card.front);
  final back = _body(card.back);
  final known = _primary(interface);
  for (final (face, text, against) in [(card.front, front, back), (card.back, back, front)]) {
    if (_writtenIn(text, known) || !_writtenIn(against, known)) continue;
    final declared = _primary(card.language);
    if (declared != known && _writtenIn(text, declared)) return (face, card.language);
    if (_kana.hasMatch(text)) return (face, 'ja');
    if (_hangul.hasMatch(text)) return (face, 'ko');
    if (_han.hasMatch(text)) return (face, 'zh-CN');
    // 拉丁字母有很多语言；界面是中文时绝大多数是英语，别的情况问一句。
    if (known == 'zh' && _writtenIn(text, 'en') && _words.hasMatch(text)) return (face, 'en-US');
  }
  return null;
}

final _words = RegExp(r"^[\p{L}\p{M}\s'’.,!?*()（）;；\-]+$", unicode: true);

String _plain(String text) => text.replaceAll(RegExp(r'[*_`~]{1,3}(?=\S)|(?<=\S)[*_`~]{1,3}'), '');

/// 去掉音标和括号里的注释；「colour / color」这样并列的写法都算对。
List<String> _answers(String title) {
  var text = _plain(title).replaceAll('\n', ' ');
  final bare = text.replaceAll(_brackets, ' ').replaceAll(RegExp(r'(?<=\s)/[^/\s][^/]*/'), ' ');
  if (_letter.hasMatch(bare)) text = bare;
  // 句尾的标点不念也不必写。
  String clean(String part) => part.replaceAll(RegExp(r'\s+'), ' ').trim();
  return {
    for (final part in text.split(RegExp(r'\s+/\s+|[;；|]|(?<=\p{L})/(?=\p{L})', unicode: true)))
      if (_letter.hasMatch(part)) clean(part),
  }.toList();
}

String? _reading(CardFace face, String language) {
  final subtitle = face.subtitle?.trim();
  final written = [
    ?subtitle,
    ?_phonetic.firstMatch(face.title)?.group(0),
  ].where((text) => _phonetic.hasMatch(text) || (_primary(language) == 'zh' && _toned.hasMatch(text)));
  final reading = written.firstOrNull;
  return reading == null || reading.runes.length > practiceMaxLength * 2 ? null : reading;
}
