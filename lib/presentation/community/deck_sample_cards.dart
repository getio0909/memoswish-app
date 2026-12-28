import 'package:flutter/material.dart';

import '../../domain/domain.dart';
import '../accessibility/motion.dart';
import '../accessibility/study_actions.dart';
import '../appearance/card_content_scale.dart';
import '../audio/pronunciation.dart';
import '../feed/widgets/card_face_title.dart';
import '../feed/widgets/code_block.dart';
import '../feed/widgets/command_examples.dart';
import '../feed/widgets/flip_card.dart';
import '../l10n/localization.dart';
import '../layout/paper.dart';
import '../layout/reading_layout.dart';

class DeckSampleCards extends StatefulWidget {
  const DeckSampleCards({
    super.key,
    required this.cards,
    required this.viewportHeight,
    this.onReport,
    this.pronunciationSource,
    this.reportEnabled = true,
  });

  final List<PublicCardSnapshot> cards;
  final double viewportHeight;
  final String Function(int)? pronunciationSource;
  final ValueChanged<int>? onReport;
  final bool reportEnabled;

  @override
  State<DeckSampleCards> createState() => _DeckSampleCardsState();
}

class _DeckSampleCardsState extends State<DeckSampleCards> {
  final _pages = PageController(keepPage: false);
  int _index = 0;
  bool _back = false;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _turn() {
    if (ModalRoute.isCurrentOf(context) != false) setState(() => _back = !_back);
  }

  void _go(int offset) {
    if (!_pages.hasClients || ModalRoute.isCurrentOf(context) == false) return;
    final next = _index + offset;
    if (next < 0 || next >= widget.cards.length) return;
    if (reduceMotionOf(context)) {
      _pages.jumpToPage(next);
    } else {
      _pages.animateToPage(next, duration: const Duration(milliseconds: 200), curve: Curves.easeOutCubic);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final theme = Theme.of(context);
    final count = widget.cards.length;
    final previous = _index > 0 ? () => _go(-1) : null;
    final next = _index + 1 < count ? () => _go(1) : null;
    final flipLabel = _back ? s.previewShowPrompt : s.previewRevealAnswer;
    final position = s.previewSamplePosition(_index + 1, count);
    return StudyActionScope(
      callbacks: {StudyAction.previous: previous, StudyAction.next: next, StudyAction.flip: _turn},
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: ReadingLayout.gap,
        children: [
          Row(
            spacing: ReadingLayout.gap,
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  hint: s.previewPracticeOnly,
                  child: Text(s.previewTryCards(count), style: theme.textTheme.titleMedium?.copyWith(height: 1.2)),
                ),
              ),
              Semantics(
                liveRegion: true,
                label: position,
                excludeSemantics: true,
                child: Text('${_index + 1} / $count', style: theme.textTheme.bodySmall),
              ),
              if (widget.onReport case final report?)
                IconButton(
                  key: const ValueKey('deck-sample-report'),
                  tooltip: s.cardReportAction,
                  onPressed: widget.reportEnabled ? () => report(_index) : null,
                  icon: const Icon(Icons.flag_outlined, size: 20),
                ),
            ],
          ),
          PaperPile(
            count: next == null ? 0 : 2,
            child: ClipRect(
              clipper: const _RoomToTurn(),
              child: SizedBox(
                height: widget.viewportHeight,
                child: PageView.builder(
                  clipBehavior: Clip.none,
                  key: const ValueKey('deck-sample-pages'),
                  controller: _pages,
                  physics: const ClampingScrollPhysics(),
                  itemCount: count,
                  onPageChanged: (index) => setState(() {
                    _index = index;
                    _back = false;
                  }),
                  itemBuilder: (context, index) {
                    final card = widget.cards[index];
                    final active = index == _index;
                    Widget face({required bool back}) => PaperCard(
                      child: SizedBox.expand(
                        child: SingleChildScrollView(
                          key: ValueKey((index, back)),
                          primary: false,
                          physics: const ClampingScrollPhysics(),
                          child: RuledRest(
                            minHeight: widget.viewportHeight,
                            child: PublicStudyFace(card: card, back: back, onCard: true),
                          ),
                        ),
                      ),
                    );
                    return ExcludeSemantics(
                      excluding: !active,
                      child: ExcludeFocus(
                        excluding: !active,
                        child: GestureDetector(
                          excludeFromSemantics: true,
                          behavior: HitTestBehavior.opaque,
                          onTap: active ? _turn : null,
                          child: PronunciationScope(
                            key: ObjectKey(card),
                            serverPath: widget.pronunciationSource?.call(index),
                            active: active,
                            back: active && _back,
                            child: FlipCard(
                              showBack: active && _back,
                              front: face(back: false),
                              back: face(back: true),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              StudyActionButton(label: s.previousCard, icon: Icons.arrow_back, onPressed: previous),
              const SizedBox(width: ReadingLayout.gap),
              Flexible(
                child: TextButton(
                  key: const ValueKey('deck-sample-flip'),
                  style: ReadingLayout.buttonStyle,
                  onPressed: _turn,
                  child: Text(flipLabel, textAlign: TextAlign.center),
                ),
              ),
              const SizedBox(width: ReadingLayout.gap),
              StudyActionButton(label: s.nextCard, icon: Icons.arrow_forward, onPressed: next),
            ],
          ),
          Text(
            s.previewPracticeOnly,
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

/// 左右只露出当前的一张，上下给翻面时拿起来的卡片留出地方。
class _RoomToTurn extends CustomClipper<Rect> {
  const _RoomToTurn();

  @override
  Rect getClip(Size size) => Rect.fromLTRB(0, -48, size.width, size.height + 48);

  @override
  bool shouldReclip(_RoomToTurn oldClipper) => false;
}

// 复用学习卡面的标题和内容块渲染。公开文本按原文显示，保留净化边界。
class PublicStudyFace extends StatelessWidget {
  const PublicStudyFace({super.key, required this.card, required this.back, this.onCard = false});

  final PublicCardSnapshot card;
  final bool back;

  /// 画在卡片上时，第一行小标题写在红线上面，内容下面有一条蓝线。
  final bool onCard;

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final theme = Theme.of(context);
    final blocks = back ? card.back : card.front;
    final lead = blocks.firstOrNull?.content;
    final titleLang = blocks.firstOrNull?.titleLang;
    final title = lead is TextBlock && lead.lang == null && (titleLang != null || !lead.text.contains('\n'))
        ? lead.text
        : null;
    final command = !back && title != null
        ? commandPrompt(title, CardFace(blocks: [for (final block in card.back) block.content]))
        : null;
    final prompt = title == null ? null : CardFaceTitle(title: title, command: command);
    Widget heading(String label) => Semantics(
      header: true,
      child: Text(label, style: theme.textTheme.labelLarge?.copyWith(height: 1.2, color: theme.colorScheme.primary)),
    );
    Widget blockView(PublicBlock block) => PronunciationRow(
      value: PronunciationText.block(block.content, markdown: block.content is! TextBlock),
      child: CardContentScale(
        child: switch (block.content) {
          TextBlock(:final text) => Text(text, style: ReadingLayout.description),
          final CodeBlock code => CodeBlockView(block: code, accent: theme.colorScheme.primary, copyable: true),
          final content => ContentBlockView(
            block: content,
            accent: theme.colorScheme.primary,
            textAlign: TextAlign.start,
          ),
        },
      ),
    );
    final label = heading(back ? s.previewAnswer : s.previewPrompt);
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: ReadingLayout.gap,
      children: [
        if (!onCard) label,
        if (title != null && prompt != null)
          PronunciationRow(
            value: PronunciationText.of(title, titleLang, audio: lead?.assetRef),
            child: CardContentScale(
              child: command == null
                  ? prompt
                  : CopyableCode(content: prompt, source: command, surface: theme.colorScheme.surface),
            ),
          )
        else if (blocks.isNotEmpty)
          blockView(blocks.first),
        if (back && blocks.length > 1) heading(s.previewExplanation),
        for (final block in blocks.skip(1)) blockView(block),
      ],
    );
    if (!onCard) return content;
    const inset = ReadingLayout.faceInset;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(padding: const EdgeInsets.fromLTRB(inset, 10, inset, 10), child: label),
        const HeadLine(),
        Container(
          padding: const EdgeInsets.fromLTRB(inset, 12, inset, 12),
          decoration: BoxDecoration(border: Border(bottom: Paper.rule(context))),
          child: content,
        ),
      ],
    );
  }
}
