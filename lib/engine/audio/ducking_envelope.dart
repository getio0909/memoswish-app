/// 音频闪避包络（Audio Ducking Envelope）。
///
/// 纯 Dart、无副作用、时间显式传入，便于单元测试。
///
/// 包络阶段：
/// ```text
///   gain 1.0 ──┐                      ┌──── 1.0
///              │attack   ducked  hold │release
///   duckRatio  └──────────────────────┘
///          speechStart          speechEnd
/// ```
/// - attack：TTS 开始后在 `attack_ms` 内从当前增益平滑压低到 `duck_ratio`；
/// - ducked：TTS 持续期间保持；
/// - hold：TTS 结束后再保持 `hold_ms`，避免词间停顿导致音量抖动；
/// - release：在 `release_ms` 内平滑恢复到 1.0。
///
/// 任意阶段被打断时都从“当前增益”出发进入新阶段，保证音量曲线连续无跳变。
library;

import 'dart:math' as math;

import '../../domain/entities/card.dart';

/// 包络阶段。
enum DuckPhase {
  /// 未闪避（增益 1.0）。
  idle,

  /// 正在压低。
  attack,

  /// 已压低并保持（TTS 正在发声）。
  ducked,

  /// TTS 已结束，保持压低。
  hold,

  /// 正在恢复。
  release,
}

/// 包络曲线的纯函数集合。
abstract final class DuckingEnvelope {
  /// 指数曲线的陡峭系数。
  static const double exponentialK = 5.0;

  /// 将线性进度 [p]（0~1）映射为曲线进度（0~1，端点固定）。
  static double shape(DuckCurve curve, double p) {
    final x = p.clamp(0.0, 1.0);
    switch (curve) {
      case DuckCurve.linear:
        return x;
      case DuckCurve.easeOut:
        // 三次缓出：起步快、收尾慢，听感上“立刻让位”给人声
        final inv = 1.0 - x;
        return 1.0 - inv * inv * inv;
      case DuckCurve.exponential:
        return (1.0 - math.exp(-exponentialK * x)) / (1.0 - math.exp(-exponentialK));
    }
  }

  /// 从 [from] 向 [to] 过渡，已过 [elapsedMs] / 共 [durationMs]。
  static double interpolate({
    required double from,
    required double to,
    required int elapsedMs,
    required int durationMs,
    required DuckCurve curve,
  }) {
    if (durationMs <= 0 || elapsedMs >= durationMs) {
      return to;
    }
    if (elapsedMs <= 0) {
      return from;
    }
    final s = shape(curve, elapsedMs / durationMs);
    return from + (to - from) * s;
  }

  /// 规范化闪避比例到 0~1。
  static double duckLevel(DuckingParams params) => params.duckRatio.clamp(0.0, 1.0).toDouble();
}

/// 闪避包络状态机：输入“开始说话 / 停止说话”事件与时间，输出 BGM 增益。
///
/// 增益是相对 BGM 基础音量的乘数（0~1），实际音量 = base_volume × 用户音量 × 增益。
class DuckingController {
  /// 构造控制器。
  DuckingController([DuckingParams params = DuckingParams.defaults]) : _params = params;

  DuckingParams _params;
  DuckPhase _phase = DuckPhase.idle;
  int _phaseStartMs = 0;
  double _phaseStartGain = 1.0;

  /// 当前参数。
  DuckingParams get params => _params;

  /// 当前阶段（不考虑时间推进，需配合 [gainAt] 使用）。
  DuckPhase get phase => _phase;

  /// 切换卡片时更新参数（从当前增益平滑过渡，不跳变）。
  void updateParams(DuckingParams params, int nowMs) {
    final g = gainAt(nowMs);
    _normalize(nowMs);
    _params = params;
    _phaseStartGain = g;
    _phaseStartMs = nowMs;
  }

  /// TTS 开始发声。
  void speechStarted(int nowMs) {
    final g = gainAt(nowMs);
    _phase = DuckPhase.attack;
    _phaseStartMs = nowMs;
    _phaseStartGain = g;
  }

  /// TTS 停止发声（播完、暂停或被切走）。
  void speechEnded(int nowMs) {
    final g = gainAt(nowMs);
    final current = phaseAt(nowMs);
    if (current == DuckPhase.idle || current == DuckPhase.release) {
      return;
    }
    _phase = DuckPhase.hold;
    _phaseStartMs = nowMs;
    _phaseStartGain = g;
  }

  /// 立即复位为未闪避（例如静音或会话结束）。
  void reset() {
    _phase = DuckPhase.idle;
    _phaseStartGain = 1.0;
    _phaseStartMs = 0;
  }

  /// 计算 [nowMs] 时刻的阶段（考虑时间推进）。
  DuckPhase phaseAt(int nowMs) {
    final elapsed = nowMs - _phaseStartMs;
    switch (_phase) {
      case DuckPhase.idle:
      case DuckPhase.ducked:
        return _phase;
      case DuckPhase.attack:
        return elapsed >= _params.attackMs ? DuckPhase.ducked : DuckPhase.attack;
      case DuckPhase.hold:
        if (elapsed < _params.holdMs) {
          return DuckPhase.hold;
        }
        return elapsed >= _params.holdMs + _params.releaseMs ? DuckPhase.idle : DuckPhase.release;
      case DuckPhase.release:
        return elapsed >= _params.releaseMs ? DuckPhase.idle : DuckPhase.release;
    }
  }

  /// 计算 [nowMs] 时刻的增益（纯计算，不修改状态）。
  double gainAt(int nowMs) {
    final duck = DuckingEnvelope.duckLevel(_params);
    final elapsed = nowMs - _phaseStartMs;
    switch (_phase) {
      case DuckPhase.idle:
        return 1.0;
      case DuckPhase.ducked:
        return duck;
      case DuckPhase.attack:
        return DuckingEnvelope.interpolate(
          from: _phaseStartGain,
          to: duck,
          elapsedMs: elapsed,
          durationMs: _params.attackMs,
          curve: _params.curve,
        );
      case DuckPhase.hold:
        if (elapsed < _params.holdMs) {
          return _phaseStartGain;
        }
        return DuckingEnvelope.interpolate(
          from: _phaseStartGain,
          to: 1.0,
          elapsedMs: elapsed - _params.holdMs,
          durationMs: _params.releaseMs,
          curve: _params.curve,
        );
      case DuckPhase.release:
        return DuckingEnvelope.interpolate(
          from: _phaseStartGain,
          to: 1.0,
          elapsedMs: elapsed,
          durationMs: _params.releaseMs,
          curve: _params.curve,
        );
    }
  }

  /// 计算实际 BGM 音量。
  double volumeAt(int nowMs, double baseVolume) => (baseVolume * gainAt(nowMs)).clamp(0.0, 1.0);

  /// 包络在 [nowMs] 是否已稳定（无需继续高频刷新音量）。
  bool isSettled(int nowMs) {
    final p = phaseAt(nowMs);
    return p == DuckPhase.idle || p == DuckPhase.ducked;
  }

  // 将已推进完成的阶段固化，避免参数切换后重新解释历史时间
  void _normalize(int nowMs) {
    final p = phaseAt(nowMs);
    if (p == DuckPhase.ducked && _phase == DuckPhase.attack) {
      _phase = DuckPhase.ducked;
    } else if (p == DuckPhase.idle) {
      _phase = DuckPhase.idle;
    } else if (p == DuckPhase.release && _phase == DuckPhase.hold) {
      _phase = DuckPhase.release;
    }
  }
}
