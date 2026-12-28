import 'package:flutter/material.dart';

import '../../appearance/card_content_scale.dart';
import '../../layout/reading_layout.dart';
import 'command_examples.dart';

final _shortCjk = RegExp(
  r'^[\p{Script=Han}\p{Script=Hiragana}\p{Script=Katakana}\p{Script=Hangul}]{1,4}$',
  unicode: true,
);
final _englishWord = RegExp(r"^[a-z]+(?:['’-][a-z]+)*$", caseSensitive: false);

class CardFaceTitle extends StatelessWidget {
  const CardFaceTitle({
    super.key,
    required this.title,
    this.command,
    this.compact = false,
    this.enlargeShortPrompt = false,
    this.shortPromptMaxSize = 64,
  });
  final String title;
  final String? command;
  final bool compact;
  final bool enlargeShortPrompt;
  final double shortPromptMaxSize;

  @override
  Widget build(BuildContext context) {
    final command = this.command;
    final color = Theme.of(context).colorScheme.onSurface;
    // 用系统字号定档，避免加大卡片字号时跳入更小的一档。
    final systemScaler = CardContentScale.systemScalerOf(context);
    return Semantics(
      container: true,
      header: true,
      label: title,
      excludeSemantics: true,
      child: command == null
          ? LayoutBuilder(
              builder: (context, constraints) {
                final style = ReadingLayout.titleStyle.copyWith(color: color);
                final word = title.trim();
                if (enlargeShortPrompt &&
                    (_shortCjk.hasMatch(word) || (word.length <= 12 && _englishWord.hasMatch(word)))) {
                  // 放大短词前测量合成字号，为相邻扬声器保留空间。
                  for (final size in const [72.0, 64.0, 56.0, 48.0, 40.0].where((size) => size <= shortPromptMaxSize)) {
                    final candidate = style.copyWith(fontSize: size);
                    if (ReadingLayout.textWidth(context, title, candidate) <= constraints.maxWidth) {
                      return Text(title, style: candidate, softWrap: false);
                    }
                  }
                }
                // 以实际字形估计两行空间，最低档仍保留完整文字并允许继续换行。
                for (final size in ReadingLayout.proseSizes.take(2)) {
                  final candidate = style.copyWith(fontSize: size);
                  if (ReadingLayout.fitsPrompt(context, title, candidate, constraints.maxWidth, systemScaler)) {
                    return Text(title, style: candidate);
                  }
                }
                return Text(title, style: style.copyWith(fontSize: ReadingLayout.proseSizes.last));
              },
            )
          : LayoutBuilder(
              builder: (context, constraints) {
                final style = ReadingLayout.commandStyle.copyWith(color: color);
                final sizes = compact ? const [20.0] : ReadingLayout.commandSizes;
                var chosen = sizes.last;
                for (final size in sizes) {
                  final candidate = style.copyWith(fontSize: size);
                  if (ReadingLayout.textWidth(context, command, candidate, scaler: systemScaler) <=
                      constraints.maxWidth) {
                    chosen = size;
                    break;
                  }
                }
                final promptStyle = style.copyWith(fontSize: chosen);
                if (ReadingLayout.textWidth(context, command, promptStyle) <= constraints.maxWidth) {
                  return Text(command, style: promptStyle, softWrap: false);
                }
                return Wrap(
                  spacing: ReadingLayout.textWidth(context, ' ', promptStyle),
                  children: [
                    for (final token in commandTokens(command))
                      if (ReadingLayout.textWidth(context, token, promptStyle) > constraints.maxWidth)
                        Text(token, style: promptStyle, textDirection: TextDirection.ltr)
                      else
                        Text(token, softWrap: false, style: promptStyle),
                  ],
                );
              },
            ),
    );
  }
}
