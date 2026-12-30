/// 录音转成语音模型的输入：每 10 毫秒一帧、80 个梅尔频带的对数能量，算法与训练时用的 Kaldi 一致。
library;

import 'dart:math' as math;
import 'dart:typed_data';

const speechSampleRate = 16000;
const speechBands = 80;

const _frame = 400;
const _shift = 160;
const _fft = 512;
const _low = 20.0;
const _high = speechSampleRate / 2 - 400;
const _preemphasis = 0.97;
const _floor = 1.1920928955078125e-7;

final _window = Float64List.fromList([
  for (var i = 0; i < _frame; i++) math.pow(0.5 - 0.5 * math.cos(2 * math.pi * i / (_frame - 1)), 0.85).toDouble(),
]);

/// 每个频带：起始频点和各频点的权重。
final List<(int, Float64List)> _bands = () {
  double mel(double hertz) => 1127 * math.log(1 + hertz / 700);
  final low = mel(_low);
  final step = (mel(_high) - low) / (speechBands + 1);
  return [
    for (var band = 0; band < speechBands; band++)
      () {
        final left = low + band * step;
        final center = left + step;
        final right = center + step;
        var first = -1;
        final weights = <double>[];
        for (var bin = 0; bin < _fft ~/ 2; bin++) {
          final at = mel(bin * speechSampleRate / _fft);
          if (at <= left || at >= right) continue;
          if (first < 0) first = bin;
          weights.add(at <= center ? (at - left) / step : (right - at) / step);
        }
        return (math.max(first, 0), Float64List.fromList(weights));
      }(),
  ];
}();

/// 返回逐帧相连的对数能量；帧数为 `长度 / [speechBands]`。
Float32List speechFeatures(Float32List samples) {
  final frames = (samples.length + _shift ~/ 2) ~/ _shift;
  final out = Float32List(frames * speechBands);
  final real = Float64List(_fft);
  final imaginary = Float64List(_fft);
  double sample(int at) {
    // 首尾不足一帧时镜像补齐。
    while (at < 0 || at >= samples.length) {
      at = at < 0 ? -at - 1 : 2 * samples.length - 1 - at;
    }
    return samples[at];
  }

  for (var frame = 0; frame < frames; frame++) {
    final start = frame * _shift + _shift ~/ 2 - _frame ~/ 2;
    var mean = 0.0;
    for (var i = 0; i < _frame; i++) {
      mean += real[i] = sample(start + i);
    }
    mean /= _frame;
    for (var i = 0; i < _frame; i++) {
      real[i] -= mean;
    }
    for (var i = _frame - 1; i > 0; i--) {
      real[i] = (real[i] - _preemphasis * real[i - 1]) * _window[i];
    }
    real[0] = (real[0] - _preemphasis * real[0]) * _window[0];
    real.fillRange(_frame, _fft, 0);
    imaginary.fillRange(0, _fft, 0);
    _transform(real, imaginary);
    for (final (band, (first, weights)) in _bands.indexed) {
      var energy = 0.0;
      for (var i = 0; i < weights.length; i++) {
        final bin = first + i;
        energy += weights[i] * (real[bin] * real[bin] + imaginary[bin] * imaginary[bin]);
      }
      out[frame * speechBands + band] = math.log(math.max(energy, _floor));
    }
  }
  return out;
}

/// 原地基 2 快速傅里叶变换。
void _transform(Float64List real, Float64List imaginary) {
  final n = real.length;
  for (var i = 1, j = 0; i < n; i++) {
    var bit = n >> 1;
    for (; j & bit != 0; bit >>= 1) {
      j ^= bit;
    }
    j ^= bit;
    if (i < j) {
      final a = real[i];
      real[i] = real[j];
      real[j] = a;
      final b = imaginary[i];
      imaginary[i] = imaginary[j];
      imaginary[j] = b;
    }
  }
  for (var size = 2; size <= n; size <<= 1) {
    final angle = -2 * math.pi / size;
    final half = size >> 1;
    for (var k = 0; k < half; k++) {
      final c = math.cos(angle * k);
      final s = math.sin(angle * k);
      for (var i = k; i < n; i += size) {
        final j = i + half;
        final a = real[j] * c - imaginary[j] * s;
        final b = real[j] * s + imaginary[j] * c;
        real[j] = real[i] - a;
        imaginary[j] = imaginary[i] - b;
        real[i] += a;
        imaginary[i] += b;
      }
    }
  }
}
