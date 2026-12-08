import 'package:flutter/material.dart';

import '../l10n/localization.dart';

final _bilingualTitle = RegExp(r'^(.+?)\s*[(（]([A-Za-z][^()（）]*)[)）]$');
final _han = RegExp(r'[\u3400-\u9FFF]');
final _sourceNote = RegExp(
  r'^\s*(?:合并\s*(?:tldr|linux-command)|来源\s*[：:]|许可\s*[：:]|署名\s*[：:]|基于\s*(?:tldr|linux-command)|'
  r'(?:sources?|attribution|licenses?)\s*:|(?:merged|adapted)\s+from\b|(?:cc by|spdx-))',
  caseSensitive: false,
);

String shortDeckTitle(BuildContext context, String title) {
  final match = _bilingualTitle.firstMatch(title.trim());
  if (match == null || !_han.hasMatch(match[1]!) || _han.hasMatch(match[2]!)) return title;
  return (stringsOf(context).localeName == 'zh' ? match[1]! : match[2]!).trim();
}

String? deckSummary(String description) {
  final paragraph = description.trim().split(RegExp(r'[\r\n]+')).first;
  final summary = paragraph
      .split(RegExp(r'(?<=[。！？])\s*|(?<=[.!?])\s+'))
      .takeWhile((sentence) => !_sourceNote.hasMatch(sentence))
      .join(paragraph.contains('。') ? '' : ' ')
      .trim();
  return summary.isEmpty ? null : summary;
}

String deckLanguageFamily(String language) => language.split(RegExp('[-_]')).first.toLowerCase();

String deckLanguageLabel(BuildContext context, String language) {
  final s = stringsOf(context);
  return switch (deckLanguageFamily(language)) {
    'zh' => s.localeZh,
    'en' => s.localeEn,
    _ => s.catalogOtherLanguage,
  };
}
