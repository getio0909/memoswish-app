// 音频闪避包络测试：验证产品规范“150ms 内压低到 20%~30%，结束后平滑恢复”。

import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/engine/audio/ducking_envelope.dart';

void main() {
  group('DuckingEnvelope.shape', () {
    for (final curve in DuckCurve.values) {
      test('${curve.wire} is anchored at 0 and 1 and monotonic', () {
        expect(DuckingEnvelope.shape(curve, 0), closeTo(0, 1e-9));
        expect(DuckingEnvelope.shape(curve, 1), closeTo(1, 1e-9));
        var prev = -1.0;
        for (var i = 0; i <= 100; i++) {
          final v = DuckingEnvelope.shape(curve, i / 100);
          expect(v, greaterThanOrEqualTo(prev));
          prev = v;
        }
      });
    }

    test('ease_out drops faster than linear early on', () {
      expect(DuckingEnvelope.shape(DuckCurve.easeOut, 0.2), greaterThan(DuckingEnvelope.shape(DuckCurve.linear, 0.2)));
    });
  });

  group('DuckingController with protocol defaults', () {
    const base = 0.6;

    test('reaches <= 0.3 * base within 150ms of speech start', () {
      final c = DuckingController();
      c.speechStarted(1000);
      expect(c.volumeAt(1000, base), closeTo(base, 1e-9));
      expect(c.volumeAt(1150, base), lessThanOrEqualTo(0.3 * base + 1e-9));
      expect(c.volumeAt(1150, base), greaterThanOrEqualTo(0.2 * base - 1e-9));
      expect(c.phaseAt(1150), DuckPhase.ducked);
      // attack 期间单调下降
      var prev = 2.0;
      for (var t = 1000; t <= 1150; t += 10) {
        final g = c.gainAt(t);
        expect(g, lessThanOrEqualTo(prev + 1e-12));
        prev = g;
      }
    });

    test('holds after speech ends, then releases smoothly back to base', () {
      final c = DuckingController();
      c.speechStarted(0);
      c.speechEnded(2000);
      expect(c.phaseAt(2000), DuckPhase.hold);
      expect(c.gainAt(2000 + 119), closeTo(0.25, 1e-9));
      expect(c.phaseAt(2000 + 200), DuckPhase.release);
      var prev = 0.0;
      for (var t = 2120; t <= 2520; t += 20) {
        final g = c.gainAt(t);
        expect(g, greaterThanOrEqualTo(prev - 1e-12));
        prev = g;
      }
      expect(c.volumeAt(2520, base), closeTo(base, 1e-9));
      expect(c.phaseAt(2520), DuckPhase.idle);
      expect(c.isSettled(2520), isTrue);
    });

    test('interrupting release with new speech continues from current gain (no jump)', () {
      final c = DuckingController();
      c.speechStarted(0);
      c.speechEnded(500);
      // release 进行到一半时重新开口
      const t = 500 + 120 + 200;
      final mid = c.gainAt(t);
      expect(mid, greaterThan(0.25));
      expect(mid, lessThan(1.0));
      c.speechStarted(t);
      expect(c.gainAt(t), closeTo(mid, 1e-9));
      expect(c.gainAt(t + 150), closeTo(0.25, 1e-9));
    });

    test('speechEnded while idle is a no-op', () {
      final c = DuckingController();
      c.speechEnded(100);
      expect(c.phaseAt(100), DuckPhase.idle);
      expect(c.gainAt(100), 1.0);
    });

    test('attack_ms = 0 ducks instantly', () {
      final c = DuckingController(const DuckingParams(attackMs: 0, duckRatio: 0.2));
      c.speechStarted(10);
      expect(c.gainAt(10), closeTo(0.2, 1e-9));
    });

    test('updateParams mid-attack keeps the curve continuous', () {
      final c = DuckingController();
      c.speechStarted(0);
      final g = c.gainAt(75);
      c.updateParams(const DuckingParams(duckRatio: 0.3), 75);
      expect(c.gainAt(75), closeTo(g, 1e-9));
      expect(c.gainAt(75 + 150), closeTo(0.3, 1e-9));
    });
  });
}
