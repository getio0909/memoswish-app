/// 卡拉 OK 逐字时间轴。
///
/// 根据 TTS 播放位置，用二分查找定位当前正在朗读的词，
/// 并给出词内进度（用于高亮渐变 / 弹跳动效）。纯 Dart、O(log n)。
library;

import '../../domain/entities/card.dart';

/// 某一时刻的字幕帧。
class KaraokeFrame {
  /// 构造字幕帧。
  const KaraokeFrame({required this.activeIndex, required this.spokenUntil, required this.progress});

  /// 尚未开始朗读的帧。
  static const KaraokeFrame initial = KaraokeFrame(activeIndex: -1, spokenUntil: -1, progress: 0);

  /// 正在朗读的词下标；处于词间停顿 / 开始前 / 结束后时为 -1。
  final int activeIndex;

  /// 已开始朗读的最后一个词下标（`start_ms <= position`），用于把已读词渲染为“已读色”。
  /// 开始前为 -1。
  final int spokenUntil;

  /// 当前词内进度 0~1（无当前词时为 0）。
  final double progress;

  /// 是否有词正在朗读。
  bool get hasActive => activeIndex >= 0;

  @override
  bool operator ==(Object other) =>
      other is KaraokeFrame &&
      other.activeIndex == activeIndex &&
      other.spokenUntil == spokenUntil &&
      other.progress == progress;

  @override
  int get hashCode => Object.hash(activeIndex, spokenUntil, progress);

  @override
  String toString() => 'KaraokeFrame(active=$activeIndex, spokenUntil=$spokenUntil, progress=$progress)';
}

/// 逐字时间轴。
class KaraokeTimeline {
  /// 构造时间轴；[words] 需按 `start_ms` 升序（协议不变量保证）。
  const KaraokeTimeline(this.words);

  /// 逐词时间戳。
  final List<WordTimestamp> words;

  /// 返回最后一个 `start_ms <= positionMs` 的下标；全部未开始时返回 -1。
  int lastStartedIndex(int positionMs) {
    var lo = 0;
    var hi = words.length - 1;
    var ans = -1;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      if (words[mid].startMs <= positionMs) {
        ans = mid;
        lo = mid + 1;
      } else {
        hi = mid - 1;
      }
    }
    return ans;
  }

  /// 返回正在朗读的词下标（`start_ms <= position < end_ms`），否则 -1。
  int activeIndexAt(int positionMs) {
    final i = lastStartedIndex(positionMs);
    if (i < 0) {
      return -1;
    }
    return positionMs < words[i].endMs ? i : -1;
  }

  /// 计算 [positionMs] 时刻的字幕帧。
  KaraokeFrame frameAt(int positionMs) {
    final spoken = lastStartedIndex(positionMs);
    if (spoken < 0) {
      return KaraokeFrame.initial;
    }
    final w = words[spoken];
    if (positionMs >= w.endMs) {
      return KaraokeFrame(activeIndex: -1, spokenUntil: spoken, progress: 0);
    }
    final span = w.endMs - w.startMs;
    final progress = span <= 0 ? 1.0 : ((positionMs - w.startMs) / span).clamp(0.0, 1.0);
    return KaraokeFrame(activeIndex: spoken, spokenUntil: spoken, progress: progress);
  }

  /// 根据 `char_start / char_end`（Unicode 标量下标）从原文切出词文本；
  /// 越界时回退为时间戳自带的 `text`。
  static String sliceText(String source, WordTimestamp word) {
    final runes = source.runes.toList(growable: false);
    if (word.charStart < 0 || word.charEnd > runes.length || word.charStart >= word.charEnd) {
      return word.text;
    }
    return String.fromCharCodes(runes.sublist(word.charStart, word.charEnd));
  }
}
