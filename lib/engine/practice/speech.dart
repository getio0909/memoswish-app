/// 听录音里的每个音是不是该读的音。
///
/// 模型逐帧给出各个音的可能性。这里不让它自由听写，而是问：照着要读的音，和把其中一个音换成别的相比，
/// 哪个更像这段录音。只有换掉以后明显更像，才说这个音不对，并指出听起来像什么。
/// 它只能分辨是哪个音、普通话是第几声，听不出口音好不好听，界面上也不打分。
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'handwriting.dart' show logAdd;
import 'onnx_runtime.dart';
import 'speech_features.dart';
import 'speech_target.dart';

enum SpeechVerdict {
  /// 每个音都对。
  good,

  /// 有几个音不对。
  close,

  /// 整个不像这个词。
  different,

  /// 没有听到说话。
  unheard,
}

/// 一个音的结果。[heard] 是听起来像的音，对的时候为空；[missing] 表示这个音没有读出来。
class SoundResult {
  const SoundResult(this.symbol, {this.heard, this.missing = false});
  final String symbol;
  final String? heard;
  final bool missing;
  bool get correct => heard == null && !missing;
}

/// 一个单词或一个字的结果。[tone] 和 [heardTone] 只在普通话声调不对时有值。
class SpokenResult {
  const SpokenResult(this.text, this.shown, this.sounds, {this.heard, this.tone, this.heardTone});
  final String text;
  final String shown;
  final List<SoundResult> sounds;

  /// 普通话听起来像哪个音节。
  final String? heard;
  final int? tone;
  final int? heardTone;
  bool get correct => heardTone == null && sounds.every((sound) => sound.correct);
}

class SpeechResult {
  const SpeechResult(this.verdict, [this.units = const []]);
  final SpeechVerdict verdict;
  final List<SpokenResult> units;
}

class SpeechListener {
  SpeechListener(
    this._runtime, {
    required Uint8List encoder,
    required Uint8List decoder,
    required Uint8List joiner,
    required List<String> tokens,
    required List<({String name, bool integer, List<int> shape})> states,
  }) : _tokens = tokens,
       _states = states,
       _encoder = _runtime.load(
         encoder,
         inputs: ['x', for (final state in states) state.name],
         outputs: ['encoder_out', for (final state in states) 'new_${state.name}'],
         threads: 2,
       ),
       _decoder = _runtime.load(decoder, inputs: const ['y'], outputs: const ['decoder_out']),
       _joiner = _runtime.load(joiner, inputs: const ['encoder_out', 'decoder_out'], outputs: const ['logit']);

  /// 模型一次看 45 帧，每次前进 32 帧。
  static const _window = 45;
  static const _hop = 32;
  static const _width = 320;

  /// 换成别的音要像这么多（对数似然），才算读错；漏读的音容易误判，要求更高。
  static const _wrong = 3.0;
  static const _dropped = 4.0;

  /// 比自由听到的内容差这么多时，说的是别的词；长句里每个音都会差一点，放宽一些。
  static double _other(int sounds) => 8 + 0.6 * math.max(0, sounds - 6);

  final OnnxRuntime _runtime;
  final List<String> _tokens;
  final List<({String name, bool integer, List<int> shape})> _states;
  final OnnxModel _encoder;
  final OnnxModel _decoder;
  final OnnxModel _joiner;
  late final Map<String, int> _index = {for (final (index, token) in _tokens.indexed) token: index};
  final _contexts = <(int, int), Float32List>{};

  void close() {
    _encoder.close();
    _decoder.close();
    _joiner.close();
  }

  /// [samples] 是 16 kHz 单声道录音，取值 -1~1。
  SpeechResult check(Float32List samples, SpokenTarget target) {
    final speech = trimSpeech(samples);
    if (speech == null) return const SpeechResult(SpeechVerdict.unheard);
    final english = target.language == SpeechLanguage.english;
    final scorer = _Scorer(this, _encode(speech), english);

    // 先定下每个词或字用的是哪种读法。
    final chosen = [for (final unit in target.units) (unit.readings.first, unit.readings.first.tokens)];
    List<int> ids([int? at, List<String>? tokens]) => [
      for (final (index, (_, own)) in chosen.indexed)
        for (final token in index == at ? tokens! : own) _index[token]!,
    ];
    var score = scorer.score(ids());
    for (final (index, unit) in target.units.indexed) {
      for (final reading in unit.readings) {
        for (final tokens in [reading.tokens, ...reading.variants]) {
          if (identical(tokens, chosen[index].$2)) continue;
          final other = scorer.score(ids(index, tokens));
          // 几种读法差不多时用第一种，免得显示少见的读音。
          if (other > score + (identical(tokens, reading.tokens) ? 0.5 : 0)) {
            score = other;
            chosen[index] = (reading, tokens);
          }
        }
      }
    }

    final all = ids();
    final free = scorer.listen();
    final heardScore = scorer.score(free);
    final limit = _other(all.length);
    if (free.isEmpty && heardScore - score > limit) return const SpeechResult(SpeechVerdict.unheard);
    final careful = all.length > 14;
    var at = 0;
    var wrong = 0;
    final corrected = <int>[];
    final units = <SpokenResult>[];
    for (final (index, unit) in target.units.indexed) {
      final (reading, tokens) = chosen[index];
      final sounds = <SoundResult>[];
      String? heardSyllable;
      int? heardTone;
      for (final (offset, token) in tokens.indexed) {
        final place = at + offset;
        var best = _wrong;
        String? heard;
        var missing = false;
        for (final other in english ? _englishOthers(token, careful) : _mandarinOthers(token, careful)) {
          final gain =
              scorer.score([...all.take(place), _index[other]!, ...all.skip(place + 1)]) -
              score -
              (_alike(token, other) ? 4 : 0);
          if (gain > best) {
            best = gain;
            heard = other;
          }
        }
        if (all.length > 1 && !(english && _mayDrop([for (final (_, tokens) in chosen) ...tokens], place))) {
          final gain = scorer.score([...all.take(place), ...all.skip(place + 1)]) - score;
          if (gain > math.max(best, _dropped)) {
            heard = null;
            missing = true;
          }
        }
        if (heard != null || missing) wrong++;
        if (!missing) corrected.add(heard == null ? all[place] : _index[heard]!);
        if (english) {
          sounds.add(SoundResult(ipaSymbol(token), heard: heard == null ? null : ipaSymbol(heard), missing: missing));
          continue;
        }
        if (heard == null) {
          sounds.add(SoundResult(token, missing: missing));
          continue;
        }
        heardSyllable = [for (final (i, own) in tokens.indexed) i == offset ? heard : own].join();
        final (plainOwn, toneOwn) = pinyinTone(token);
        final (plainHeard, toneHeard) = pinyinTone(heard);
        if (plainOwn == plainHeard) {
          heardTone = toneHeard;
          sounds.add(SoundResult(token));
        } else {
          sounds.add(SoundResult(token, heard: heard));
          if (toneOwn != toneHeard) heardTone = toneHeard;
        }
      }
      at += tokens.length;
      units.add(
        SpokenResult(
          unit.text,
          reading.shown,
          sounds,
          heard: heardSyllable,
          tone: heardTone == null ? null : pinyinTone(reading.shown).$2,
          heardTone: heardTone,
        ),
      );
    }
    // 改掉听出来的那几个音以后仍然不像，说的就不是这个词。
    final other = heardScore - (wrong == 0 ? score : scorer.score(corrected)) > limit;
    final verdict = other || (wrong > 1 && wrong * 2 > all.length)
        ? SpeechVerdict.different
        : wrong == 0
        ? SpeechVerdict.good
        : SpeechVerdict.close;
    return SpeechResult(verdict, units);
  }

  static Iterable<String> _englishOthers(String token, bool careful) {
    final phone = englishPhone(token);
    final stress = token == phone ? '' : token.substring(phone.length);
    final pool = careful
        ? _confusable[phone] ?? const <String>[]
        : stress.isEmpty
        ? englishConsonants
        : englishVowels;
    return [
      for (final other in pool)
        if (other != phone) '$other$stress',
    ];
  }

  Iterable<String> _mandarinOthers(String token, bool careful) {
    if (mandarinInitials.contains(token)) return mandarinInitials.where((other) => other != token);
    final (plain, tone) = pinyinTone(token);
    return {
      for (var other = 1; other <= 4; other++) withTone(plain, other),
      if (!careful) ...mandarinFinals.where((other) => pinyinTone(other).$2 == tone),
    }.where((other) => other != token && _index.containsKey(other));
  }

  /// 各地口音里本来就会互换的音，不算错。
  static bool _alike(String token, String other) {
    final pair = {englishPhone(token), englishPhone(other)};
    if (_accents.any(pair.containsAll)) return true;
    // 非重读元音本来就含混。
    return token.endsWith('0') && englishVowels.contains(englishPhone(token)) && pair.intersection(_weak).length == 2;
  }

  static const _accents = [
    {'AA', 'AO'},
    {'AA', 'AH'},
    {'AE', 'AA'},
    {'T', 'D'},
    {'AO', 'OW'},
    {'ER', 'AH'},
    {'ER', 'AA'},
  ];
  static const _weak = {'AH', 'IH', 'EH', 'IY', 'ER', 'UH', 'AE'};

  /// 英式发音里元音后面的 r 不读，词尾连着辅音的 t、d 也常常不出声。
  static bool _mayDrop(List<String> tokens, int at) {
    final token = englishPhone(tokens[at]);
    final after = at == 0 ? null : englishPhone(tokens[at - 1]);
    if (after == null) return false;
    if (token == 'R') return englishVowels.contains(after);
    return (token == 'T' || token == 'D') && at == tokens.length - 1 && !englishVowels.contains(after);
  }

  /// 长句只核对学习者常混的音。
  static const _confusable = {
    'TH': ['S', 'T', 'F', 'Z'],
    'DH': ['D', 'Z', 'L', 'V'],
    'V': ['W', 'F', 'B'],
    'W': ['V', 'R'],
    'L': ['R', 'N', 'W'],
    'R': ['L', 'W', 'ZH'],
    'N': ['L', 'NG', 'M'],
    'NG': ['N', 'M'],
    'M': ['N'],
    'S': ['TH', 'SH', 'Z'],
    'Z': ['S', 'JH', 'DH'],
    'SH': ['S', 'CH', 'ZH'],
    'ZH': ['SH', 'JH', 'Z'],
    'CH': ['SH', 'JH', 'T'],
    'JH': ['CH', 'ZH', 'Z'],
    'F': ['HH', 'V', 'P'],
    'HH': ['F', 'K'],
    'B': ['P', 'V'],
    'P': ['B', 'F'],
    'T': ['D', 'CH', 'K'],
    'D': ['T', 'DH', 'G'],
    'K': ['G', 'T'],
    'G': ['K', 'D'],
    'IY': ['IH', 'EY'],
    'IH': ['IY', 'EH'],
    'EH': ['AE', 'EY', 'IH'],
    'AE': ['EH', 'AH'],
    'AH': ['AA', 'AO', 'AE'],
    'AA': ['AH', 'AE', 'OW'],
    'AO': ['OW', 'AW'],
    'OW': ['AO', 'AW', 'UW'],
    'UW': ['UH', 'OW'],
    'UH': ['UW', 'AH'],
    'EY': ['EH', 'AY', 'IY'],
    'AY': ['EY', 'AE'],
    'AW': ['AO', 'OW'],
    'OY': ['AO', 'AY'],
    'ER': ['AO', 'EH'],
  };

  /// 逐块编码；返回每 40 毫秒一行的特征。
  Float32List _encode(Float32List speech) {
    // 前后留出静音，词的开头和结尾才听得全。
    const lead = speechSampleRate * 3 ~/ 10;
    const tail = speechSampleRate * 8 ~/ 10;
    final padded = Float32List(lead + speech.length + tail)..setAll(lead, speech);
    final features = speechFeatures(padded);
    final frames = features.length ~/ speechBands;
    var states = [
      for (final state in _states)
        () {
          final length = state.shape.fold(1, (a, b) => a * b);
          return state.integer
              ? _runtime.integers(List.filled(length, 0), state.shape)
              : _runtime.floats(Float32List(length), state.shape);
        }(),
    ];
    final rows = BytesBuilder(copy: false);
    for (var start = 0; start + _window <= frames; start += _hop) {
      final input = _runtime.floats(
        Float32List.sublistView(features, start * speechBands, (start + _window) * speechBands),
        const [1, _window, speechBands],
      );
      final made = _encoder.run([input, ...states]);
      rows.add(made.first.read().values.buffer.asUint8List());
      input.free();
      made.first.free();
      for (final state in states) {
        state.free();
      }
      states = made.sublist(1);
    }
    for (final state in states) {
      state.free();
    }
    return rows.takeBytes().buffer.asFloat32List();
  }

  Float32List _context(int before, int last) => _contexts.putIfAbsent((before, last), () {
    final input = _runtime.integers([before, last], const [1, 2]);
    final made = _decoder.run([input]);
    input.free();
    final values = made.single.read().values;
    made.single.free();
    return values;
  });
}

class _Scorer {
  _Scorer(this._listener, this._rows, bool english)
    : _frames = _rows.length ~/ SpeechListener._width,
      // 词表前三项是空白和占位符，其后英语音素在前，拼音在后。
      _first = english ? 3 : _split(_listener._tokens),
      _end = english ? _split(_listener._tokens) : _listener._tokens.length;

  static int _split(List<String> tokens) => tokens.indexOf('a');

  final SpeechListener _listener;
  final Float32List _rows;
  final int _frames;
  final int _first;
  final int _end;
  final _likely = <(int, int), Float32List>{};

  /// 刚读完 [before]、[last] 时，每一帧接下来是空白（第 0 列）或各个音的对数概率。
  Float32List _after(int before, int last) => _likely.putIfAbsent((before, last), () {
    final context = _listener._context(before, last);
    final repeated = Float32List(_rows.length);
    for (var frame = 0; frame < _frames; frame++) {
      repeated.setAll(frame * SpeechListener._width, context);
    }
    final runtime = _listener._runtime;
    final shape = [_frames, SpeechListener._width];
    final given = [runtime.floats(_rows, shape), runtime.floats(repeated, shape)];
    final made = _listener._joiner.run(given);
    final (:values, shape: outShape) = made.single.read();
    for (final value in [...given, ...made]) {
      value.free();
    }
    final size = outShape.last;
    final columns = _end - _first + 1;
    final out = Float32List(_frames * columns);
    for (var frame = 0; frame < _frames; frame++) {
      final row = frame * size;
      var top = values[row];
      for (var i = _first; i < _end; i++) {
        top = math.max(top, values[row + i]);
      }
      var sum = math.exp(values[row] - top);
      for (var i = _first; i < _end; i++) {
        sum += math.exp(values[row + i] - top);
      }
      final total = top + math.log(sum);
      out[frame * columns] = values[row] - total;
      for (var i = _first; i < _end; i++) {
        out[frame * columns + i - _first + 1] = values[row + i] - total;
      }
    }
    return out;
  });

  Float32List _at(List<int> ids, int count) =>
      _after(count < 2 ? (count == 1 ? 0 : -1) : ids[count - 2], count < 1 ? 0 : ids[count - 1]);

  /// 整段录音依次读作 [ids] 的对数似然，每帧最多一个音。
  double score(List<int> ids) {
    final columns = _end - _first + 1;
    final tables = [for (var i = 0; i <= ids.length; i++) _at(ids, i)];
    final now = Float64List(ids.length + 1)..fillRange(1, ids.length + 1, double.negativeInfinity);
    for (var frame = 0; frame < _frames; frame++) {
      final row = frame * columns;
      for (var i = ids.length; i >= 0; i--) {
        final stay = now[i] + tables[i][row];
        now[i] = i == 0 ? stay : logAdd(stay, now[i - 1] + tables[i - 1][row + ids[i - 1] - _first + 1]);
      }
    }
    return now.last;
  }

  /// 不管要读什么，直接听到了哪些音；稍稍压低空白，短词才不会整个漏掉。
  List<int> listen() {
    final columns = _end - _first + 1;
    final heard = <int>[];
    for (var frame = 0; frame < _frames; frame++) {
      final table = _at(heard, heard.length);
      final row = frame * columns;
      var best = 0;
      var top = table[row] - 2;
      for (var i = 1; i < columns; i++) {
        if (table[row + i] > top) {
          best = i;
          top = table[row + i];
        }
      }
      if (best != 0) heard.add(best + _first - 1);
    }
    return heard;
  }
}

/// 去掉前后的安静部分并调整音量；几乎没有声音时返回 null。
Float32List? trimSpeech(Float32List samples) {
  const step = speechSampleRate ~/ 50;
  final levels = [
    for (var at = 0; at + step <= samples.length; at += step)
      () {
        var sum = 0.0;
        for (var i = at; i < at + step; i++) {
          sum += samples[i] * samples[i];
        }
        return math.sqrt(sum / step);
      }(),
  ];
  if (levels.isEmpty) return null;
  final sorted = [...levels]..sort();
  final noise = sorted[sorted.length ~/ 10];
  final loud = sorted[(sorted.length * 0.98).floor().clamp(0, sorted.length - 1)];
  if (loud < 0.003 || loud < noise * 1.5) return null;
  final threshold = math.min(math.max(noise * 2, loud * 0.04), loud * 0.5);
  final first = math.max(0, levels.indexWhere((level) => level > threshold) - 8);
  final last = math.min(levels.length, levels.lastIndexWhere((level) => level > threshold) + 11);
  final out = Float32List.fromList(samples.sublist(first * step, last * step));
  final gain = math.min(0.12 / loud, 20.0);
  for (var i = 0; i < out.length; i++) {
    out[i] = (out[i] * gain).clamp(-1.0, 1.0);
  }
  return out;
}
