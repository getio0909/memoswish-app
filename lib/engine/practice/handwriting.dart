/// 看懂写在白板上的字：把笔迹画成一行小图交给模型，再与要写的词比较。
///
/// 已经知道要写什么，所以只在同一种文字里认，写得接近也算对；拼错一个字母或写成形近字仍会指出来。
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'onnx_runtime.dart';

/// 一笔：依次相连的 x、y。
typedef Stroke = Float32List;

/// 模型分得清的几类文字；朝鲜文、西里尔文、阿拉伯文等不在其中。
enum WritingScript {
  latin,
  chinese,
  japanese;

  /// [text] 用的文字；含有模型不认识的字时返回 null。
  static WritingScript? of(String text) {
    var latin = false;
    var han = false;
    var kana = false;
    for (final rune in writtenForm(text).runes) {
      if (_isKana(rune)) {
        kana = true;
      } else if (_isHan(rune)) {
        han = true;
      } else if (_isLatin(rune) || _isDigit(rune)) {
        latin = true;
      } else {
        return null;
      }
    }
    if (latin && (han || kana)) return null;
    return kana
        ? japanese
        : han
        ? chinese
        : latin
        ? WritingScript.latin
        : null;
  }

  bool _allows(int rune, bool digits) {
    if (_isDigit(rune)) return digits;
    return switch (this) {
      latin => _isLatin(rune) || rune == 0x27 || rune == 0x2D || rune == 0x2E || rune == 0x20,
      chinese => _isHan(rune),
      japanese => _isHan(rune) || _isKana(rune),
    };
  }
}

bool _isDigit(int rune) => rune >= 0x30 && rune <= 0x39;
bool _isLatin(int rune) =>
    (rune >= 0x41 && rune <= 0x5A) ||
    (rune >= 0x61 && rune <= 0x7A) ||
    (rune >= 0xC0 && rune <= 0x24F && rune != 0xD7 && rune != 0xF7) ||
    (rune >= 0x1E00 && rune <= 0x1EFF);
bool _isKana(int rune) => rune >= 0x3041 && rune <= 0x30FF && rune != 0x30FB;
bool _isHan(int rune) =>
    (rune >= 0x4E00 && rune <= 0x9FFF) ||
    (rune >= 0x3400 && rune <= 0x4DBF) ||
    (rune >= 0x20000 && rune <= 0x323AF) ||
    rune == 0x3005 ||
    rune == 0x3007;

/// 比较时不计大小写、空格和标点。
String writtenForm(String text) {
  final out = StringBuffer();
  for (var rune in text.toLowerCase().runes) {
    if (rune >= 0xFF01 && rune <= 0xFF5E) rune -= 0xFEE0;
    if (rune >= 0x41 && rune <= 0x5A) rune += 0x20;
    if (rune <= 0x40 && !_isDigit(rune)) continue;
    if ((rune >= 0x5B && rune <= 0x60) || (rune >= 0x7B && rune <= 0xBF)) continue;
    if (rune >= 0x2000 && rune <= 0x206F) continue;
    if (rune >= 0x3000 && rune <= 0x3020 && rune != 0x3005 && rune != 0x3007) continue;
    if (rune == 0x30FB || rune == 0xFFFD) continue;
    out.writeCharCode(rune);
  }
  return out.toString();
}

/// [read] 是认出来的字，可能为空；[answer] 是写对了的那个词。
class WritingResult {
  const WritingResult(this.read, {this.answer});
  final String read;
  final String? answer;
  bool get correct => answer != null;
}

class HandwritingReader {
  HandwritingReader(this._runtime, Uint8List model, String letters)
    : _model = _runtime.load(model, inputs: const ['x'], outputs: const [_output], threads: 2),
      _letters = ['', ...letters.split('\n'), ' '];

  static const _output = 'fetch_name_0';
  static const _height = 48;
  static const _minWidth = 320;
  static const _maxWidth = 2400;
  static const _pen = 0.05;
  static const _margin = 0.12;

  /// 要写的词比认出来的最可能的词差这么多以内，也算写对。形近字之间的差距更小，汉字要求更严。
  static const _closeLatin = 4.5;
  static const _closeHan = 1.0;

  final OnnxRuntime _runtime;
  final OnnxModel _model;
  final List<String> _letters;
  late final Map<String, int> _index = {for (final (index, letter) in _letters.indexed) letter: index};
  final _allowed = <(WritingScript, bool), List<int>>{};

  void close() => _model.close();

  /// [answers] 是都算对的写法，至少一个，文字相同。没写对、但里面有模型不认识的字时不下结论，返回 null。
  WritingResult? check(List<Stroke> strokes, List<String> answers) {
    final script = WritingScript.of(answers.first);
    if (script == null || strokes.isEmpty) return const WritingResult('');
    final digits = answers.any((answer) => answer.runes.any(_isDigit));
    final columns = _allowed.putIfAbsent((script, digits), () => _columns(script, digits));
    String? answered;
    var bestGap = double.infinity;
    // 没写对时说出最像的读法：能当一行读就不拆开，拆成几行要清楚得多才算。
    var shown = '';
    var clearest = double.negativeInfinity;
    // 写成几行时逐行认再接起来；分行没有把握，几种分法都试。
    for (final lines in _layouts(strokes)) {
      final steps = [for (final line in lines) ..._probabilities(line, columns)];
      final read = _greedy(steps, columns);
      final top = _score(steps, columns, read);
      if (top - 2 * (lines.length - 1) > clearest) {
        clearest = top - 2 * (lines.length - 1);
        shown = read.trim();
      }
      for (final answer in answers) {
        final same = read.isNotEmpty && writtenForm(read) == writtenForm(answer);
        var gap = double.infinity;
        for (final form in _forms(answer)) {
          gap = math.min(gap, top - _score(steps, columns, form));
        }
        if (same) gap = math.min(gap, 0);
        final close = gap <= (script == WritingScript.latin ? _closeLatin : _closeHan);
        if (gap < bestGap) {
          bestGap = gap;
          answered = close ? answer : null;
        }
      }
    }
    if (answered == null && !answers.every(_knows)) return null;
    return WritingResult(shown, answer: answered);
  }

  /// 越南语的「ệ」这类字母和一些生僻字不在字表里。
  bool _knows(String answer) =>
      _forms(answer).any((form) => form.runes.every((rune) => _index.containsKey(String.fromCharCode(rune))));

  List<int> _columns(WritingScript script, bool digits) => [
    0,
    for (var i = 1; i < _letters.length; i++)
      if (_letters[i].runes.length == 1 && script._allows(_letters[i].runes.first, digits)) i,
  ];

  /// 大小写、空格和句尾标点写不写都行。
  static Set<String> _forms(String answer) {
    final plain = answer.replaceAll(RegExp(r'[^\p{L}\p{N}\p{M} \-]', unicode: true), '').trim();
    final lower = plain.toLowerCase();
    return {
      answer.trim(),
      plain,
      lower,
      if (lower.isNotEmpty) lower.substring(0, 1).toUpperCase() + lower.substring(1),
      plain.replaceAll(' ', ''),
      lower.replaceAll(' ', ''),
      plain.replaceAll('-', ''),
      if (plain.length <= 12) plain.toUpperCase(),
    }..remove('');
  }

  /// 每一步在允许的字上的对数概率；第 0 列是空白。
  List<Float64List> _probabilities(List<Stroke> line, List<int> columns) {
    final image = rasterize(line);
    final width = math.max(image.width, _minWidth);
    final input = Float32List(3 * _height * width);
    for (var y = 0; y < _height; y++) {
      for (var x = 0; x < image.width; x++) {
        final value = 1 - 2 * image.ink[y * image.width + x];
        for (var channel = 0; channel < 3; channel++) {
          input[(channel * _height + y) * width + x] = value;
        }
      }
    }
    final given = _runtime.floats(input, [1, 3, _height, width]);
    final made = _model.run([given]);
    final (:values, :shape) = made.single.read();
    given.free();
    made.single.free();
    final size = shape.last;
    return [
      for (var step = 0; step < shape[shape.length - 2]; step++)
        () {
          final row = Float64List(columns.length);
          var sum = 1e-12;
          for (var i = 0; i < columns.length; i++) {
            sum += row[i] = values[step * size + columns[i]];
          }
          for (var i = 0; i < row.length; i++) {
            row[i] = math.log(math.max(row[i] / sum, 1e-12));
          }
          return row;
        }(),
    ];
  }

  String _greedy(List<Float64List> steps, List<int> columns) {
    final out = StringBuffer();
    var last = 0;
    for (final row in steps) {
      var best = 0;
      for (var i = 1; i < row.length; i++) {
        if (row[i] > row[best]) best = i;
      }
      if (best != 0 && best != last) out.write(_letters[columns[best]]);
      last = best;
    }
    return out.toString();
  }

  /// CTC 前向得分：整段笔迹读作 [text] 的对数概率。
  double _score(List<Float64List> steps, List<int> columns, String text) {
    final labels = <int>[0];
    for (final rune in text.runes) {
      final letter = _index[String.fromCharCode(rune)];
      final column = letter == null ? -1 : _find(columns, letter);
      if (column < 0) return double.negativeInfinity;
      labels
        ..add(column)
        ..add(0);
    }
    var now = Float64List(labels.length)..fillRange(0, labels.length, double.negativeInfinity);
    now[0] = steps.first[0];
    if (labels.length > 1) now[1] = steps.first[labels[1]];
    for (final row in steps.skip(1)) {
      final next = Float64List(labels.length);
      for (var j = 0; j < labels.length; j++) {
        var sum = now[j];
        if (j > 0) sum = logAdd(sum, now[j - 1]);
        if (j > 1 && labels[j] != 0 && labels[j] != labels[j - 2]) sum = logAdd(sum, now[j - 2]);
        next[j] = sum + row[labels[j]];
      }
      now = next;
    }
    return labels.length == 1 ? now[0] : logAdd(now.last, now[now.length - 2]);
  }

  static int _find(List<int> sorted, int value) {
    var low = 0;
    var high = sorted.length - 1;
    while (low <= high) {
      final middle = (low + high) >> 1;
      if (sorted[middle] == value) return middle;
      if (sorted[middle] < value) {
        low = middle + 1;
      } else {
        high = middle - 1;
      }
    }
    return -1;
  }

  /// 把一行笔迹缩放到模型要求的高度；返回每个像素的墨量 0~1。
  static ({Float32List ink, int width}) rasterize(List<Stroke> strokes) {
    final box = _Box.of(strokes);
    // 「一」这样扁的字保持原来的比例，不撑满整个高度。
    final size = math.max(math.max(box.height, box.width * 0.18), 1.0);
    final scale = math.min(
      _height * (1 - 2 * _margin) / size,
      (_maxWidth - 2 * _margin * _height) / math.max(box.width, 1.0),
    );
    const pad = _margin * _height;
    final width = math.max(8, (box.width * scale + 2 * pad).floor());
    final top = (_height - box.height * scale) / 2;
    final ink = Float32List(_height * width);
    const radius = _pen * _height / 2;
    void segment(double ax, double ay, double bx, double by) {
      final left = math.max(0, (math.min(ax, bx) - radius - 1).floor());
      final right = math.min(width - 1, (math.max(ax, bx) + radius + 1).ceil());
      final upper = math.max(0, (math.min(ay, by) - radius - 1).floor());
      final lower = math.min(_height - 1, (math.max(ay, by) + radius + 1).ceil());
      final dx = bx - ax;
      final dy = by - ay;
      final length = dx * dx + dy * dy;
      for (var y = upper; y <= lower; y++) {
        for (var x = left; x <= right; x++) {
          final px = x + 0.5 - ax;
          final py = y + 0.5 - ay;
          final t = length == 0 ? 0.0 : ((px * dx + py * dy) / length).clamp(0.0, 1.0);
          final ex = px - t * dx;
          final ey = py - t * dy;
          final cover = (radius + 0.5 - math.sqrt(ex * ex + ey * ey)).clamp(0.0, 1.0);
          final at = y * width + x;
          if (cover > ink[at]) ink[at] = cover;
        }
      }
    }

    for (final stroke in strokes) {
      double x(int i) => (stroke[i] - box.left) * scale + pad;
      double y(int i) => (stroke[i + 1] - box.top) * scale + top;
      if (stroke.length == 2) segment(x(0), y(0), x(0), y(0));
      for (var i = 2; i < stroke.length; i += 2) {
        segment(x(i - 2), y(i - 2), x(i), y(i));
      }
    }
    return (ink: ink, width: width);
  }

  /// 可能的分行方式：不分行，以及按笔画的高低分成两到四行。
  static List<List<List<Stroke>>> _layouts(List<Stroke> strokes) {
    final layouts = [
      [strokes],
    ];
    if (strokes.length < 2) return layouts;
    final boxes = {
      for (final stroke in strokes) stroke: _Box.of([stroke]),
    };
    final sorted = [...strokes]..sort((a, b) => boxes[a]!.middle.compareTo(boxes[b]!.middle));
    final whole = _Box.of(strokes);
    // 中心之间的空当从大到小切开；太小的空当只是字母高低不同。
    final gaps = [for (var i = 1; i < sorted.length; i++) (boxes[sorted[i]]!.middle - boxes[sorted[i - 1]]!.middle, i)]
      ..sort((a, b) => b.$1.compareTo(a.$1));
    for (var count = 1; count <= 3 && count <= gaps.length; count++) {
      if (gaps[count - 1].$1 < whole.height * 0.12) break;
      final cuts = [0, ...(gaps.take(count).map((gap) => gap.$2).toList()..sort()), sorted.length];
      final lines = [for (var i = 1; i < cuts.length; i++) sorted.sublist(cuts[i - 1], cuts[i])];
      // 点和横会单独落在一行里，这种分法不合理。
      final heights = [for (final line in lines) _Box.of(line).height];
      final widths = [for (final line in lines) _Box.of(line).width];
      final tallest = heights.reduce(math.max);
      if (Iterable<int>.generate(lines.length).every((i) => heights[i] > tallest * 0.35 || widths[i] > tallest * 0.8)) {
        layouts.add(lines);
      }
    }
    return layouts;
  }
}

class _Box {
  _Box.of(List<Stroke> strokes) {
    for (final stroke in strokes) {
      for (var i = 0; i < stroke.length; i += 2) {
        left = math.min(left, stroke[i]);
        right = math.max(right, stroke[i]);
        top = math.min(top, stroke[i + 1]);
        bottom = math.max(bottom, stroke[i + 1]);
      }
    }
  }

  double left = double.infinity;
  double right = double.negativeInfinity;
  double top = double.infinity;
  double bottom = double.negativeInfinity;
  double get width => right - left;
  double get height => bottom - top;
  double get middle => (top + bottom) / 2;
}

double logAdd(double a, double b) {
  if (a < b) (a, b) = (b, a);
  if (b == double.negativeInfinity) return a;
  final gap = b - a;
  return gap < -40 ? a : a + math.log(1 + math.exp(gap));
}
