import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/card.dart';
import '../../domain/entities/session.dart';
import '../appearance/card_content_scale.dart';
import '../l10n/localization.dart';
import '../layout/reading_layout.dart';
import '../privacy/local_recovery_access.dart';
import '../providers.dart';
import 'widgets/card_face_title.dart';
import 'widgets/card_metadata.dart';
import 'widgets/code_block.dart';
import 'widgets/command_examples.dart';

/// 使用当前卡片快照离线阅读，不请求解析或下载远程内嵌图片。
class ReaderScreen extends ConsumerStatefulWidget {
  const ReaderScreen({super.key, required this.card, this.studySession, this.actions = const []});
  final LearnCard card;
  final Session? studySession;

  /// 从资料库打开时，可以接着修改这张卡片或打开它的卡组。
  final List<Widget> actions;

  @override
  ConsumerState<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends ConsumerState<ReaderScreen> {
  bool _plain = false;
  bool _retired = false;
  late final SessionResources _resources;

  @override
  void initState() {
    super.initState();
    _resources = ref.read(sessionResourcesProvider);
    _resources.register(_retire);
  }

  Future<void> _retire() async {
    if (mounted) {
      FocusScope.of(context).unfocus();
      setState(() => _retired = true);
    }
  }

  @override
  void dispose() {
    _resources.unregister(_retire);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_retired) return const Scaffold();
    if (widget.studySession != null &&
        (!identical(widget.studySession, ref.watch(sessionProvider)) || !ref.watch(studyReadingAllowedProvider))) {
      return const Scaffold();
    }
    final s = stringsOf(context);
    final card = widget.card;
    final title = widget.actions.isEmpty ? s.readFullContent : s.contentCard;
    final scheme = Theme.of(context).colorScheme;
    final command = commandTitle(card);
    final examples = !_plain && shellExamples(card.back).isNotEmpty;
    final toggle = SwitchListTile(
      title: Text(s.plainSource),
      // 与下方正文同一左缘。
      contentPadding: EdgeInsets.zero,
      value: _plain,
      onChanged: (value) => setState(() => _plain = value),
    );
    final theme = Theme.of(context).textTheme;
    final switchWidth = ReadingLayout.textWidth(context, s.plainSource, theme.bodyLarge!) + 112;
    final titleWidth = ReadingLayout.textWidth(context, title, theme.titleLarge!);
    final inBar = titleWidth + switchWidth + 96 + widget.actions.length * 48 <= MediaQuery.sizeOf(context).width;
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.only(bottom: ReadingLayout.gap),
      child: Semantics(
        header: true,
        child: Text(text, style: theme.titleSmall?.copyWith(color: scheme.onSurfaceVariant)),
      ),
    );
    final attributes = visibleCardAttributes(card);
    return Scaffold(
      appBar: inBar
          ? AppBar(
              title: Text(title),
              actions: [
                SizedBox(width: switchWidth, child: toggle),
                ...widget.actions,
              ],
            )
          : ReadingLayout.appBar(context, title: title, actions: widget.actions),
      body: SelectionArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: ReadingLayout.maxWidth),
            child: ListView(
              key: const ValueKey('reader-scroll'),
              padding: const EdgeInsets.all(ReadingLayout.faceInset),
              children: [
                if (!inBar) toggle,
                for (final (front, face) in [(true, card.front), (false, card.back)]) ...[
                  if (!front) const SizedBox(height: ReadingLayout.sectionGap),
                  heading(
                    front
                        ? s.frontFace
                        : examples
                        ? s.cardBackExamples
                        : s.backFace,
                  ),
                  if (!front && examples)
                    for (final (i, row) in commandBackContent(face, scheme.secondary).indexed) ...[
                      if (i > 0) const SizedBox(height: ReadingLayout.exampleGap),
                      CardContentScale(child: row),
                    ]
                  else ...[
                    if (face.title.isNotEmpty)
                      CardContentScale(
                        child: CardFaceTitle(title: face.title, command: front && !_plain ? command : null),
                      ),
                    if (face.subtitle?.isNotEmpty == true)
                      CardContentScale(child: Text(face.subtitle!, style: ReadingLayout.description)),
                    if (front && card.tts != null) CardContentScale(child: Text(card.tts!.text)),
                    for (final block in face.blocks) ...[
                      const SizedBox(height: ReadingLayout.gap),
                      CardContentScale(
                        child: _plain
                            ? PlainSource(contentBlockSource(block))
                            : ContentBlockView(block: block, accent: scheme.secondary, textAlign: TextAlign.start),
                      ),
                    ],
                  ],
                ],
                if (card.tags.isNotEmpty) ...[
                  const SizedBox(height: ReadingLayout.sectionGap),
                  heading(s.cardTags),
                  Wrap(spacing: ReadingLayout.gap, children: [for (final tag in card.tags) Text('#$tag')]),
                ],
                if (attributes.isNotEmpty) ...[
                  const SizedBox(height: ReadingLayout.sectionGap),
                  heading(s.cardUserAttributes),
                  for (final label in attributes) Text(label),
                ],
                CardCommunityCredit(card: card, sectionHeading: s.cardCreditSection),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
