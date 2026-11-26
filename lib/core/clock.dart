/// 时钟与定时器抽象。
///
/// 引擎层（`lib/engine`）禁止直接调用 `DateTime.now()` / `Timer`，
/// 一律通过 [Clock] 与 [Scheduler] 注入，测试中替换为可手动推进的假实现。
library;

import 'dart:async';

/// 时钟抽象：同时提供墙上时间（用于 `shown_at`）与单调时间（用于计时）。
abstract interface class Clock {
  /// 当前 UTC 墙上时间。
  DateTime nowUtc();

  /// 单调递增的毫秒数（与墙上时间无关，不受系统改时影响）。
  int monotonicMs();
}

/// 基于系统时间与 [Stopwatch] 的真实时钟。
class SystemClock implements Clock {
  /// 构造并立即启动单调计时器。
  SystemClock() : _stopwatch = Stopwatch()..start();

  final Stopwatch _stopwatch;

  @override
  DateTime nowUtc() => DateTime.now().toUtc();

  @override
  int monotonicMs() => _stopwatch.elapsedMilliseconds;
}

/// 可取消的定时任务句柄。
abstract interface class Cancelable {
  /// 取消任务（重复调用安全）。
  void cancel();
}

/// 定时器调度抽象。
abstract interface class Scheduler {
  /// 在 [delay] 之后执行一次 [callback]。
  Cancelable schedule(Duration delay, void Function() callback);

  /// 每隔 [period] 执行一次 [callback]。
  Cancelable periodic(Duration period, void Function() callback);
}

/// 基于 `dart:async` [Timer] 的真实调度器。
class TimerScheduler implements Scheduler {
  /// 构造真实调度器。
  const TimerScheduler();

  @override
  Cancelable schedule(Duration delay, void Function() callback) => _TimerHandle(Timer(delay, callback));

  @override
  Cancelable periodic(Duration period, void Function() callback) =>
      _TimerHandle(Timer.periodic(period, (_) => callback()));
}

class _TimerHandle implements Cancelable {
  _TimerHandle(this._timer);

  final Timer _timer;

  @override
  void cancel() => _timer.cancel();
}
