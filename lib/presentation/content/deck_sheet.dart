/// 把卡组写成表格文件；图片和声音不在里面。
library;

import '../../domain/domain.dart';
import '../feed/widgets/code_block.dart';

/// 表格文件：两列分别是正面和背面，可以用同一个应用再导入。
String cardsCsv(List<LearnCard> cards, {required String front, required String back}) {
  String cell(String text) =>
      text.contains(RegExp('[",\r\n]')) || text.trim() != text ? '"${text.replaceAll('"', '""')}"' : text;
  // 开头的标记让 Excel 按 UTF-8 读取。
  return [
    '\uFEFF${cell(front)},${cell(back)}',
    for (final card in cards) '${cell(_plainFace(card.front))},${cell(_plainFace(card.back))}',
    '',
  ].join('\r\n');
}

/// 一面上能写成文字的内容，按从上到下的顺序。
String _plainFace(CardFace face) {
  final texts = [
    for (final block in face.blocks)
      if (block is! UnknownContentBlock)
        if (contentBlockSource(block).trim() case final text when text.isNotEmpty) text,
  ];
  // 过长或多行的文字存在正文里，标题只是它的开头。
  final title = face.title.endsWith('…') ? face.title.substring(0, face.title.length - 1) : face.title;
  final repeated = texts.isNotEmpty && title.isNotEmpty && texts.first.startsWith(title);
  return [
    if (face.title.isNotEmpty && !repeated) face.title,
    if (face.subtitle?.isNotEmpty ?? false) face.subtitle!,
    ...texts,
  ].join('\n');
}
