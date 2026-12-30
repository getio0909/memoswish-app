import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/domain.dart';
import '../../domain/ports/voice_recorder.dart';
import '../../engine/practice/practice_judge.dart';
import '../audio/pronunciation.dart';
import '../l10n/localization.dart';
import '../layout/notice.dart';
import '../layout/paper.dart';
import '../layout/reading_layout.dart';
import '../providers.dart';
import 'practice_providers.dart';
import 'practice_round.dart';

/// 跟读：看一个词，读出来，看哪个音不对，再和示范比一比。
class SpeakingPage extends ConsumerStatefulWidget {
  const SpeakingPage({super.key, required this.words});
  final List<PracticeWord> words;

  @override
  ConsumerState<SpeakingPage> createState() => _SpeakingPageState();
}

enum _Voice { idle, listening, checking }

class _SpeakingPageState extends ConsumerState<SpeakingPage> with PracticeRound, WidgetsBindingObserver {
  late final PracticeJudge _judge = ref.listenManual(practiceJudgeProvider, (_, _) {}).read();
  late final VoiceRecorder _recorder = ref.read(voiceRecorderProvider);
  StreamSubscription<double>? _levels;
  final _bars = ValueNotifier<List<double>>(const []);
  _Voice _voice = _Voice.idle;
  VoiceFailure? _failure;
  Uint8List? _recording;
  SpeechResult? _result;

  /// 读音查到了才能核对；null 表示还在查。
  bool? _known;
  String? _shown;
  bool _playing = false;

  @override
  List<PracticeWord> get words => widget.words;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _levels = _recorder.levels.listen(
      (level) {
        if (_voice == _Voice.listening) _bars.value = [..._bars.value, level];
      },
      onError: (Object _) {}, // 只影响音量动画。
    );
    unawaited(_lookUp());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // 权限弹窗只会进入 inactive；真正离开时停下。
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) unawaited(_recorder.cancel());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_levels?.cancel());
    unawaited(_recorder.cancel());
    _bars.dispose();
    super.dispose();
  }

  @override
  void reset() {
    // 这一页点了才放示范，每个词都可以重新试。
    silent = false;
    unawaited(_recorder.cancel());
    _voice = _Voice.idle;
    _failure = null;
    _recording = null;
    _result = null;
    _known = null;
    _shown = null;
    _playing = false;
    _bars.value = const [];
    unawaited(_lookUp());
  }

  Future<void> _lookUp() async {
    final looked = word;
    final reading = await _judge.reading(looked.text, looked.language, hint: looked.reading);
    if (!mounted || !identical(looked, word)) return;
    setState(() {
      _known = reading != null;
      _shown = reading == null || reading.isEmpty
          ? null
          : SpeechLanguage.of(looked.language) == SpeechLanguage.english
          ? '/${reading.map((unit) => unit.shown).join(' ')}/'
          : reading.map((unit) => unit.shown).join(' ');
    });
  }

  Future<void> _speak() async {
    final spoken = word;
    PronunciationScope.silence(context);
    await _recorder.stopPlaying();
    if (!mounted) return;
    unawaited(HapticFeedback.selectionClick());
    _bars.value = const [];
    setState(() {
      _voice = _Voice.listening;
      _failure = null;
      _result = null;
      _recording = null;
    });
    try {
      final recording = await _recorder.record();
      if (!mounted || !identical(spoken, word)) return;
      if (recording == null) return setState(() => _voice = _Voice.idle);
      setState(() {
        _voice = _Voice.checking;
        _recording = recording;
      });
      final result = _known == false
          ? null
          : await _judge.listen(_samples(recording), spoken.text, spoken.language, hint: spoken.reading);
      if (!mounted || !identical(spoken, word)) return;
      unawaited(result?.verdict == SpeechVerdict.good ? HapticFeedback.lightImpact() : HapticFeedback.selectionClick());
      setState(() {
        _voice = _Voice.idle;
        _result = result;
        if (result == null) _known = false;
      });
    } on VoiceException catch (error) {
      if (!mounted || !identical(spoken, word)) return;
      setState(() {
        _voice = _Voice.idle;
        _failure = error.failure;
      });
    }
  }

  static Float32List _samples(Uint8List recording) {
    final data = ByteData.sublistView(recording);
    return Float32List.fromList([
      for (var i = 0; i + 1 < recording.length; i += 2) data.getInt16(i, Endian.little) / 32768,
    ]);
  }

  Future<void> _playMine() async {
    final recording = _recording;
    if (recording == null) return;
    PronunciationScope.silence(context);
    setState(() => _playing = true);
    await _recorder.play(recording);
    if (mounted) setState(() => _playing = false);
  }

  Future<void> _playExample() async {
    await _recorder.stopPlaying();
    if (mounted) await say();
  }

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final muted = ref.watch(settingsProvider.select((settings) => settings.muted));
    final result = _result;
    final heard = result != null && result.verdict != SpeechVerdict.unheard;
    final byEar = _known == false && _recording != null && _voice == _Voice.idle;
    final listening = _voice == _Voice.listening;
    return Scaffold(
      appBar: appBar(title: s.practiceSpeaking),
      body: PracticeBody(
        top: [
          if (muted)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Notice(
                message: s.practiceSoundOff,
                action: s.practiceSoundOn,
                onAction: () => unawaited(ref.read(settingsProvider.notifier).setMuted(false)),
              ),
            ),
        ],
        stage: _WordCard(
          word: word,
          reading: word.reading ?? _shown,
          result: heard ? result : null,
          verdict: listening
              ? s.speakingListening
              : _voice == _Voice.checking
              ? s.speakingChecking
              : byEar
              ? s.practiceCompare
              : switch (result?.verdict) {
                  SpeechVerdict.good => s.speakingGood,
                  SpeechVerdict.close => s.speakingClose,
                  SpeechVerdict.different => s.speakingDifferent,
                  SpeechVerdict.unheard => s.speakingUnheard,
                  null => null,
                },
          note: byEar
              ? (silent ? s.speakingByEarAlone : s.speakingByEar)
              : heard
              ? s.speakingScope
              : silent
              ? s.practiceNoVoice(languageName)
              : null,
          wave: listening || _recording != null
              ? ValueListenableBuilder(
                  valueListenable: _bars,
                  builder: (context, bars, _) => CustomPaint(
                    painter: _WavePainter(
                      bars,
                      live: listening,
                      color: listening
                          ? Theme.of(context).colorScheme.primary
                          : Theme.of(context).colorScheme.onSurface,
                    ),
                    size: const Size(double.infinity, 44),
                  ),
                )
              : null,
          onExample: silent || muted || listening ? null : () => unawaited(_playExample()),
          exampleOffered: !silent,
          saying: saying,
          onMine: _recording == null || muted || listening ? null : () => unawaited(_playMine()),
          playing: _playing,
          onAgain: byEar ? () => unawaited(_speak()) : null,
        ),
        bottom: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_failure case final failure?)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Notice(
                  key: const ValueKey('speaking-failure'),
                  tone: NoticeTone.warning,
                  message: failure == VoiceFailure.unavailable ? s.speakingNoMic : s.speakingDenied,
                  action: failure == VoiceFailure.blocked ? s.speakingAllow : null,
                  onAction: () => unawaited(_recorder.openSettings()),
                ),
              ),
            PracticeActions(
              children: [
                if (byEar) ...[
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
                ] else if (heard && _voice == _Voice.idle) ...[
                  OutlinedButton(
                    key: const ValueKey('speaking-again'),
                    onPressed: () => unawaited(_speak()),
                    child: Text(s.speakingAgain),
                  ),
                  FilledButton(
                    key: const ValueKey('practice-next'),
                    onPressed: () => finishWord(right: result.verdict == SpeechVerdict.good),
                    child: Text(nextLabel),
                  ),
                ] else ...[
                  OutlinedButton(
                    key: const ValueKey('practice-next'),
                    onPressed: _voice == _Voice.idle ? () => finishWord(right: false) : null,
                    child: Text(_failure == null && result == null ? s.practiceSkip : nextLabel),
                  ),
                  FilledButton.icon(
                    key: const ValueKey('speaking-record'),
                    onPressed: _voice == _Voice.checking
                        ? null
                        : () => unawaited(listening ? _recorder.finish() : _speak()),
                    icon: Icon(listening ? Icons.stop : Icons.mic, size: 24),
                    label: Text(listening ? s.speakingStop : s.speakingStart),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _WordCard extends StatelessWidget {
  const _WordCard({
    required this.word,
    required this.reading,
    required this.result,
    required this.verdict,
    required this.note,
    required this.wave,
    required this.onExample,
    required this.exampleOffered,
    required this.saying,
    required this.onMine,
    required this.playing,
    required this.onAgain,
  });

  final PracticeWord word;
  final String? reading;
  final SpeechResult? result;
  final String? verdict;
  final String? note;
  final Widget? wave;
  final VoidCallback? onExample;
  final bool exampleOffered;
  final bool saying;
  final VoidCallback? onMine;
  final bool playing;

  /// 由学习者自己比较时，下面的按钮用来判断，重读放到这里。
  final VoidCallback? onAgain;

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final scheme = Theme.of(context).colorScheme;
    final note = TextStyle(fontSize: 14, height: 1.4, color: scheme.onSurfaceVariant);
    final good = result?.verdict == SpeechVerdict.good;
    return PaperCard(
      child: LayoutBuilder(
        builder: (context, area) => SingleChildScrollView(
          child: RuledRest(
            minHeight: area.maxHeight,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 4,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          word.text,
                          key: const ValueKey('speaking-word'),
                          style: written(
                            word.text.characters.length <= 6
                                ? 48
                                : word.text.characters.length <= 14
                                ? 36
                                : 26,
                            height: 1.2,
                            color: scheme.onSurface,
                          ),
                        ),
                      ),
                      if (reading case final reading?)
                        Text(reading, style: ReadingLayout.description.copyWith(color: scheme.onSurface)),
                      if (word.meaning case final meaning?)
                        Text(meaning, maxLines: 2, overflow: TextOverflow.ellipsis, style: note),
                    ],
                  ),
                ),
                const HeadLine(),
                _Row(
                  // 按钮自己带左右边距，文字与下面几行对齐。
                  inset: 4,
                  child: Wrap(
                    spacing: ReadingLayout.gap,
                    children: [
                      if (exampleOffered)
                        TextButton.icon(
                          key: const ValueKey('speaking-example'),
                          style: ReadingLayout.compactButtonStyle,
                          onPressed: onExample,
                          icon: Icon(saying ? Icons.graphic_eq : Icons.volume_up_outlined, size: 20),
                          label: Text(s.speakingExample),
                        ),
                      if (onMine != null)
                        TextButton.icon(
                          key: const ValueKey('speaking-mine'),
                          style: ReadingLayout.compactButtonStyle,
                          onPressed: onMine,
                          icon: Icon(playing ? Icons.graphic_eq : Icons.record_voice_over_outlined, size: 20),
                          label: Text(s.speakingMine),
                        ),
                      if (onAgain != null)
                        TextButton.icon(
                          key: const ValueKey('speaking-again'),
                          style: ReadingLayout.compactButtonStyle,
                          onPressed: onAgain,
                          icon: const Icon(Icons.mic_none, size: 20),
                          label: Text(s.speakingAgain),
                        ),
                    ],
                  ),
                ),
                if (wave case final wave?) _Row(child: ExcludeSemantics(child: wave)),
                if (verdict case final verdict?)
                  _Row(
                    child: Semantics(
                      liveRegion: true,
                      child: Row(
                        spacing: 8,
                        children: [
                          if (good) Icon(Icons.check, size: 24, color: scheme.primary),
                          Expanded(
                            child: Text(
                              verdict,
                              key: const ValueKey('speaking-verdict'),
                              style: written(20, height: 1.3, color: scheme.onSurface),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (result case final result?)
                  _Row(
                    child: SoundTiles(result: result, language: word.language),
                  ),
                if (this.note case final text?) _Row(child: Text(text, style: note)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.child, this.inset = 16});
  final Widget child;
  final double inset;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.symmetric(horizontal: inset, vertical: 10),
    decoration: BoxDecoration(border: Border(bottom: Paper.rule(context))),
    alignment: AlignmentDirectional.centerStart,
    child: child,
  );
}

/// 逐个音列出结果：英语按音标，普通话按字。不对的标红，下面写听起来像什么。
class SoundTiles extends StatelessWidget {
  const SoundTiles({super.key, required this.result, required this.language});
  final SpeechResult result;
  final String language;

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final scheme = Theme.of(context).colorScheme;
    final mandarin = SpeechLanguage.of(language) == SpeechLanguage.mandarin;
    // 说的是别的词时逐音比较没有意义，只给出该读的音。
    final compare = result.verdict != SpeechVerdict.different;
    final tones = [
      if (compare)
        for (final unit in result.units)
          if (unit.heardTone case final heard?) '${unit.text}  ${s.speakingTone('${unit.tone}', '$heard')}',
    ];
    Widget tile(String symbol, {required bool wrong, String? below, String? above}) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (above != null) Text(above, style: written(32, color: wrong ? scheme.primary : scheme.onSurface)),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: wrong ? scheme.primary : Colors.transparent, width: 2)),
          ),
          child: Text(
            symbol,
            style: TextStyle(
              fontSize: above == null ? 30 : 18,
              height: 1.35,
              fontWeight: wrong ? FontWeight.w700 : FontWeight.w400,
              color: wrong ? scheme.primary : scheme.onSurface,
            ),
          ),
        ),
        if (below != null) Text(below, style: TextStyle(fontSize: 14, height: 1.4, color: scheme.onSurfaceVariant)),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        Wrap(
          spacing: mandarin ? 16 : 18,
          runSpacing: 10,
          children: [
            for (final unit in result.units)
              Semantics(
                container: true,
                label: _spokenLabel(context, unit, compare),
                child: ExcludeSemantics(
                  child: mandarin
                      ? tile(
                          unit.shown,
                          above: unit.text,
                          wrong: compare && !unit.correct,
                          below: !compare || unit.correct
                              ? null
                              : unit.heard == null
                              ? s.speakingMissing
                              : s.speakingHeard(unit.heard!),
                        )
                      : Wrap(
                          spacing: 6,
                          runSpacing: 10,
                          children: [
                            for (final sound in unit.sounds)
                              tile(
                                sound.symbol,
                                wrong: compare && !sound.correct,
                                below: !compare || sound.correct
                                    ? null
                                    : sound.missing
                                    ? s.speakingMissing
                                    : s.speakingHeard(sound.heard!),
                              ),
                          ],
                        ),
                ),
              ),
          ],
        ),
        for (final tone in tones) Text(tone, style: const TextStyle(fontSize: 16, height: 1.4)),
      ],
    );
  }

  static String _spokenLabel(BuildContext context, SpokenResult unit, bool compare) {
    final s = stringsOf(context);
    return [
      '${unit.text} ${unit.shown}',
      if (compare && unit.heard != null) s.speakingHeard(unit.heard!),
      if (compare)
        for (final sound in unit.sounds)
          if (!sound.correct && unit.heard == null)
            '${sound.symbol} ${sound.missing ? s.speakingMissing : s.speakingHeard(sound.heard!)}',
    ].join(', ');
  }
}

/// 声音的起伏画成一排竖线，录音时从右边长出来。
class _WavePainter extends CustomPainter {
  const _WavePainter(this.levels, {required this.live, required this.color});

  final List<double> levels;
  final bool live;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const gap = 5.0;
    final count = (size.width / gap).floor();
    final peak = math.max(.06, levels.fold<double>(0, math.max));
    final pen = Paint()
      ..color = color
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;
    final shown = live && levels.length > count ? levels.sublist(levels.length - count) : levels;
    // 录完以后整段缩放到一行里。
    final step = live || shown.length <= count ? 1.0 : shown.length / count;
    final bars = live ? shown.length : math.min(count, shown.length);
    for (var i = 0; i < math.max(bars, live ? count : 0); i++) {
      final level = i < bars ? shown[(i * step).floor()] / peak : 0.0;
      final height = math.max(1.0, math.sqrt(level.clamp(0, 1)) * (size.height - 6)) / 2;
      final x = gap / 2 + i * gap;
      canvas.drawLine(Offset(x, size.height / 2 - height), Offset(x, size.height / 2 + height), pen);
    }
  }

  @override
  bool shouldRepaint(_WavePainter old) => old.levels != levels || old.live != live || old.color != color;
}
