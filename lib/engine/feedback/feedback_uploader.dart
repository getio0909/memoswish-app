/// 埋点批量上报器。
///
/// 反馈批量上传策略。
/// - 满 [batchSize]（20）条立即上报；
/// - 每 [flushInterval]（10 秒）定时上报；
/// - App 进入后台时立即上报；
/// - 学习者还能撤回的最后一条答案由定时和满批上报留下，其他情况随整批上报；
/// - 失败时队列持久化到本地，按指数退避重试（1s, 2s, 4s … 上限 5 分钟）；
/// - 事件按 `event_id` 去重，服务端也按 `(tenant, user, event_id)` 幂等，重复发送安全。
library;

import 'dart:async';
import 'dart:math' as math;

import '../../core/clock.dart';
import '../../core/config.dart';
import '../../core/errors.dart';
import '../../core/logging.dart';
import '../../domain/entities/feedback.dart';
import '../../domain/entities/session.dart';
import '../../domain/ports/learning_store.dart';
import '../../domain/repositories/repositories.dart';

/// 一次 flush 的结果。
class FlushResult {
  /// 构造结果。
  const FlushResult({required this.sent, required this.remaining, this.error});

  /// 本次成功送达（含 accepted / duplicates / rejected）的条数。
  final int sent;

  /// 队列剩余条数。
  final int remaining;

  /// 失败原因（成功时为 null）。
  final Object? error;

  /// 是否成功。
  bool get ok => error == null;
}

/// 埋点上报器。
class FeedbackUploader {
  /// 构造上报器。
  FeedbackUploader({
    required FeedbackRepository repository,
    required FeedbackQueueStore store,
    required Clock clock,
    required Scheduler scheduler,
    required String clientId,
    this.batchSize = AppConfig.feedbackBatchSize,
    this.flushInterval = AppConfig.feedbackFlushInterval,
    this.maxPerRequest = AppConfig.feedbackMaxPerRequest,
    this.retryBase = AppConfig.feedbackRetryBase,
    this.retryMax = AppConfig.feedbackRetryMax,
    this.maxQueueLength = 5000,
    this.flushFavorites,
    this.canUpload,
  }) : _repository = repository,
       _store = store,
       _clock = clock,
       _scheduler = scheduler,
       _clientId = clientId;

  final Future<void> Function()? flushFavorites;
  final bool Function()? canUpload;
  bool get _uploadAllowed => !_disposed && (canUpload?.call() ?? true);

  static const _log = Logger('feedback');

  /// 满多少条立即上报。
  final int batchSize;

  /// 定时上报间隔。
  final Duration flushInterval;

  /// 单次请求最多条数。
  final int maxPerRequest;

  /// 退避基数。
  final Duration retryBase;

  /// 退避上限。
  final Duration retryMax;

  /// 本地队列上限；超出时拒绝新准入，保留全部已提交事件。
  final int maxQueueLength;

  final FeedbackRepository _repository;
  final FeedbackQueueStore _store;
  final Clock _clock;
  final Scheduler _scheduler;
  final String _clientId;
  final List<QueuedFeedback> _queue = [];
  final Set<String> _ids = {};
  final StreamController<ImplicitFeedback> _enqueued = StreamController<ImplicitFeedback>.broadcast();
  final StreamController<String> _released = StreamController<String>.broadcast();
  final Set<String> _retracting = {};
  String? _heldId;
  int _holdEpoch = 0;
  Cancelable? _periodic;
  Cancelable? _retryTimer;
  Future<FlushResult>? _inFlight;
  int _failures = 0;
  Future<void>? _restoring;
  Future<void>? _closing;
  Future<void> _pending = Future.value();
  Future<void> _write = Future.value();
  Object? _storageError;
  bool _disposed = false;

  /// 队列中待上报条数。
  int get pendingCount => _queue.length;

  /// 待上报事件快照（调试 / 测试用）。
  List<QueuedFeedback> get pending => List.unmodifiable(_queue);

  /// 连续失败次数。
  int get consecutiveFailures => _failures;

  /// 是否处于退避等待中。
  bool get isBackingOff => _retryTimer != null;

  /// 每条新入队事件的广播流（调试面板 / 测试观察用）。
  Stream<ImplicitFeedback> get enqueuedStream => _enqueued.stream;

  /// 仍可撤回的事件；为空表示最后一条答案不可撤回或已经放行。
  String? get heldEventId => _heldId;

  /// 可撤回的事件被放行上报时发出其 ID，界面随即收起撤销入口。
  Stream<String> get releasedStream => _released.stream;

  /// 放行可撤回的事件；此后它随下一批上报，不能再撤回。还在写入的事件也不再留下。
  void release() {
    _holdEpoch++;
    final id = _heldId;
    _heldId = null;
    if (id != null && !_released.isClosed) _released.add(id);
  }

  /// 撤回一条从未上传的答案；已经放行时返回 false，不做任何改动。
  ///
  /// 写入存储期间 [stillWanted] 变为 false 时放回原答案并返回 false，不会丢失作答。
  Future<bool> retract(String eventId, {bool Function()? stillWanted}) {
    if (_disposed || _heldId != eventId) return Future.value(false);
    final item = _queue.firstWhere((q) => q.eventId == eventId);
    // 先从上报候选中移出，存储完成前即使开始上报也不会带上它。
    _heldId = null;
    _retracting.add(eventId);
    final task = _pending.then((_) async {
      try {
        final store = _store;
        if (stillWanted?.call() == false) return false;
        if (store is LearningOutbox) {
          if (!await store.retract(item)) return false;
        } else {
          await _persistSnapshot(_queue.where((q) => q.eventId != eventId).toList());
        }
        if (stillWanted?.call() == false) {
          store is LearningOutbox ? await store.enqueue(item) : await _persistSnapshot(List.of(_queue));
          return false;
        }
        _remove([item]);
        return true;
      } finally {
        _retracting.remove(eventId);
      }
    });
    _pending = task.then<void>((_) {}, onError: (Object _) {});
    return task;
  }

  /// 计算第 [failures] 次失败后的退避时长。
  Duration backoffFor(int failures) {
    if (failures <= 0) {
      return Duration.zero;
    }
    final factor = math.pow(2, math.min(failures - 1, 20)).toInt();
    final ms = retryBase.inMilliseconds * factor;
    return Duration(milliseconds: math.min(ms, retryMax.inMilliseconds));
  }

  /// 启动：恢复本地持久化的未上报事件，并开启定时上报。
  Future<void> start() => _restoring ??= _restore();

  Future<void> _restore() async {
    try {
      final store = _store;
      final restored = <QueuedFeedback>[];
      if (store is LearningOutbox) {
        String? after;
        while (true) {
          final page = await store.pendingBatch(afterEventId: after, limit: maxPerRequest);
          restored.addAll(page);
          if (page.length < maxPerRequest) break;
          after = page.last.eventId;
        }
      } else {
        restored.addAll(await store.load());
      }
      for (final q in restored) {
        if (_ids.add(q.eventId)) {
          _queue.add(q);
        }
      }
      if (restored.isNotEmpty) {
        _log.info('Restored ${restored.length} unsent feedback events');
      }
    } catch (e, st) {
      _log.warning('Failed to restore feedback queue', e, st);
      _storageError = e;
      rethrow;
    }
    if (_disposed) return;
    _periodic = _scheduler.periodic(flushInterval, () {
      if ((_queue.isNotEmpty || flushFavorites != null) && !isBackingOff) {
        unawaited(flush());
      }
    });
  }

  /// 入队一条埋点（按 event_id 去重并持久化），满批量阈值时立即上报。
  ///
  /// [undoable] 的事件持久化后暂不随定时和满批上报，直到 [release]、下一条答案或强制上报。
  Future<void> enqueue(String sessionId, ImplicitFeedback event, {bool undoable = false}) {
    if (_disposed) return Future.value();
    release();
    // 写入期间有下一条答案、放行或强制上报时，不再留下这一条。
    final epoch = _holdEpoch;
    final task = _pending.then((_) async {
      await start();
      if (_ids.contains(event.eventId)) {
        final old = _queue.firstWhere((q) => q.eventId == event.eventId);
        if (old.sessionId != sessionId || old.event.toJson().toString() != event.toJson().toString()) {
          throw const LearningStoreException(LearningStoreFailure.conflict);
        }
        return;
      }
      await _enqueue(sessionId, event, holdEpoch: undoable ? epoch : null);
    });
    _pending = task.catchError((Object error) {
      if (error is LearningStoreException &&
          (error.kind == LearningStoreFailure.capacity || error.kind == LearningStoreFailure.conflict)) {
        return;
      }
      _storageError = error;
    });
    return _flushAfterEnqueue(task);
  }

  Future<void> _flushAfterEnqueue(Future<void> task) async {
    await task;
    if (!_disposed && _queue.length >= batchSize && !isBackingOff) await flush();
  }

  Future<void> _enqueue(String sessionId, ImplicitFeedback event, {int? holdEpoch}) async {
    if (_queue.length >= maxQueueLength) throw const LearningStoreException(LearningStoreFailure.capacity);
    final item = QueuedFeedback(sessionId: sessionId, event: event);
    final store = _store;
    if (store is LearningOutbox) {
      await store.enqueue(item);
    } else {
      await _persistSnapshot([..._queue, item]);
    }
    _queue.add(item);
    _ids.add(event.eventId);
    if (holdEpoch == _holdEpoch && !_disposed) _heldId = event.eventId;
    if (!_enqueued.isClosed) _enqueued.add(event);
  }

  /// App 进入后台：无视退避立即尝试上报。
  Future<FlushResult> onAppPaused() => flush(force: true);

  /// 上报队列中的全部事件（分批，每批同一 session、≤ [maxPerRequest] 条）。
  ///
  /// 同一时刻只有一个 flush 在执行；并发调用会复用进行中的结果。
  Future<FlushResult> flush({bool force = false}) {
    if (force) release();
    final running = _inFlight;
    if (running != null) {
      return running;
    }
    if (isBackingOff && !force) {
      return Future.value(FlushResult(sent: 0, remaining: _queue.length, error: 'backing off'));
    }
    final future = _doFlush().whenComplete(() => _inFlight = null);
    _inFlight = future;
    return future;
  }

  Future<FlushResult> _doFlush() async {
    await start();
    await _pending;
    _retryTimer?.cancel();
    _retryTimer = null;
    var sent = 0;
    while (_uploadAllowed) {
      final ready = _queue.where((q) => q.eventId != _heldId && !_retracting.contains(q.eventId)).toList();
      if (ready.isEmpty) break;
      final sessionId = ready.first.sessionId;
      final chunk = ready.where((q) => q.sessionId == sessionId).take(maxPerRequest).toList();
      final batch = FeedbackBatch(
        sessionId: sessionId,
        clientId: _clientId,
        sentAt: _clock.nowUtc(),
        events: chunk.map((q) => q.event).toList(),
      );
      try {
        final ack = await _repository.submit(batch);
        for (final r in ack.rejected) {
          _log.warning('Feedback event ${r.eventId} rejected: ${r.reason}');
        }
        validateFeedbackAck(chunk, ack);
        final store = _store;
        if (store is LearningOutbox) {
          await store.settle(chunk, ack);
        } else {
          final ids = chunk.map((q) => q.eventId).toSet();
          await _persistSnapshot(_queue.where((q) => !ids.contains(q.eventId)).toList());
        }
        _remove(chunk);
        sent += chunk.length;
        _failures = 0;
      } on ApiException catch (e) {
        if (!e.isRetryable && !e.isUnauthorized && e.statusCode == 400) {
          final store = _store;
          if (store is LearningOutbox) {
            await store.block(chunk);
            _remove(chunk);
          }
          return _fail(sent, e);
        }
        return _fail(sent, e);
      } catch (e) {
        return _fail(sent, e);
      }
    }
    try {
      if (_uploadAllowed) await flushFavorites?.call();
    } catch (e) {
      return _fail(sent, e);
    }
    return FlushResult(sent: sent, remaining: _queue.length);
  }

  FlushResult _fail(int sent, Object error) {
    _failures++;
    final delay = backoffFor(_failures);
    _log.warning('Feedback upload failed (attempt $_failures), retrying in ${delay.inMilliseconds}ms: $error');
    if (!_disposed) {
      _retryTimer = _scheduler.schedule(delay, () {
        _retryTimer = null;
        unawaited(flush());
      });
    }
    return FlushResult(sent: sent, remaining: _queue.length, error: error);
  }

  void _remove(List<QueuedFeedback> chunk) {
    final ids = chunk.map((q) => q.eventId).toSet();
    _queue.removeWhere((q) => ids.contains(q.eventId));
    _ids.removeAll(ids);
  }

  Future<void> _persist() {
    if (_store is LearningOutbox) return Future.value();
    return _persistSnapshot(List.of(_queue));
  }

  Future<void> _persistSnapshot(List<QueuedFeedback> snapshot) {
    final task = _write.then((_) => _store.save(snapshot));
    _write = task.catchError((Object error) {
      _storageError = error;
    });
    return task;
  }

  /// 同步关闭准入；等待恢复、已准入事件、在途 ACK 及最终持久化。
  Future<void> dispose() {
    if (_closing != null) return _closing!;
    _disposed = true;
    release();
    _periodic?.cancel();
    _retryTimer?.cancel();
    _retryTimer = null;
    return _closing = _drain();
  }

  Future<void> _drain() async {
    try {
      await start();
      await _pending;
      await _inFlight;
      await _persist();
      if (_storageError != null) throw StateError('Feedback persistence failed: $_storageError');
    } finally {
      final store = _store;
      if (store is LearningOutbox) await store.retire();
      await _enqueued.close();
      await _released.close();
    }
  }
}
