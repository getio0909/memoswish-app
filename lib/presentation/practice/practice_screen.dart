import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/domain.dart';
import '../l10n/localization.dart';
import '../layout/app_sheet.dart';
import '../layout/deck_labels.dart';
import '../layout/paper.dart';
import '../layout/reading_layout.dart';
import '../layout/screen_list.dart';
import '../layout/section_card.dart';
import '../layout/setting_row.dart';
import '../providers.dart';
import 'practice_providers.dart';
import 'practice_round.dart';

/// 一轮练多少个词；手写一个词要十几秒，十个大约三分钟。
const practiceRoundSize = 10;

/// 选听写还是跟读，练完在同一页看结果。
class PracticeScreen extends ConsumerStatefulWidget {
  const PracticeScreen({super.key, required this.source, this.deck});
  final PracticeSource source;

  /// 只练一个卡组时可以指定词的语言。
  final Deck? deck;

  @override
  ConsumerState<PracticeScreen> createState() => _PracticeScreenState();
}

class _PracticeScreenState extends ConsumerState<PracticeScreen> {
  int _start = 0;
  List<PracticeMark>? _marks;
  PracticeKind _kind = PracticeKind.dictation;

  Future<void> _practise(PracticeKind kind, List<PracticeWord> words, {bool next = false}) async {
    final marks = await openPracticeRound(context, kind, words);
    if (!mounted || marks == null) return;
    setState(() {
      if (next) _start += practiceRoundSize;
      _kind = kind;
      _marks = marks;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final settings = ref.watch(settingsProvider);
    // 模型从这里开始准备，几轮之间不重新载入。
    unawaited(ref.watch(practiceJudgeProvider).ready);
    final cards = ref.watch(practiceCardsProvider(widget.source));
    final all = practiceWords(
      cards.asData?.value ?? const [],
      interface: s.localeName,
      languages: settings.practiceLanguages,
    );
    final round = all.skip(_start).take(practiceRoundSize).toList();
    final marks = _marks;
    final deck = widget.deck;
    return Scaffold(
      appBar: ReadingLayout.appBar(context, title: s.practiceTitle),
      body: cards.isLoading
          ? const Center(child: CircularProgressIndicator())
          : ScreenList(
              spacing: ReadingLayout.groupGap,
              children: [
                if (marks != null)
                  _Results(
                    marks: marks,
                    onRepeat: () => unawaited(
                      _practise(_kind, [
                        for (final mark in marks)
                          if (!mark.right) mark.word,
                      ]),
                    ),
                    more: math.max(0, math.min(practiceRoundSize, all.length - _start - practiceRoundSize)),
                    onMore: () => unawaited(
                      _practise(
                        _kind,
                        all.skip(_start + practiceRoundSize).take(practiceRoundSize).toList(),
                        next: true,
                      ),
                    ),
                  ),
                if (round.isEmpty && marks == null)
                  SectionCard(
                    title: s.practiceEmptyTitle,
                    children: [Text(s.practiceEmpty, style: ReadingLayout.description)],
                  )
                else
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 14,
                    children: [
                      _KindCard(
                        key: const ValueKey('practice-dictation'),
                        title: s.practiceDictation,
                        hint: s.practiceDictationHint,
                        count: s.practiceWords(round.length),
                        art: const _PenArt(),
                        onTap: round.isEmpty ? null : () => unawaited(_practise(PracticeKind.dictation, round)),
                      ),
                      _KindCard(
                        key: const ValueKey('practice-speaking'),
                        title: s.practiceSpeaking,
                        hint: s.practiceSpeakingHint,
                        count: s.practiceWords(round.length),
                        art: const _VoiceArt(),
                        onTap: round.isEmpty ? null : () => unawaited(_practise(PracticeKind.speaking, round)),
                      ),
                    ],
                  ),
                SectionCard.rows(
                  footnote: s.practiceNote,
                  children: [
                    if (deck != null)
                      SettingChoice<String>(
                        key: const ValueKey('practice-language'),
                        title: s.practiceLanguage,
                        value: settings.practiceLanguages[deck.id] ?? '',
                        options: [
                          SheetOption('', s.practiceLanguageAuto),
                          for (final MapEntry(:key, :value) in deckLanguages.entries) SheetOption(key, value),
                        ],
                        onChanged: (language) {
                          // 换了语言就是另一批词，从头开始。
                          setState(() {
                            _start = 0;
                            _marks = null;
                          });
                          unawaited(
                            ref
                                .read(settingsProvider.notifier)
                                .setPracticeLanguage(deck.id, language.isEmpty ? null : language),
                          );
                        },
                      ),
                  ],
                ),
              ],
            ),
    );
  }
}

/// 一种练法：整张卡片都能点。
class _KindCard extends StatelessWidget {
  const _KindCard({
    super.key,
    required this.title,
    required this.hint,
    required this.count,
    required this.art,
    required this.onTap,
  });

  final String title;
  final String hint;
  final String count;
  final Widget art;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      child: PaperCard(
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(title, style: written(26, color: scheme.onSurface)),
                      ),
                      Text(count, style: ReadingLayout.metadata.copyWith(color: scheme.onSurfaceVariant)),
                    ],
                  ),
                ),
                const HeadLine(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                  child: Row(
                    spacing: 16,
                    children: [
                      Expanded(
                        child: Text(hint, style: ReadingLayout.description.copyWith(color: scheme.onSurface)),
                      ),
                      ExcludeSemantics(child: SizedBox(width: 92, height: 56, child: art)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 田字格里写到一半的「永」字头几笔。
class _PenArt extends StatelessWidget {
  const _PenArt();
  @override
  Widget build(BuildContext context) => CustomPaint(painter: _PenPainter(Theme.of(context).colorScheme));
}

class _PenPainter extends CustomPainter {
  const _PenPainter(this.scheme);
  final ColorScheme scheme;

  @override
  void paint(Canvas canvas, Size size) {
    final guide = Paint()
      ..color = scheme.outlineVariant
      ..strokeWidth = 1.4
      ..style = PaintingStyle.stroke;
    canvas
      ..drawLine(Offset(0, size.height * .78), Offset(size.width, size.height * .78), guide)
      ..drawLine(Offset(0, size.height * .3), Offset(size.width, size.height * .3), guide);
    final ink = Paint()
      ..color = scheme.onSurface
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    // 连笔写的 hello。
    final w = size.width / 92;
    final h = size.height / 56;
    Offset at(double x, double y) => Offset(x * w, y * h);
    final path = Path()..moveTo(at(4, 43).dx, at(4, 43).dy);
    void curve(double a, double b, double c, double d, double x, double y) =>
        path.cubicTo(at(a, b).dx, at(a, b).dy, at(c, d).dx, at(c, d).dy, at(x, y).dx, at(x, y).dy);
    curve(12, 30, 18, 10, 13, 9);
    curve(9, 9, 9, 30, 9, 44);
    curve(11, 30, 20, 24, 20, 34);
    curve(20, 46, 24, 46, 29, 38);
    curve(38, 26, 33, 22, 30, 32);
    curve(28, 46, 38, 48, 45, 36);
    curve(54, 14, 50, 6, 46, 18);
    curve(43, 40, 46, 48, 53, 40);
    curve(64, 16, 60, 6, 56, 18);
    curve(53, 40, 57, 48, 64, 40);
    curve(66, 26, 78, 26, 76, 36);
    curve(74, 48, 63, 46, 66, 34);
    curve(69, 28, 78, 32, 88, 30);
    canvas.drawPath(path, ink);
  }

  @override
  bool shouldRepaint(_PenPainter old) => old.scheme != scheme;
}

class _VoiceArt extends StatelessWidget {
  const _VoiceArt();
  @override
  Widget build(BuildContext context) => CustomPaint(painter: _VoicePainter(Theme.of(context).colorScheme));
}

class _VoicePainter extends CustomPainter {
  const _VoicePainter(this.scheme);
  final ColorScheme scheme;

  static const _levels = [.1, .2, .5, .8, .55, .9, 1.0, .7, .35, .15, .3, .75, .6, .3, .12];

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round;
    final step = size.width / _levels.length;
    for (final (index, level) in _levels.indexed) {
      final x = step * (index + .5);
      final half = level * (size.height - 8) / 2;
      // 中间三根标红，像听出来不对的那个音。
      pen.color = index >= 10 && index <= 12 ? scheme.primary : scheme.onSurface;
      canvas.drawLine(Offset(x, size.height / 2 - half), Offset(x, size.height / 2 + half), pen);
    }
  }

  @override
  bool shouldRepaint(_VoicePainter old) => old.scheme != scheme;
}

/// 刚练完的一轮：对了几个，哪几个还要再练。
class _Results extends StatelessWidget {
  const _Results({required this.marks, required this.onRepeat, required this.more, required this.onMore});

  final List<PracticeMark> marks;
  final VoidCallback onRepeat;
  final int more;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final scheme = Theme.of(context).colorScheme;
    final right = marks.where((mark) => mark.right).length;
    final wrong = marks.length - right;
    final note = TextStyle(fontSize: 14, height: 1.35, color: scheme.onSurfaceVariant);
    return Column(
      key: const ValueKey('practice-results'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          liveRegion: true,
          child: Text(
            wrong == 0 ? s.practiceAllRight(marks.length) : s.practiceSomeRight(right, marks.length),
            style: written(24, height: 1.3, color: scheme.onSurface),
          ),
        ),
        const SizedBox(height: 6),
        const HeadLine(),
        // 没对的排在前面，一眼看到要再练的。
        for (final mark in [...marks.where((mark) => !mark.right), ...marks.where((mark) => mark.right)])
          Container(
            padding: const EdgeInsets.symmetric(vertical: 9),
            decoration: BoxDecoration(border: Border(bottom: Paper.rule(context))),
            child: Row(
              spacing: 12,
              children: [
                Icon(
                  mark.right ? Icons.check : Icons.replay,
                  size: 20,
                  color: mark.right ? scheme.onSurfaceVariant : scheme.primary,
                  semanticLabel: mark.right ? s.dictationRight : s.practiceNotYet,
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(mark.word.text, style: written(20, color: scheme.onSurface)),
                      if (!mark.right && (mark.wrote ?? '').isNotEmpty)
                        Text(s.dictationRead(mark.wrote!), style: note)
                      else if (mark.word.meaning case final meaning?)
                        Text(meaning, maxLines: 1, overflow: TextOverflow.ellipsis, style: note),
                    ],
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 12,
          runSpacing: ReadingLayout.gap,
          children: [
            if (wrong > 0)
              FilledButton(
                key: const ValueKey('practice-repeat'),
                onPressed: onRepeat,
                child: Text(s.practiceRepeat(wrong)),
              ),
            if (more > 0)
              wrong > 0
                  ? OutlinedButton(
                      key: const ValueKey('practice-more'),
                      onPressed: onMore,
                      child: Text(s.practiceMore(more)),
                    )
                  : FilledButton(
                      key: const ValueKey('practice-more'),
                      onPressed: onMore,
                      child: Text(s.practiceMore(more)),
                    ),
          ],
        ),
      ],
    );
  }
}
