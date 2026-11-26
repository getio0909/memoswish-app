// 卡拉 OK 时间轴测试：二分查找与边界（开始前、词间停顿、结束后、零长度词）。

import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/engine/karaoke/karaoke_timeline.dart';

import '../support/fakes.dart';

WordTimestamp _w(String t, int s, int e, int cs, int ce) =>
    WordTimestamp(text: t, startMs: s, endMs: e, charStart: cs, charEnd: ce);

void main() {
  final card = LearnCard.fromJson(loadFixture('card.json'));
  final timeline = KaraokeTimeline(card.tts!.words);
  // fixture 时间轴：[0,900) serendipity, | [1000,1450) finding | [1500,1950) something | [2000,2400) good

  test('before the first word', () {
    final t = KaraokeTimeline([_w('a', 100, 200, 0, 1)]);
    expect(t.frameAt(50), KaraokeFrame.initial);
    expect(t.activeIndexAt(99), -1);
  });

  test('inside words', () {
    expect(timeline.activeIndexAt(0), 0);
    expect(timeline.activeIndexAt(899), 0);
    expect(timeline.activeIndexAt(1000), 1);
    expect(timeline.activeIndexAt(1700), 2);
    expect(timeline.activeIndexAt(2399), 3);
    final f = timeline.frameAt(1225);
    expect(f.activeIndex, 1);
    expect(f.progress, closeTo(0.5, 1e-9));
  });

  test('gaps between words keep previous words marked as spoken', () {
    final f = timeline.frameAt(950);
    expect(f.activeIndex, -1);
    expect(f.spokenUntil, 0);
    expect(f.hasActive, isFalse);
    expect(timeline.frameAt(1475).spokenUntil, 1);
  });

  test('after the last word', () {
    final f = timeline.frameAt(5000);
    expect(f.activeIndex, -1);
    expect(f.spokenUntil, 3);
    expect(timeline.activeIndexAt(2400), -1);
  });

  test('empty word list', () {
    const t = KaraokeTimeline([]);
    expect(t.frameAt(100), KaraokeFrame.initial);
    expect(t.lastStartedIndex(100), -1);
  });

  test('zero-length word never becomes active but counts as spoken', () {
    final t = KaraokeTimeline([_w('a', 0, 100, 0, 1), _w('b', 200, 200, 2, 3), _w('c', 300, 400, 4, 5)]);
    expect(t.activeIndexAt(200), -1);
    expect(t.frameAt(250).spokenUntil, 1);
  });

  test('binary search agrees with linear scan on a large timeline', () {
    final words = [for (var i = 0; i < 1000; i++) _w('w$i', i * 10, i * 10 + 7, i, i + 1)];
    final t = KaraokeTimeline(words);
    for (var p = -5; p < 10010; p += 3) {
      var expected = -1;
      for (var i = 0; i < words.length; i++) {
        if (words[i].startMs <= p && p < words[i].endMs) {
          expected = i;
        }
      }
      expect(t.activeIndexAt(p), expected, reason: 'position $p');
    }
  });

  test('sliceText uses Unicode scalar offsets', () {
    expect(KaraokeTimeline.sliceText(card.tts!.text, card.tts!.words[0]), 'serendipity,');
    expect(KaraokeTimeline.sliceText(card.tts!.text, card.tts!.words[3]), 'good');
    // 含 emoji（代理对）与中文
    const text = '学😀习 ok';
    expect(KaraokeTimeline.sliceText(text, _w('?', 0, 1, 1, 2)), '😀');
    expect(KaraokeTimeline.sliceText(text, _w('ok', 0, 1, 4, 6)), 'ok');
    // 越界回退为自带文本
    expect(KaraokeTimeline.sliceText(text, _w('fallback', 0, 1, 10, 20)), 'fallback');
  });
}
