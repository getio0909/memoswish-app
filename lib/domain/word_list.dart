/// 纯文本词表：每行一张卡片，或用 Q:/A: 成对书写；解析只在本机进行。
library;

import 'entities/card.dart';
import 'entities/imports.dart';

/// 与服务端单次导入上限一致。
const wordListMaxCards = 500;

const _titleLimit = 200;

typedef WordListEntry = ({String front, String back});

typedef WordList = ({List<WordListEntry> entries, int skipped});

final _bullet = RegExp(r'^(?:[-*•]\s+|\d{1,3}[.)]\s+)');
final _question = RegExp(r'^(?:Q|问)\s*[:：]\s*', caseSensitive: false);
final _answer = RegExp(r'^(?:A|答)\s*[:：]\s*', caseSensitive: false);
final _separator = RegExp(r'\t+|\s*::\s*|\s+[—–-]\s+');

/// 空行只作分隔；没有背面的行计入 `skipped`，由界面提示而不静默丢弃。
WordList parseWordList(String text) {
  final entries = <WordListEntry>[];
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
      if (term.isEmpty || meaning.isEmpty) {
        skipped++;
      } else {
        entries.add((front: term, back: meaning));
      }
    }
  }
  flush();
  return (entries: entries, skipped: skipped);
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
