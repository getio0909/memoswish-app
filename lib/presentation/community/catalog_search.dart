import 'package:flutter/material.dart';

import '../../domain/domain.dart';
import '../l10n/localization.dart';

final _whitespace = RegExp(r'[\t-\r \u0085\u00a0\u1680\u2000-\u200a\u2028\u2029\u202f\u205f\u3000]+');
final _control = RegExp(r'[\u0000-\u001f\u007f-\u009f]');
final _commandTag = RegExp(r'^cmd:[a-z0-9_][a-z0-9_.+-]*$', caseSensitive: false);
final _commandSnippet = RegExp(r'^…?cmd:([a-z0-9_][a-z0-9_.+-]*)…?$', caseSensitive: false);

// 按协议的字面匹配规则标出证据，并在已读取的公开快照中选出试练卡。
class CatalogSearch {
  CatalogSearch(this.query) : _phrase = _pattern(query);

  final String query;
  final RegExp _phrase;

  static String normalize(String value) => value.replaceAll(_whitespace, ' ').replaceAll(RegExp(r'^ | $'), '');

  static bool isValid(String query) => query.isNotEmpty && query.runes.length <= 120 && !_control.hasMatch(query);

  static RegExp _pattern(String query) {
    const word = '[a-zA-Z0-9_-]';
    final asciiWord = RegExp(word);
    final start = asciiWord.hasMatch(query[0]) ? '(?<!$word)' : '';
    final end = asciiWord.hasMatch(query[query.length - 1]) ? '(?!$word)' : '';
    final phrase = query
        .split(' ')
        .map((word) {
          return word.runes.map((code) {
            final char = String.fromCharCode(code);
            final asciiLetter = (code >= 65 && code <= 90) || (code >= 97 && code <= 122);
            return asciiLetter ? '[${char.toLowerCase()}${char.toUpperCase()}]' : RegExp.escape(char);
          }).join();
        })
        .join(_whitespace.pattern);
    return RegExp('$start$phrase$end');
  }

  String summary(BuildContext context, PublicCatalogMatch evidence) {
    final s = stringsOf(context);
    final count = evidence.matchingCardCount;
    return count == 0 ? s.catalogMetadataMatch(query) : s.catalogMatchingCards(count, query);
  }

  Iterable<String> snippets(BuildContext context, PublicCatalogMatch evidence) sync* {
    final s = stringsOf(context);
    for (final snippet in evidence.snippets.take(3)) {
      final text = snippet.trim();
      // ADR 0084 只定义了独立的命令标签，其他含冒号的证据照常展示。
      final command = _commandSnippet.firstMatch(text)?[1];
      if (text.isNotEmpty) yield command == null ? text : s.catalogCommandEvidence(command);
    }
  }

  TextSpan highlight(String text) {
    const emphasis = TextStyle(fontWeight: FontWeight.bold, decoration: TextDecoration.underline);
    final spans = <TextSpan>[];
    var offset = 0;
    for (final match in _phrase.allMatches(text)) {
      if (offset < match.start) spans.add(TextSpan(text: text.substring(offset, match.start)));
      spans.add(TextSpan(text: match[0], style: emphasis));
      offset = match.end;
    }
    if (offset < text.length) spans.add(TextSpan(text: text.substring(offset)));
    return TextSpan(children: spans);
  }

  List<int> sampleIndices(List<PublicCardSnapshot> cards) {
    final command = <int>[];
    final prose = <int>[];
    final other = <int>[];
    for (final (index, card) in cards.indexed) {
      final matches = _matchCard(card);
      final target = matches == 2 ? command : (matches == 1 ? prose : other);
      if (target.length < 3) target.add(index);
      if (command.length == 3) return command;
    }
    return [...command, ...prose, ...other].take(3).toList(growable: false);
  }

  int _matchCard(PublicCardSnapshot card) {
    var matches = false;
    for (final block in [...card.front, ...card.back]) {
      final content = block.content;
      final fields = switch (content) {
        TextBlock(:final text) || QuoteBlock(:final text) => [text],
        CodeBlock(:final source) => [source],
        MathBlock(:final latex) => [latex],
        ListBlock(:final items) => items,
        TableBlock(:final header, :final rows) => header.followedBy(rows.expand((row) => row)),
        _ => const <String>[],
      };
      if (!fields.any(_phrase.hasMatch)) continue;
      if (content is CodeBlock || (content is TextBlock && _commandTag.hasMatch(content.text.trim()))) return 2;
      matches = true;
    }
    return matches ? 1 : 0;
  }
}

class CatalogEvidence extends StatelessWidget {
  const CatalogEvidence({super.key, required this.search, required this.evidence});

  final CatalogSearch search;
  final PublicCatalogMatch evidence;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 4,
    children: [
      Text.rich(search.highlight(search.summary(context, evidence)), style: Theme.of(context).textTheme.bodyMedium),
      for (final snippet in search.snippets(context, evidence))
        Text.rich(search.highlight(snippet), style: Theme.of(context).textTheme.bodySmall),
    ],
  );
}
