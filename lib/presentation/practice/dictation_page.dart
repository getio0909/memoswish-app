import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/domain.dart';
import '../../engine/practice/practice_judge.dart';
import '../feed/widgets/flip_card.dart';
import '../l10n/localization.dart';
import '../layout/labeled_field.dart';
import '../layout/notice.dart';
import '../layout/paper.dart';
import '../layout/reading_layout.dart';
import '../providers.dart';
import 'practice_providers.dart';
import 'practice_round.dart';
import 'whiteboard.dart';

enum _Step {
  writing,
  checking,
  right,
  wrong,

  /// 手机不能判断，或者直接看了答案，由学习者自己对照。
  compare,
}

/// 听写：听一个词，写在白板上，再翻过来看答案。
class DictationPage extends ConsumerStatefulWidget {
  const DictationPage({super.key, required this.words});
  final List<PracticeWord> words;

  @override
  ConsumerState<DictationPage> createState() => _DictationPageState();
}

class _DictationPageState extends ConsumerState<DictationPage> with PracticeRound {
  final _board = WhiteboardController();
  final _typed = TextEditingController();
  final _typing = FocusNode();
  final _scroll = ScrollController();
  late final PracticeJudge _judge = ref.listenManual(practiceJudgeProvider, (_, _) {}).read();
  _Step _step = _Step.writing;
  bool? _keyboard;
  bool _gaveUp = false;
  bool _started = false;
  String? _read;

  @override
  List<PracticeWord> get words => widget.words;

  @override
  void initState() {
    super.initState();
    _board.addListener(_onInk);
    // 模型要读一会儿，趁学习者写第一个词时准备好。
    unawaited(_judge.ready);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(say());
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 用读屏时画不了笔画，直接给键盘。
    _keyboard ??= MediaQuery.accessibleNavigationOf(context);
  }

  @override
  void dispose() {
    _board.dispose();
    _typed.dispose();
    _typing.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onInk() {
    if (!mounted || _started != _board.isEmpty) return;
    setState(() => _started = !_board.isEmpty);
  }

  @override
  void reset() {
    _step = _Step.writing;
    _gaveUp = false;
    _read = null;
    _typed.clear();
    _board.clear();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(say());
    });
  }

  Future<void> _check() async {
    final checked = word;
    if (_keyboard!) {
      final typed = _typed.text.trim();
      final right = checked.answers.any((answer) => writtenForm(answer) == writtenForm(typed));
      return _show(right ? _Step.right : _Step.wrong, typed);
    }
    if (!_judge.canRead(checked.text)) return _show(_Step.compare, null);
    setState(() => _step = _Step.checking);
    final result = await _judge.read(_board.strokes, checked.answers);
    if (!mounted || !identical(checked, word) || _step != _Step.checking) return;
    _show(
      result == null
          ? _Step.compare
          : result.correct
          ? _Step.right
          : _Step.wrong,
      // 把一个词拆开写时，中间认出来的空格没有意义。
      word.text.contains(' ') ? result?.read : result?.read.replaceAll(' ', ''),
    );
  }

  void _show(_Step step, String? read) {
    _typing.unfocus();
    // 整页能滚动时，结果写在最上面。
    if (_scroll.hasClients) _scroll.jumpTo(0);
    if (step == _Step.right) {
      HapticFeedback.lightImpact();
    } else {
      HapticFeedback.selectionClick();
    }
    setState(() {
      _step = step;
      _read = read;
    });
  }

  void _again() {
    _typed.clear();
    _board.clear();
    setState(() {
      _step = _Step.writing;
      _gaveUp = false;
      _read = null;
    });
    if (_keyboard!) _typing.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final settings = ref.watch(settingsProvider);
    final writing = _step == _Step.writing || _step == _Step.checking;
    final keyboard = _keyboard!;
    final script = WritingScript.of(word.text);
    final characters = writtenForm(word.text).runes.length;
    final cells = (script == WritingScript.chinese || script == WritingScript.japanese) && characters <= 9
        ? characters
        : 0;
    final scale = MediaQuery.textScalerOf(context).scale(1);
    return Scaffold(
      appBar: appBar(
        title: s.practiceDictation,
        actions: [
          IconButton(
            key: const ValueKey('dictation-keyboard'),
            style: ReadingLayout.buttonStyle,
            tooltip: keyboard ? s.dictationHand : s.dictationType,
            onPressed: writing
                ? () {
                    setState(() => _keyboard = !keyboard);
                    if (!keyboard) _typing.requestFocus();
                  }
                : null,
            icon: Icon(keyboard ? Icons.draw_outlined : Icons.keyboard_outlined),
          ),
        ],
      ),
      body: PracticeBody(
        scroll: _scroll,
        top: [
          if (settings.muted)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Notice(
                message: s.practiceSoundOff,
                action: s.practiceSoundOn,
                onAction: () async {
                  await ref.read(settingsProvider.notifier).setMuted(false);
                  if (!mounted) return;
                  silent = false;
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) unawaited(say());
                  });
                },
              ),
            ),
          ConstrainedBox(
            constraints: BoxConstraints(minHeight: 136 * math.max(1, scale)),
            child: FlipCard(
              // 换词时直接换一张新卡：翻回来的动画会露出下一个词的答案。
              key: ValueKey(index),
              showBack: !writing,
              front: _Prompt(
                word: word,
                mode: silent || settings.muted
                    ? word.meaning == null
                          ? _PromptMode.copy
                          : _PromptMode.meaning
                    : _PromptMode.listen,
                languageName: silent ? languageName : null,
                covered: _started || _typed.text.isNotEmpty,
                saying: saying,
                onPlay: () => unawaited(say()),
                onSlow: () => unawaited(say(pace: .6)),
              ),
              back: _Answer(
                word: word,
                step: _step,
                gaveUp: _gaveUp,
                read: _read,
                typed: keyboard,
                onPlay: silent || settings.muted ? null : () => unawaited(say()),
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        stage: keyboard
            ? Align(
                alignment: Alignment.topCenter,
                child: LabeledField(
                  label: s.dictationTypeLabel,
                  child: TextField(
                    key: const ValueKey('dictation-field'),
                    controller: _typed,
                    focusNode: _typing,
                    readOnly: !writing,
                    autocorrect: false,
                    enableSuggestions: false,
                    textInputAction: TextInputAction.done,
                    style: written(24),
                    onChanged: (_) => setState(() {}),
                    onSubmitted: (text) {
                      if (writing && text.trim().isNotEmpty) unawaited(_check());
                    },
                  ),
                ),
              )
            : Whiteboard(
                key: const ValueKey('dictation-board'),
                controller: _board,
                enabled: _step == _Step.writing,
                cells: cells,
                mark: _step == _Step.right ? const RedTick() : null,
                // 手机认错时由学习者改判。
                action: _step == _Step.wrong && !_gaveUp
                    ? TextButton(
                        key: const ValueKey('dictation-mine'),
                        style: ReadingLayout.compactButtonStyle,
                        onPressed: () => _show(_Step.right, null),
                        child: Text(s.dictationMine),
                      )
                    : null,
              ),
        bottom: PracticeActions(
          children: switch (_step) {
            _Step.writing || _Step.checking => [
              OutlinedButton(
                key: const ValueKey('dictation-reveal'),
                onPressed: _step == _Step.checking
                    ? null
                    : () {
                        _gaveUp = true;
                        _show(_Step.wrong, null);
                      },
                child: Text(s.dictationReveal),
              ),
              ListenableBuilder(
                listenable: Listenable.merge([_board, _typed]),
                builder: (context, _) => FilledButton(
                  key: const ValueKey('dictation-check'),
                  onPressed: _step == _Step.checking || (keyboard ? _typed.text.trim().isEmpty : _board.isEmpty)
                      ? null
                      : () => unawaited(_check()),
                  child: Text(s.dictationCheck),
                ),
              ),
            ],
            _Step.compare => [
              OutlinedButton(
                key: const ValueKey('practice-not-yet'),
                onPressed: () => finishWord(right: false),
                child: Text(s.practiceNotYet),
              ),
              FilledButton(
                key: const ValueKey('practice-self-right'),
                onPressed: () => finishWord(right: true),
                child: Text(s.practiceSelfRight),
              ),
            ],
            _Step.right => [
              FilledButton(
                key: const ValueKey('practice-next'),
                onPressed: () => finishWord(right: true),
                child: Text(nextLabel),
              ),
            ],
            _Step.wrong => [
              OutlinedButton(key: const ValueKey('dictation-again'), onPressed: _again, child: Text(s.dictationAgain)),
              FilledButton(
                key: const ValueKey('practice-next'),
                onPressed: () => finishWord(right: false, wrote: _read),
                child: Text(nextLabel),
              ),
            ],
          },
        ),
      ),
    );
  }
}

enum _PromptMode { listen, meaning, copy }

class _Prompt extends StatelessWidget {
  const _Prompt({
    required this.word,
    required this.mode,
    required this.languageName,
    required this.covered,
    required this.saying,
    required this.onPlay,
    required this.onSlow,
  });

  final PracticeWord word;
  final _PromptMode mode;

  /// 放不出声音时说明是哪种语言。
  final String? languageName;
  final bool covered;
  final bool saying;
  final VoidCallback onPlay;
  final VoidCallback onSlow;

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final scheme = Theme.of(context).colorScheme;
    final note = TextStyle(fontSize: 14, height: 1.35, color: scheme.onSurfaceVariant);
    final meaning = word.meaning;
    // 大字号时按钮在上、文字在下，不把说明挤成一列。
    final large = MediaQuery.textScalerOf(context).scale(20) > 26;
    final slow = TextButton(
      key: const ValueKey('dictation-slow'),
      style: ReadingLayout.compactButtonStyle,
      onPressed: onSlow,
      child: Text(s.dictationSlow),
    );
    final play = Tooltip(
      message: s.dictationReplay,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        label: s.dictationReplay,
        child: ExcludeSemantics(
          child: FilledButton(
            key: const ValueKey('dictation-play'),
            style: FilledButton.styleFrom(
              minimumSize: const Size.square(64),
              maximumSize: const Size.square(64),
              padding: EdgeInsets.zero,
            ),
            onPressed: onPlay,
            child: Icon(saying ? Icons.graphic_eq : Icons.volume_up, size: 30),
          ),
        ),
      ),
    );
    final listen = mode == _PromptMode.listen;
    final question = [
      Text(switch (mode) {
        _PromptMode.listen => s.dictationListen,
        _PromptMode.meaning => s.dictationFromMeaning,
        _PromptMode.copy => s.dictationCopy,
      }, style: written(listen ? 20 : 17, color: scheme.onSurface)),
      if (mode == _PromptMode.copy && !covered)
        Text(word.text, style: written(28, color: scheme.onSurface))
      else if (meaning != null)
        Text(
          meaning,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: mode == _PromptMode.meaning ? written(24, color: scheme.onSurface) : note,
        ),
      if (languageName case final language?) Text(s.practiceNoVoice(language), style: note),
    ];
    return PaperCard(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
        child: large
            ? Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: [
                  if (listen)
                    Row(
                      spacing: 14,
                      children: [
                        play,
                        Flexible(child: slow),
                      ],
                    ),
                  ...question,
                ],
              )
            : Row(
                spacing: 14,
                children: [
                  if (listen) play,
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 4,
                      children: question,
                    ),
                  ),
                  if (listen) slow,
                ],
              ),
      ),
    );
  }
}

class _Answer extends StatelessWidget {
  const _Answer({
    required this.word,
    required this.step,
    required this.gaveUp,
    required this.read,
    required this.typed,
    required this.onPlay,
  });

  final PracticeWord word;
  final _Step step;
  final bool gaveUp;
  final String? read;

  /// 用键盘写的就在下面的框里，不必再说一遍。
  final bool typed;
  final VoidCallback? onPlay;

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final scheme = Theme.of(context).colorScheme;
    final wrong = step == _Step.wrong && !gaveUp;
    final read = this.read ?? '';
    final note = TextStyle(fontSize: 14, height: 1.35, color: scheme.onSurfaceVariant);
    final details = [?word.reading, ?word.meaning].join('  ');
    return PaperCard(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 3,
                children: [
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      gaveUp
                          ? s.dictationAnswer
                          : switch (step) {
                              _Step.right => s.dictationRight,
                              _Step.compare => s.practiceCompare,
                              _ => s.dictationWrong,
                            },
                      key: const ValueKey('dictation-verdict'),
                      style: written(17, color: wrong ? scheme.primary : scheme.onSurfaceVariant),
                    ),
                  ),
                  Text.rich(
                    TextSpan(
                      children: wrong && read.isNotEmpty ? _marked(word.text, read, scheme.primary) : null,
                      text: wrong && read.isNotEmpty ? null : word.text,
                    ),
                    key: const ValueKey('dictation-answer'),
                    semanticsLabel: word.text,
                    style: written(28, height: 1.25, color: scheme.onSurface),
                  ),
                  if (details.isNotEmpty) Text(details, maxLines: 2, overflow: TextOverflow.ellipsis, style: note),
                  if (wrong && !typed) Text(read.isEmpty ? s.dictationUnread : s.dictationRead(read), style: note),
                ],
              ),
            ),
            if (onPlay case final onPlay?)
              IconButton(
                style: ReadingLayout.buttonStyle,
                tooltip: s.pronunciationSpeak(word.text),
                onPressed: onPlay,
                icon: const Icon(Icons.volume_up_outlined),
              ),
          ],
        ),
      ),
    );
  }

  /// 答案里没有写对的字标红、加下划线。
  static List<InlineSpan> _marked(String answer, String read, Color red) {
    final letters = answer.characters.toList();
    final kept = matchedLetters(letters, read.characters.toList());
    return [
      for (final (index, letter) in letters.indexed)
        TextSpan(
          text: letter,
          style: kept.contains(index) || writtenForm(letter).isEmpty
              ? null
              : TextStyle(
                  color: red,
                  decoration: TextDecoration.underline,
                  decorationColor: red,
                  decorationThickness: 1.5,
                ),
        ),
    ];
  }
}

/// [answer] 里按次序出现在 [read] 中的字的下标（最长公共子序列）。
Set<int> matchedLetters(List<String> answer, List<String> read) {
  final a = [for (final letter in answer) writtenForm(letter)];
  final b = [for (final letter in read) writtenForm(letter)]..removeWhere((letter) => letter.isEmpty);
  final longest = List.generate(a.length + 1, (_) => List.filled(b.length + 1, 0));
  for (var i = a.length - 1; i >= 0; i--) {
    for (var j = b.length - 1; j >= 0; j--) {
      longest[i][j] = a[i].isNotEmpty && a[i] == b[j]
          ? longest[i + 1][j + 1] + 1
          : math.max(longest[i + 1][j], longest[i][j + 1]);
    }
  }
  final kept = <int>{};
  for (var i = 0, j = 0; i < a.length && j < b.length;) {
    if (a[i].isNotEmpty && a[i] == b[j]) {
      kept.add(i++);
      j++;
    } else if (longest[i + 1][j] >= longest[i][j + 1]) {
      i++;
    } else {
      j++;
    }
  }
  return kept;
}
