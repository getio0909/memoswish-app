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

/// 新建卡组时可选的语言，以该语言自己的写法显示。
const deckLanguages = {
  'en-US': 'English',
  'zh-CN': '简体中文',
  'zh-TW': '繁體中文',
  'es-ES': 'Español',
  'fr-FR': 'Français',
  'de-DE': 'Deutsch',
  'ja-JP': '日本語',
  'ko-KR': '한국어',
  'it-IT': 'Italiano',
  'pt-BR': 'Português',
  'ru-RU': 'Русский',
  'ar-SA': 'العربية',
  'hi-IN': 'हिन्दी',
  'id-ID': 'Bahasa Indonesia',
  'tr-TR': 'Türkçe',
  'vi-VN': 'Tiếng Việt',
  'th-TH': 'ไทย',
  'nl-NL': 'Nederlands',
  'pl-PL': 'Polski',
  'sv-SE': 'Svenska',
  'uk-UA': 'Українська',
  'el-GR': 'Ελληνικά',
  'la': 'Latina',
};

String deckLanguageLabel(BuildContext context, String language) {
  final s = stringsOf(context);
  final family = deckLanguageFamily(language);
  return switch (family) {
    'zh' => s.localeZh,
    'en' => s.localeEn,
    _ =>
      deckLanguages.entries.where((entry) => deckLanguageFamily(entry.key) == family).firstOrNull?.value ??
          s.catalogOtherLanguage,
  };
}
