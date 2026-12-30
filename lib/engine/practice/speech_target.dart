/// 一段文字该怎么读：英语查发音词典，汉字查拼音，得到语音模型认识的音。
library;

import 'dart:math' as math;

enum SpeechLanguage {
  english,
  mandarin;

  /// 模型只会普通话和英语；粤语等其他语言返回 null。
  static SpeechLanguage? of(String language) {
    final parts = language.toLowerCase().split(RegExp('[-_]'));
    return switch (parts.first) {
      'en' => english,
      'cmn' => mandarin,
      'zh' when !parts.contains('hk') && !parts.contains('mo') && !parts.contains('yue') => mandarin,
      _ => null,
    };
  }
}

/// 一种读法。[shown] 给人看：英语是国际音标，汉语是拼音；[variants] 是同样算对的其他读法，如变调和轻声。
class SpokenReading {
  const SpokenReading(this.tokens, this.shown, {this.variants = const []});
  final List<String> tokens;
  final String shown;
  final List<List<String>> variants;
}

/// 一个英语单词或一个汉字，[readings] 至少一种，常用的在前。
class SpokenUnit {
  const SpokenUnit(this.text, this.readings);
  final String text;
  final List<SpokenReading> readings;
}

class SpokenTarget {
  const SpokenTarget(this.language, this.units);
  final SpeechLanguage language;
  final List<SpokenUnit> units;
}

/// 发音词典。两份词表都按行存放，行首是词，用换行定位，不必整个拆开。
class SpeechLexicon {
  const SpeechLexicon({required this.english, required this.pinyin});

  final String english;
  final String pinyin;

  /// 音太多时逐个音核对没有意义，也太慢。
  static const maxSounds = 60;

  /// 有词典里没有的词、或夹着别的文字时返回 null。[pinyin] 是卡片上写的读音，用来确定多音字。
  SpokenTarget? target(String text, SpeechLanguage language, {String? pinyin}) {
    final units = language == SpeechLanguage.english ? _english(text) : _mandarin(text, pinyin);
    if (units == null || units.isEmpty) return null;
    final sounds = units.fold(0, (sum, unit) => sum + unit.readings.first.tokens.length);
    return sounds > maxSounds ? null : SpokenTarget(language, units);
  }

  static String? _line(String list, String word) {
    final at = list.indexOf('\n$word ');
    if (at < 0) return null;
    final start = at + word.length + 2;
    return list.substring(start, list.indexOf('\n', start));
  }

  List<SpokenUnit>? _english(String text) {
    final units = <SpokenUnit>[];
    for (final word in text.replaceAll(RegExp('[’‘]'), "'").split(RegExp(r'[\s\-–—/]+'))) {
      final bare = word.replaceAll(RegExp(r'^[^\p{L}\p{N}]+|[^\p{L}\p{N}]+$', unicode: true), '');
      if (bare.isEmpty) continue;
      final line = _line(english, bare.toLowerCase());
      if (line == null) return null;
      units.add(
        SpokenUnit(bare, [
          for (final code in line.split(' '))
            () {
              final tokens = _phones(code);
              return SpokenReading(tokens, ipaOf(tokens));
            }(),
        ]),
      );
    }
    return units;
  }

  static List<String> _phones(String code) {
    final tokens = <String>[];
    for (final unit in code.codeUnits) {
      if (unit < 0x41) {
        tokens.last = '${englishPhone(tokens.last)}${String.fromCharCode(unit)}';
      } else {
        final phone = _phoneOrder[unit - 0x41];
        tokens.add(_ipa[phone]!.vowel ? '${phone}0' : phone);
      }
    }
    return tokens;
  }

  List<SpokenUnit>? _mandarin(String text, String? given) {
    final characters = <String>[];
    for (final rune in text.runes) {
      final character = String.fromCharCode(rune);
      if ((rune >= 0x3400 && rune <= 0x9FFF) || rune == 0x3007) {
        characters.add(character);
      } else if (RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(character)) {
        return null;
      }
    }
    final usual = List<String?>.filled(characters.length, null);
    for (var at = 0; at < characters.length; at++) {
      for (var length = math.min(4, characters.length - at); length >= 2; length--) {
        final line = _line(pinyin, characters.sublist(at, at + length).join());
        if (line == null) continue;
        usual.setAll(at, line.split(' '));
        at += length - 1;
        break;
      }
    }
    final options = <List<String>>[];
    for (final (index, character) in characters.indexed) {
      final line = _line(pinyin, character);
      // 词表里有的词读音已经确定，其余的多音字几种常用读法都算对。
      final known = usual[index];
      final all = (known != null ? [known] : line?.split(',').take(3) ?? const <String>[])
          .where((syllable) => pinyinTokens(syllable) != null)
          .toList();
      if (all.isEmpty) return null;
      options.add(all);
    }
    final written = given == null ? null : _matchPinyin(options, given);
    final spoken = [for (var i = 0; i < options.length; i++) written?[i] ?? options[i].first];
    return [
      for (final (index, character) in characters.indexed)
        SpokenUnit(character, [
          for (final syllable in written == null ? options[index] : [written[index]])
            SpokenReading(
              pinyinTokens(syllable)!,
              syllable,
              variants: _variants(character, syllable, index, index + 1 < spoken.length ? spoken[index + 1] : null),
            ),
        ]),
    ];
  }

  /// 卡片上的拼音可能连写，也可能标了变调；逐字对上才采用。
  static List<String>? _matchPinyin(List<List<String>> options, String given) {
    final text = given.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{M}]', unicode: true), '');
    List<String>? match(int index, int at) {
      if (index == options.length) return at == text.length ? const [] : null;
      for (final syllable in options[index]) {
        if (!text.startsWith(syllable, at)) continue;
        final rest = match(index + 1, at + syllable.length);
        if (rest != null) return [syllable, ...rest];
      }
      // 「好」这样只差声调的多音字，先找声调完全一样的，找不到才当作变调或没标声调。
      for (final syllable in options[index]) {
        final (plain, _) = pinyinTone(syllable);
        for (final candidate in {plain, for (var t = 1; t <= 4; t++) withTone(plain, t)}) {
          if (!text.startsWith(candidate, at)) continue;
          final rest = match(index + 1, at + candidate.length);
          if (rest != null) return [syllable, ...rest];
        }
      }
      return null;
    }

    return text.isEmpty ? null : match(0, 0);
  }

  static List<List<String>> _variants(String character, String syllable, int index, String? next) {
    final (plain, tone) = pinyinTone(syllable);
    final following = next == null ? 0 : pinyinTone(next).$2;
    final tones = {
      if (tone == 3 && following == 3) 2,
      if (character == '不') ...[2, 4],
      if (character == '一') ...[1, 2, 4],
      if (tone == 0) ...[1, 2, 3, 4],
      if (index > 0) 0,
    }..remove(tone);
    return [
      for (final other in tones) ?pinyinTokens(withTone(plain, other)),
      // 儿化时「儿」并进前一个字。
      if (character == '儿' && index > 0) const [],
    ];
  }
}

const _initials = [
  'zh',
  'ch',
  'sh',
  'b',
  'p',
  'm',
  'f',
  'd',
  't',
  'n',
  'l',
  'g',
  'k',
  'h',
  'j',
  'q',
  'x',
  'r',
  'z',
  'c',
  's',
  'y',
  'w', //
];

/// 声母和韵母；没有声母时只有一项。模型里没有的音节返回 null。
List<String>? pinyinTokens(String syllable) {
  for (final initial in _initials) {
    if (syllable.startsWith(initial) && syllable.length > initial.length) {
      final rest = syllable.substring(initial.length);
      return mandarinFinals.contains(rest) ? [initial, rest] : null;
    }
  }
  return mandarinFinals.contains(syllable) ? [syllable] : null;
}

const mandarinInitials = _initials;

/// 语音模型认识的韵母，带声调。
final Set<String> mandarinFinals = {
  for (final plain in const [
    'a', 'ai', 'an', 'ang', 'ao', 'e', 'ei', 'en', 'eng', 'er', 'i', 'ia', 'ian', 'iang', 'iao', 'ie', 'in', 'ing', //
    'iong', 'iu', 'o', 'ong', 'ou', 'u', 'ua', 'uai', 'uan', 'uang', 'ue', 'ui', 'un', 'uo', 'ü', 'üe', //
  ])
    for (var tone = 0; tone <= 4; tone++)
      if (!_missingFinals.contains(withTone(plain, tone))) withTone(plain, tone),
};
const _missingFinals = {'iong', 'ēr', 'ü', 'üe', 'ǖ', 'üē', 'üé'};

const _marks = {'a': 'āáǎà', 'e': 'ēéěè', 'i': 'īíǐì', 'o': 'ōóǒò', 'u': 'ūúǔù', 'ü': 'ǖǘǚǜ'};
final _unmarked = {
  for (final MapEntry(:key, :value) in _marks.entries)
    for (var tone = 0; tone < 4; tone++) value[tone]: (key, tone + 1),
};

/// 去掉声调，另给出是第几声；轻声是 0。
(String, int) pinyinTone(String syllable) {
  for (var i = 0; i < syllable.length; i++) {
    if (_unmarked[syllable[i]] case (final plain, final tone)?) {
      return (syllable.replaceRange(i, i + 1, plain), tone);
    }
  }
  return (syllable, 0);
}

/// 按拼音规则标调：有 a、e 标在上面，ou 标 o，其余标最后一个元音。
String withTone(String plain, int tone) {
  if (tone == 0) return plain;
  var at = plain.indexOf(RegExp('[ae]'));
  if (at < 0) at = plain.indexOf('ou');
  if (at < 0) at = plain.lastIndexOf(RegExp('[iouü]'));
  return at < 0 ? plain : plain.replaceRange(at, at + 1, _marks[plain[at]]![tone - 1]);
}

const _phoneOrder = [
  'AA', 'AE', 'AH', 'AO', 'AW', 'AY', 'B', 'CH', 'D', 'DH', 'EH', 'ER', 'EY', 'F', 'G', 'HH', 'IH', 'IY', 'JH', //
  'K', 'L', 'M', 'N', 'NG', 'OW', 'OY', 'P', 'R', 'S', 'SH', 'T', 'TH', 'UH', 'UW', 'V', 'W', 'Y', 'Z', 'ZH', //
];

const Map<String, ({String symbol, bool vowel})> _ipa = {
  'AA': (symbol: 'ɑ', vowel: true),
  'AE': (symbol: 'æ', vowel: true),
  'AH': (symbol: 'ʌ', vowel: true),
  'AO': (symbol: 'ɔ', vowel: true),
  'AW': (symbol: 'aʊ', vowel: true),
  'AY': (symbol: 'aɪ', vowel: true),
  'B': (symbol: 'b', vowel: false),
  'CH': (symbol: 'tʃ', vowel: false),
  'D': (symbol: 'd', vowel: false),
  'DH': (symbol: 'ð', vowel: false),
  'EH': (symbol: 'e', vowel: true),
  'ER': (symbol: 'ɜr', vowel: true),
  'EY': (symbol: 'eɪ', vowel: true),
  'F': (symbol: 'f', vowel: false),
  'G': (symbol: 'ɡ', vowel: false),
  'HH': (symbol: 'h', vowel: false),
  'IH': (symbol: 'ɪ', vowel: true),
  'IY': (symbol: 'i', vowel: true),
  'JH': (symbol: 'dʒ', vowel: false),
  'K': (symbol: 'k', vowel: false),
  'L': (symbol: 'l', vowel: false),
  'M': (symbol: 'm', vowel: false),
  'N': (symbol: 'n', vowel: false),
  'NG': (symbol: 'ŋ', vowel: false),
  'OW': (symbol: 'oʊ', vowel: true),
  'OY': (symbol: 'ɔɪ', vowel: true),
  'P': (symbol: 'p', vowel: false),
  'R': (symbol: 'r', vowel: false),
  'S': (symbol: 's', vowel: false),
  'SH': (symbol: 'ʃ', vowel: false),
  'T': (symbol: 't', vowel: false),
  'TH': (symbol: 'θ', vowel: false),
  'UH': (symbol: 'ʊ', vowel: true),
  'UW': (symbol: 'u', vowel: true),
  'V': (symbol: 'v', vowel: false),
  'W': (symbol: 'w', vowel: false),
  'Y': (symbol: 'j', vowel: false),
  'Z': (symbol: 'z', vowel: false),
  'ZH': (symbol: 'ʒ', vowel: false),
};

final List<String> englishVowels = [
  for (final e in _ipa.entries)
    if (e.value.vowel) e.key,
];
final List<String> englishConsonants = [
  for (final e in _ipa.entries)
    if (!e.value.vowel) e.key,
];

/// 去掉重音数字。
String englishPhone(String token) => token.replaceAll(RegExp(r'\d$'), '');

/// 单个音的国际音标；非重读的 AH 是 ə。
String ipaSymbol(String token) => switch (token) {
  'AH0' => 'ə',
  'ER0' => 'ər',
  _ => _ipa[englishPhone(token)]!.symbol,
};

/// 整个词的音标；重音记在重读音节的辅音之前。
String ipaOf(List<String> tokens) {
  final marks = <int, String>{};
  final syllables = tokens.where((t) => _ipa[englishPhone(t)]!.vowel).length;
  if (syllables > 1) {
    final main = tokens.indexWhere((t) => t.endsWith('1'));
    for (final (index, token) in tokens.indexed) {
      // 次重音只在主重音之前才影响读法。
      final stress = index == main
          ? 'ˈ'
          : token.endsWith('2') && index < main
          ? 'ˌ'
          : null;
      if (stress != null) marks[_onset(tokens, index)] = stress;
    }
  }
  return [for (final (index, token) in tokens.indexed) '${marks[index] ?? ''}${ipaSymbol(token)}'].join();
}

/// 重读音节从哪个辅音开始：尽量多带辅音，但只带英语里能放在词首的组合。
int _onset(List<String> tokens, int vowel) {
  var start = vowel;
  while (start > 0 && !_ipa[englishPhone(tokens[start - 1])]!.vowel) {
    final cluster = tokens.sublist(start - 1, vowel);
    if (cluster.length == 1 ? cluster.single == 'NG' : !_clusters.contains(cluster.join(' ')) && start > 1) break;
    start--;
  }
  return start;
}

const _clusters = {
  'P L', 'P R', 'B L', 'B R', 'T R', 'D R', 'K L', 'K R', 'G L', 'G R', 'F L', 'F R', 'TH R', 'SH R', 'T W', //
  'D W', 'K W', 'G W', 'S W', 'S P', 'S T', 'S K', 'S M', 'S N', 'S L', 'S F', 'S P L', 'S P R', 'S T R', 'S K R', //
  'S K W', 'P Y', 'B Y', 'K Y', 'M Y', 'F Y', 'HH Y', 'V Y',
};
