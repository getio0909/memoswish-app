/// 纯文本词表：每行一张卡片，或用 Q:/A: 成对书写；解析只在本机进行。
library;

import 'entities/card.dart';
import 'entities/content_lifecycle.dart';
import 'entities/imports.dart';

/// 与服务端单次导入上限一致；更长的清单分成几个卡组依次导入。
const wordListMaxCards = 500;
const wordListMaxDecks = 20;

const _titleLimit = 200;

typedef WordListEntry = ({String front, String back});

typedef WordList = ({List<WordListEntry> entries, int skipped});

final _bullet = RegExp(r'^(?:[-*•]\s+|\d{1,3}[.)]\s+)');
final _question = RegExp(r'^(?:Q|问)\s*[:：]\s*', caseSensitive: false);
final _answer = RegExp(r'^(?:A|答)\s*[:：]\s*', caseSensitive: false);
final _separator = RegExp(r'\t+|\s*::\s*|\s+[—–-]\s+');

// 汉字、假名和谚文；词表最常见的写法是两种文字各在一边。
const _han = r'\u3040-\u30ff\u3400-\u4dbf\u4e00-\u9fff\uf900-\ufaff\uac00-\ud7af';
const _between = r'(?:\s*[—–\-:：=,，;；|]\s*|\s+)';
const _pos = r'(?:n|v|vt|vi|adj|adv|prep|conj|pron|num|art|int|aux|phr)\.';
final _bilingual = [
  RegExp(
    '^([^$_han]*?[^$_han\\s])$_between((?:$_pos\\s*(?:&\\s*$_pos\\s*)*)?[$_han（(].*[$_han].*|(?:$_pos\\s*)?[$_han].*)\$',
  ),
  RegExp('^([^A-Za-z]*[$_han][^A-Za-z]*?)$_between([A-Za-z][^$_han]*)\$'),
];
final _loose = RegExp(r'\s*：\s*|:\s+|\s+=\s+');

/// 整份清单都没有用标准分隔时，再按两种文字的交界、冒号或等号拆开；章节标题之类的行不受影响。
WordListEntry? _looseEntry(String line) {
  for (final pattern in _bilingual) {
    if (pattern.firstMatch(line) case final match?) return (front: match[1]!.trim(), back: match[2]!.trim());
  }
  final split = _loose.firstMatch(line);
  if (split == null) return null;
  final front = line.substring(0, split.start).trim(), back = line.substring(split.end).trim();
  return front.isEmpty || back.isEmpty ? null : (front: front, back: back);
}

/// 空行只作分隔；没有背面的行计入 `skipped`，由界面提示而不静默丢弃。
WordList parseWordList(String text) {
  final entries = <WordListEntry>[];
  // 没有标准分隔的行先记下位置，读完整份清单再决定怎么处理。
  final unsplit = <(int, String)>[];
  var skipped = 0;
  List<String>? front, back;

  void flush() {
    final question = front?.join('\n').trim() ?? '';
    final answer = back?.join('\n').trim() ?? '';
    if (question.isNotEmpty && answer.isNotEmpty) {
      entries.add((front: question, back: answer));
    } else if (front != null) {
      skipped++;
    }
    front = back = null;
  }

  for (final raw in text.split(RegExp(r'\r\n|\r|\n'))) {
    final line = raw.trim();
    if (line.isEmpty) {
      // 问题与答案之间允许空行，答案之后的空行结束当前卡片。
      if (back != null) flush();
      continue;
    }
    if (_question.matchAsPrefix(line) case final match?) {
      flush();
      front = [line.substring(match.end)];
    } else if (_answer.matchAsPrefix(line) case final match? when front != null) {
      (back ??= []).add(line.substring(match.end));
    } else if (front != null) {
      (back ?? front!).add(line);
    } else {
      final entry = line.replaceFirst(_bullet, '');
      final split = _separator.firstMatch(entry);
      final term = split == null ? '' : entry.substring(0, split.start).trim();
      final meaning = split == null ? '' : entry.substring(split.end).trim();
      if (split == null) {
        unsplit.add((entries.length, entry));
      } else if (term.isEmpty || meaning.isEmpty) {
        skipped++;
      } else {
        entries.add((front: term, back: meaning));
      }
    }
  }
  flush();
  if (unsplit.length <= entries.length) return (entries: entries, skipped: skipped + unsplit.length);
  final loose = [for (final (at, line) in unsplit) (at, _looseEntry(line))];
  final merged = <WordListEntry>[];
  var next = 0;
  for (var index = 0; index <= entries.length; index++) {
    for (; next < loose.length && loose[next].$1 == index; next++) {
      if (loose[next].$2 case final entry?) {
        merged.add(entry);
      } else {
        skipped++;
      }
    }
    if (index < entries.length) merged.add(entries[index]);
  }
  return (entries: merged, skipped: skipped);
}

final _headerCells = {
  ...{'front', 'back', 'question', 'answer', 'term', 'definition', 'word', 'meaning', 'translation'},
  ...{'正面', '背面', '问题', '答案', '单词', '词语', '释义', '意思', '翻译'},
};
final _ankiColumn = RegExp(r'^#(?:guid|notetype|deck|tags) column:(\d+)$', caseSensitive: false);
final _directive = RegExp(
  r'^#(?:separator|html|tags|columns|notetype|deck|(?:guid|notetype|deck|tags) column|if matches|match scope):',
  caseSensitive: false,
);
final _lineBreakTag = RegExp(r'<br\s*/?>|</(?:div|p|li)>', caseSensitive: false);
final _tag = RegExp(r'</?[a-z][^>]*>', caseSensitive: false);
final _entity = RegExp(r'&(?:#(\d{1,7})|#x([0-9a-f]{1,6})|(nbsp|lt|gt|quot|apos|amp));', caseSensitive: false);
const _namedEntities = {'nbsp': ' ', 'lt': '<', 'gt': '>', 'quot': '"', 'apos': "'", 'amp': '&'};

/// 表格软件或 Anki 导出的文本：第一列是正面，其余列依次写进背面。没有成列内容时按词表读取。
WordList parseDelimitedList(String source) {
  var text = source.startsWith('\uFEFF') ? source.substring(1) : source;
  final ignored = <int>{};
  String? separator;
  var html = false;
  while (text.startsWith('#')) {
    final end = text.indexOf('\n');
    final line = (end < 0 ? text : text.substring(0, end)).trim();
    final directive = line.toLowerCase();
    // 以 # 开头的其他内容是卡片。
    if (!_directive.hasMatch(line)) break;
    if (directive.startsWith('#separator:')) {
      separator = switch (directive.substring('#separator:'.length)) {
        'tab' => '\t',
        'comma' => ',',
        'semicolon' => ';',
        final other when other.length == 1 => other,
        _ => null,
      };
    }
    if (directive == '#html:true') html = true;
    if (_ankiColumn.firstMatch(line) case final match?) ignored.add(int.parse(match[1]!) - 1);
    text = end < 0 ? '' : text.substring(end + 1);
  }
  separator ??= _guessSeparator(text);
  if (separator == null) return parseWordList(text);

  final entries = <WordListEntry>[];
  var skipped = 0;
  for (final (index, row) in _rows(text, separator).indexed) {
    final cells = [
      for (final (column, cell) in row.indexed)
        if (!ignored.contains(column)) (html ? _plain(cell) : cell).trim(),
    ];
    if (cells.every((cell) => cell.isEmpty)) continue;
    if (index == 0 && cells.length > 1 && cells.take(2).every((cell) => _headerCells.contains(cell.toLowerCase()))) {
      continue;
    }
    final back = cells.skip(1).where((cell) => cell.isNotEmpty).join('\n');
    if (cells.first.isEmpty || back.isEmpty) {
      skipped++;
    } else {
      entries.add((front: cells.first, back: back));
    }
  }
  return (entries: entries, skipped: skipped);
}

/// 在开头几行中把最多的行分成几列的分隔符；引号内的不算，不到一半的行有列时按词表读取。
String? _guessSeparator(String text) {
  String? best;
  var most = 0;
  for (final separator in const ['\t', ';', ',']) {
    final rows = _rows(text, separator).where((row) => row.any((cell) => cell.trim().isNotEmpty)).take(20).toList();
    final columns = rows.where((row) => row.length > 1).length;
    if (columns > most && columns * 2 >= rows.length) {
      best = separator;
      most = columns;
    }
  }
  return best;
}

String _plain(String html) =>
    html.replaceAll(_lineBreakTag, '\n').replaceAll(_tag, '').replaceAllMapped(_entity, (match) {
      final code = match[1] != null ? int.parse(match[1]!) : int.tryParse(match[2] ?? '', radix: 16);
      if (code == null) return _namedEntities[match[3]!.toLowerCase()]!;
      final valid = code > 0 && code <= 0x10ffff && (code < 0xd800 || code > 0xdfff);
      return valid ? String.fromCharCode(code) : match[0]!;
    });

/// 引号内的分隔符、换行与成对引号按 RFC 4180 读取。
Iterable<List<String>> _rows(String text, String separator) sync* {
  var row = <String>[];
  final cell = StringBuffer();
  var quoted = false;
  for (var i = 0; i < text.length; i++) {
    final char = text[i];
    if (quoted) {
      if (char != '"') {
        cell.write(char);
      } else if (i + 1 < text.length && text[i + 1] == '"') {
        cell.write('"');
        i++;
      } else {
        quoted = false;
      }
    } else if (char == '"' && cell.isEmpty) {
      quoted = true;
    } else if (char == separator) {
      row.add(cell.toString());
      cell.clear();
    } else if (char == '\n' || char == '\r') {
      if (char == '\r' && i + 1 < text.length && text[i + 1] == '\n') i++;
      row.add(cell.toString());
      cell.clear();
      yield row;
      row = [];
    } else {
      cell.write(char);
    }
  }
  if (cell.isNotEmpty || row.isNotEmpty) yield row..add(cell.toString());
}

/// 双向学习：每张卡片后面跟一张正反对调的卡片。
List<WordListEntry> twoWayEntries(List<WordListEntry> entries) => [
  for (final entry in entries) ...[entry, (front: entry.back, back: entry.front)],
];

/// 超过单次上限的清单分成编号的几个包；对调的卡片与原卡片留在同一个包。
List<PortableDeckPack> wordListPacks(
  List<WordListEntry> entries, {
  required String title,
  required String language,
  required String Function() newId,
  required DateTime now,
}) {
  final parts = (entries.length / wordListMaxCards).ceil();
  String partTitle(int part) {
    final suffix = ' ($part/$parts)';
    return '${String.fromCharCodes(title.runes.take(_titleLimit - suffix.length)).trimRight()}$suffix';
  }

  return [
    for (var part = 0; part < parts; part++)
      wordListPack(
        entries.skip(part * wordListMaxCards).take(wordListMaxCards).toList(),
        title: parts == 1 ? title : partTitle(part + 1),
        language: language,
        newId: newId,
        now: now,
      ),
  ];
}

/// 生成与文件导入相同的便携包；重试须复用同一对象，避免新标识破坏幂等。
PortableDeckPack wordListPack(
  List<WordListEntry> entries, {
  required String title,
  required String language,
  required String Function() newId,
  required DateTime now,
}) {
  final deck = Deck(id: newId(), title: title, language: language, cardCount: entries.length, createdAt: now);
  return PortableDeckPack(
    version: '2.0',
    content: DeckPack(
      deck: deck,
      cards: [
        for (final entry in entries)
          LearnCard(
            id: newId(),
            deckId: deck.id,
            language: language,
            front: _face(entry.front),
            back: _face(entry.back),
            createdAt: now,
            updatedAt: now,
          ),
      ],
      exportedAt: now,
    ),
    media: const [],
  );
}

/// 加进已有卡组时的卡片，与新建卡组时排版相同。
List<NewCard> wordListCards(List<WordListEntry> entries) => [
  for (final entry in entries) NewCard(front: _face(entry.front), back: _face(entry.back)),
];

/// 单行短文本作标题；多行或过长时首行截为标题，正文保留全文。
CardFace _face(String text) {
  final first = text.split('\n').first;
  if (first == text && text.runes.length <= _titleLimit) return CardFace(title: text);
  final title = first.runes.length <= _titleLimit
      ? first
      : '${String.fromCharCodes(first.runes.take(_titleLimit - 1))}…';
  return CardFace(
    title: title,
    blocks: [TextBlock(text: text)],
  );
}
