import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../domain/domain.dart';
import '../accessibility/motion.dart';
import '../audio/pronunciation.dart';
import '../l10n/localization.dart';
import '../layout/deck_labels.dart';
import '../layout/reading_layout.dart';
import 'dictation_page.dart';
import 'speaking_page.dart';

enum PracticeKind { dictation, speaking }

/// 一个词的结果；[wrote] 是写错时认出来的字。
class PracticeMark {
  const PracticeMark(this.word, {required this.right, this.wrote});
  final PracticeWord word;
  final bool right;
  final String? wrote;
}

/// 逐个练 [words]，练完返回每个词的结果；中途离开返回 null。
Future<List<PracticeMark>?> openPracticeRound(BuildContext context, PracticeKind kind, List<PracticeWord> words) =>
    Navigator.of(context).push(
      motionPageRoute<List<PracticeMark>>(
        context,
        // 朗读由这一层接管，页面里的每一次播放都经过它，离开时一起停下。
        builder: (_) => PronunciationScope(
          child: switch (kind) {
            PracticeKind.dictation => DictationPage(words: words),
            PracticeKind.speaking => SpeakingPage(words: words),
          },
        ),
      ),
    );

/// 听写和跟读共用：练到第几个、记下结果、朗读当前的词。
mixin PracticeRound<T extends StatefulWidget> on State<T> {
  List<PracticeWord> get words;

  int index = 0;
  final _marks = <PracticeMark>[];

  /// 放不出这个词的声音。换词时先沿用，听写页读下一个词时再更新，免得题目来回变。
  bool silent = false;
  bool saying = false;

  PracticeWord get word => words[index];
  bool get isLast => index == words.length - 1;

  /// 最后一个词之后回去看结果；只练一个词时没有结果页。
  String get nextLabel {
    final s = stringsOf(context);
    return !isLast ? s.practiceNext : (words.length == 1 ? s.practiceClose : s.practiceFinish);
  }

  /// 换到下一个词之前清掉上一个的状态。
  void reset();

  void finishWord({required bool right, String? wrote}) {
    _marks.add(PracticeMark(word, right: right, wrote: wrote));
    if (isLast) return Navigator.of(context).pop(_marks);
    PronunciationScope.silence(context);
    final language = word.language;
    setState(() {
      index++;
      if (word.language != language) silent = false;
      reset();
    });
  }

  Future<void> say({double pace = 1}) async {
    final spoken = word;
    // 注释不念出来；录音和服务端发音按卡片上的原文和语言查找。
    final value =
        PronunciationText.of(spoken.source, spoken.sourceLanguage, markdown: true, audio: spoken.audio) ??
        PronunciationText.of(spoken.source, spoken.language, markdown: true, audio: spoken.audio);
    if (value == null) return setState(() => silent = true);
    setState(() => saying = true);
    final failure = await PronunciationScope.say(
      context,
      value.saying(spoken.text, spoken.language),
      pace: pace,
      serverPath: '/v1/cards/${Uri.encodeComponent(spoken.card.id)}/pronunciation/${spoken.card.revision}',
    );
    if (!mounted || !identical(spoken, word)) return;
    setState(() {
      saying = false;
      silent = failure != null;
    });
  }

  String get languageName {
    final tag = word.language.toLowerCase();
    return deckLanguages.entries
            .where((entry) => entry.key.toLowerCase().split('-').first == tag.split('-').first)
            .firstOrNull
            ?.value ??
        word.language;
  }

  PreferredSizeWidget appBar({required String title, List<Widget> actions = const []}) => ReadingLayout.appBar(
    context,
    title: title,
    leading: const CloseButton(),
    actions: [
      ...actions,
      Padding(
        padding: const EdgeInsetsDirectional.only(start: 8, end: 16),
        child: Center(
          child: Text(
            '${index + 1} / ${words.length}',
            key: const ValueKey('practice-progress'),
            semanticsLabel: stringsOf(context).practiceProgress(index + 1, words.length),
            textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: ReadingLayout.maxTitleScale),
            style: ReadingLayout.fieldLabel.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
        ),
      ),
    ],
  );
}

/// 页面最下面的一排按钮：左边是次要的，右边是主要的，一样宽。
class PracticeActions extends StatelessWidget {
  const PracticeActions({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    // 大字号时上下排，主要按钮在最上面。
    final stacked = MediaQuery.textScalerOf(context).scale(18) > 26;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: stacked
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: ReadingLayout.gap,
              children: children.reversed.toList(),
            )
          : Row(spacing: 12, children: [for (final child in children) Expanded(child: child)]),
    );
  }
}

/// [stage] 占满 [top] 和 [bottom] 之间的高度；字号很大、剩下的太矮时，上面的部分可以滚动，按钮始终看得见。
/// 横屏时左右分开，写字的地方不用滚动。
class PracticeBody extends StatelessWidget {
  const PracticeBody({super.key, required this.top, required this.stage, required this.bottom, this.scroll});
  final List<Widget> top;
  final Widget stage;
  final Widget bottom;
  final ScrollController? scroll;

  static const _minStage = 230.0;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: LayoutBuilder(
      builder: (context, area) {
        const padding = EdgeInsets.fromLTRB(16, 4, 16, 16);
        Widget column(List<Widget> children) =>
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: children);
        if (area.maxWidth >= 560 && area.maxHeight < 440) {
          return Padding(
            padding: padding,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 16,
              children: [
                Expanded(
                  flex: 2,
                  child: SingleChildScrollView(controller: scroll, child: column([...top, bottom])),
                ),
                Expanded(flex: 3, child: stage),
              ],
            ),
          );
        }
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Padding(
              padding: padding,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: CustomScrollView(
                      controller: scroll,
                      slivers: [
                        SliverToBoxAdapter(child: column(top)),
                        SliverLayoutBuilder(
                          builder: (context, view) => SliverToBoxAdapter(
                            child: SizedBox(
                              height: math.max(_minStage, view.viewportMainAxisExtent - view.precedingScrollExtent),
                              child: stage,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  bottom,
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}
