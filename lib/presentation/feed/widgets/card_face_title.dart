import 'package:flutter/material.dart';

import '../../layout/reading_layout.dart';
import 'command_examples.dart';

class CardFaceTitle extends StatelessWidget {
  const CardFaceTitle({super.key, required this.title, this.command, this.compact = false});
  final String title;
  final String? command;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final command = this.command;
    final color = Theme.of(context).colorScheme.onSurface;
    return Semantics(
      container: true,
      header: true,
      label: title,
      excludeSemantics: true,
      child: command == null
          ? Text(title, style: ReadingLayout.titleStyle.copyWith(color: color))
          : LayoutBuilder(
              builder: (context, constraints) {
                final style = ReadingLayout.commandStyle.copyWith(color: color);
                final sizes = compact ? const [20.0] : ReadingLayout.commandSizes;
                for (final size in sizes) {
                  final candidate = style.copyWith(fontSize: size);
                  if (ReadingLayout.textWidth(context, command, candidate) <= constraints.maxWidth) {
                    return Text(command, style: candidate, softWrap: false);
                  }
                }
                final floor = style.copyWith(fontSize: sizes.last);
                return Wrap(
                  spacing: ReadingLayout.textWidth(context, ' ', floor),
                  children: [
                    for (final token in commandTokens(command))
                      if (ReadingLayout.textWidth(context, token, floor) > constraints.maxWidth)
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Text(token, softWrap: false, style: floor),
                        )
                      else
                        Text(token, softWrap: false, style: floor),
                  ],
                );
              },
            ),
    );
  }
}
