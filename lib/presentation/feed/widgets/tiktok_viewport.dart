/// 纵向全屏吸附滑动容器。
library;

import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../engine/feedback/implicit_feedback_tracker.dart';
import '../../accessibility/motion.dart';
import 'card_pile.dart';
import 'swipe_hint.dart';

/// 全屏吸附滑动容器。
class TikTokViewport extends StatefulWidget {
  /// 构造。
  const TikTokViewport({
    super.key,
    required this.controller,
    required this.itemCount,
    required this.itemBuilder,
    required this.onSwipeStarted,
    required this.onSettled,
    this.baseOffset = 0,
    this.currentIndex = 0,
    this.contextGeneration = 0,
    this.findChildIndexCallback,
    this.onIdlePage,
    this.chainInnerScrolls = false,
    this.pile = false,
    this.cardInset = 0,
  });

  /// 页面控制器。
  final PageController controller;

  /// 卡片数量。
  final int itemCount;
  final int baseOffset;
  final int currentIndex;
  final int contextGeneration;
  final int? Function(Key)? findChildIndexCallback;
  final bool chainInnerScrolls;
  final IndexedWidgetBuilder itemBuilder;

  /// 按卡片堆的样子换页：最上面一张滑走，其余不动。
  final bool pile;

  /// 卡片下缘到视口下缘的距离，换页提示压在卡片边上。
  final double cardInset;

  /// 手指开始拖动。
  final VoidCallback onSwipeStarted;

  /// 吸附完成：最终页码与划走速度（视口高度/秒）。
  final void Function(int index, double velocity) onSettled;

  /// 布局完成后报告空闲视口中的整页，包括首次显示与原位替换。
  final ValueChanged<int>? onIdlePage;

  @override
  State<TikTokViewport> createState() => _TikTokViewportState();
}

class _TikTokViewportState extends State<TikTokViewport> with SingleTickerProviderStateMixin {
  static const _pageEpsilon = 1e-6;
  static const _edgeTolerance = 1.0;
  final Set<int> _pointers = {};
  final _pile = PileState();
  final _intent = ValueNotifier<SwipeIntent?>(null);
  late final AnimationController _animation;
  _PagingDrag? _drag;
  ({double from, int target})? _snap;
  double _releaseVelocityPx = 0;
  bool _scrolling = false;
  bool _rebasing = false;
  bool _idleCheckScheduled = false;

  @override
  void initState() {
    super.initState();
    _animation = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 275),
      animationBehavior: AnimationBehavior.preserve,
    )..addListener(_applySnapFrame);
    if (widget.onIdlePage != null) _scheduleIdleCheck();
  }

  @override
  void dispose() {
    _animation.dispose();
    _intent.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant TikTokViewport oldWidget) {
    super.didUpdateWidget(oldWidget);
    final contextChanged =
        oldWidget.contextGeneration != widget.contextGeneration || oldWidget.controller != widget.controller;
    if (contextChanged) {
      _drag = null;
      _intent.value = null;
      _snap = null;
      _animation.stop();
      _scrolling = false;
      _releaseVelocityPx = 0;
    }
    if (contextChanged || oldWidget.baseOffset != widget.baseOffset) {
      final position = widget.controller.hasClients ? widget.controller.position : null;
      if (position != null) {
        final page = widget.controller.page;
        _rebasing = true;
        if (!contextChanged && page != null && (_snap != null || _drag?.direct == true)) {
          // 保留动画或拖动的逻辑位置，窗口裁剪只改变本地下标。
          _jumpToLocalPage(page + oldWidget.baseOffset - widget.baseOffset);
        } else {
          _scrolling = false;
          widget.controller.jumpToPage(widget.currentIndex - widget.baseOffset);
        }
        _rebasing = false;
      }
    }
    if (_scrolling || widget.onIdlePage != null) _scheduleIdleCheck();
  }

  void _beginPointer(PointerEvent event) {
    _pointers.add(event.pointer);
    if (_pointers.length > 1) {
      _drag?.cancelled = true;
      _intent.value = null;
      return;
    }
    if (_snap != null) {
      // 按住吸附时保留同一个目的页，抬手后继续剩余的动画。
      _animation.stop();
      return;
    }
    final controller = widget.controller;
    if (!controller.hasClients || _scrolling) return;
    final position = controller.position;
    final origin = widget.currentIndex;
    final page = controller.page;
    if (page == null || (page + widget.baseOffset - origin).abs() > _pageEpsilon) return;
    final width = context.size?.width ?? 0;
    if (width > 0) _pile.grip = (event.localPosition.dx / width * 2 - 1).clamp(-1.0, 1.0);
    _drag = _PagingDrag(
      event,
      origin: origin,
      generation: widget.contextGeneration,
      height: position.viewportDimension,
    );
  }

  void _movePointer(PointerEvent event, double y, {bool sampleVelocity = true}) {
    final drag = _drag;
    if (drag != null && event.pointer == drag.pointer && !drag.cancelled) {
      drag.move(y, event.timeStamp, sampleVelocity: sampleVelocity);
      _updateIntent(drag);
    }
  }

  /// 松手前就说明会不会换页；跨过所需距离的一刻轻振一次，退回时不振。
  void _updateIntent(_PagingDrag drag) {
    final direction = drag.travelDirection;
    final follows = drag.direct || (widget.chainInnerScrolls && (drag.innerDirections?.contains(direction) ?? false));
    final next = direction != 0 && follows && _containsIndex(drag.origin) && _containsIndex(drag.origin + direction)
        ? (direction: direction, armed: drag.farEnough)
        : null;
    final previous = _intent.value;
    if (next == previous) return;
    _intent.value = next;
    if (next?.armed == true && previous?.armed != true) HapticFeedback.selectionClick();
  }

  /// 提示压在两张卡片的交界上；卡片内容滚动到头时页面不动，提示停在边缘。
  Widget _buildHint(BuildContext context, BoxConstraints constraints) => AnimatedBuilder(
    animation: Listenable.merge([_intent, widget.controller]),
    builder: (context, _) {
      final intent = _intent.value;
      if (intent == null) return const SizedBox.shrink();
      final page = widget.controller.hasClients ? widget.controller.page : null;
      final moved = page == null ? 0.0 : (page + widget.baseOffset - widget.currentIndex).abs();
      final seam = moved * constraints.maxHeight;
      return Align(
        alignment: intent.direction > 0 ? Alignment.bottomCenter : Alignment.topCenter,
        child: Padding(
          padding: intent.direction > 0
              ? EdgeInsets.fromLTRB(16, 0, 16, math.max(seam + widget.cardInset, 40))
              : EdgeInsets.fromLTRB(16, math.max(seam - widget.cardInset, 40), 16, 0),
          child: FractionalTranslation(
            translation: Offset(0, intent.direction > 0 ? .5 : -.5),
            child: SwipeHint(intent: intent),
          ),
        ),
      );
    },
  );

  void _onPointerMove(PointerMoveEvent event) {
    // Flutter 补发的抬手坐标参与全程位移，不计入近期采样。
    _movePointer(event, event.localPosition.dy, sampleVelocity: !event.synthesized);
  }

  void _onPointerUp(PointerUpEvent event) {
    _movePointer(event, event.localPosition.dy, sampleVelocity: false);
    _finishPointer(event);
  }

  void _onPanZoomUpdate(PointerPanZoomUpdateEvent event) =>
      _movePointer(event, event.localPosition.dy + event.localPan.dy);

  void _finishPointer(PointerEvent event, {bool cancelled = false}) {
    if (cancelled) _drag?.cancelled = true;
    if (!_pointers.remove(event.pointer) || _pointers.isNotEmpty) return;
    final drag = _drag;
    _drag = null;
    _intent.value = null;
    if (_snap != null && _animation.value < 1) {
      if (reduceMotionOf(context)) {
        _animation.value = 1;
      } else {
        _animation.forward();
      }
    } else if (drag != null && drag.generation == widget.contextGeneration) {
      final velocity = drag.releaseVelocity(event.timeStamp);
      final direction = drag.releaseDirection(velocity);
      final fromEdge = widget.chainInnerScrolls && (drag.innerDirections?.contains(direction) ?? false);
      if (drag.direct || fromEdge) {
        final neighbor = drag.origin + direction;
        final target = !_containsIndex(drag.origin)
            ? widget.currentIndex
            : (_containsIndex(neighbor) ? neighbor : drag.origin);
        _releaseVelocityPx = velocity;
        _startSnap(target);
      }
    }
    if (_scrolling || widget.onIdlePage != null) _scheduleIdleCheck();
  }

  bool _containsIndex(int logicalIndex) =>
      logicalIndex >= widget.baseOffset && logicalIndex < widget.baseOffset + widget.itemCount;

  void _recordInnerDrag(ScrollNotification notification) {
    final drag = _drag;
    if (drag == null || drag.direct || !widget.chainInnerScrolls || notification.metrics.axis != Axis.vertical) return;
    final metrics = notification.metrics;
    final atMin = metrics.pixels - metrics.minScrollExtent <= _edgeTolerance;
    final atMax = metrics.maxScrollExtent - metrics.pixels <= _edgeTolerance;
    final axisSign = metrics.axisDirection == AxisDirection.up ? -1 : 1;
    if (notification is ScrollStartNotification && notification.dragDetails != null && drag.innerDirections == null) {
      // 两端的容差重叠时，保留两个方向，由实际移动决定。
      drag.innerDirections = {if (atMin) -axisSign, if (atMax) axisSign};
    } else if (notification is ScrollUpdateNotification && notification.dragDetails != null) {
      final delta = (notification.scrollDelta ?? 0) * axisSign;
      // 仅允许把起点处的边缘误差推完。向内容内部移动会将本次拖动留给内容。
      if (delta != 0) {
        final atEdge = delta < 0 ? atMin : atMax;
        drag.innerDirections?.removeWhere((direction) => !atEdge || direction != delta.sign);
      }
    }
  }

  void _startSnap(int target) {
    final page = widget.controller.page;
    if (page == null) return;
    _snap = (from: page + widget.baseOffset, target: target);
    if (!_scrolling) {
      _scrolling = true;
      widget.onSwipeStarted();
    }
    if (reduceMotionOf(context) || (page + widget.baseOffset - target).abs() <= _pageEpsilon) {
      _animation.value = 1;
    } else {
      _animation.forward(from: 0);
    }
  }

  void _applySnapFrame() {
    final snap = _snap;
    if (snap == null || !widget.controller.hasClients) return;
    final target = _containsIndex(snap.target) ? snap.target : widget.currentIndex;
    final t = Curves.easeOutCubic.transform(_animation.value);
    final landed = _animation.value == 1;
    final page = landed ? target.toDouble() : snap.from + (target - snap.from) * t;
    _jumpToLocalPage(page - widget.baseOffset);
    if (landed) _scheduleIdleCheck();
  }

  void _jumpToLocalPage(double page) {
    final position = widget.controller.position;
    if (!position.hasContentDimensions || position.viewportDimension <= 0 || widget.itemCount == 0) return;
    final local = page.clamp(0, widget.itemCount - 1);
    final pixels = position.minScrollExtent + local * position.viewportDimension * widget.controller.viewportFraction;
    position.jumpTo(pixels);
  }

  void _scheduleIdleCheck() {
    if (_idleCheckScheduled) return;
    _idleCheckScheduled = true;
    final binding = WidgetsBinding.instance;
    binding.addPostFrameCallback((_) {
      _idleCheckScheduled = false;
      if (mounted) _reportIdlePage();
    });
    binding.ensureVisualUpdate();
  }

  void _reportIdlePage() {
    final controller = widget.controller;
    if (_pointers.isNotEmpty || (_snap != null && _animation.value < 1) || !controller.hasClients) return;
    final position = controller.position;
    if (position.isScrollingNotifier.value ||
        !position.hasContentDimensions ||
        position.viewportDimension <= 0 ||
        position.outOfRange) {
      return;
    }
    final page = controller.page;
    if (page == null) return;
    final localIndex = page.round();
    if ((page - localIndex).abs() > _pageEpsilon || localIndex < 0 || localIndex >= widget.itemCount) return;
    final index = widget.baseOffset + localIndex;
    _snap = null;
    if (_scrolling) {
      _scrolling = false;
      final velocity = ImplicitFeedbackTracker.viewportsPerSecond(_releaseVelocityPx, position.viewportDimension);
      _releaseVelocityPx = 0;
      widget.onSettled(index, velocity);
    }
    widget.onIdlePage?.call(index);
  }

  bool _onScroll(ScrollNotification notification) {
    if (_rebasing || _snap != null) return false;
    if (notification.depth != 0) {
      _recordInnerDrag(notification);
    } else if (notification is ScrollStartNotification) {
      final drag = _drag;
      if (notification.dragDetails != null && (drag?.direct == false || _pointers.isEmpty)) {
        if (drag != null) drag.direct = true;
        widget.onSwipeStarted();
      }
      _scrolling = true;
    } else if (notification is ScrollEndNotification && _scrolling) {
      _scheduleIdleCheck();
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: _beginPointer,
    onPointerMove: _onPointerMove,
    onPointerUp: _onPointerUp,
    onPointerCancel: (event) => _finishPointer(event, cancelled: true),
    onPointerPanZoomStart: _beginPointer,
    onPointerPanZoomUpdate: _onPanZoomUpdate,
    onPointerPanZoomEnd: _finishPointer,
    child: NotificationListener<ScrollNotification>(
      onNotification: _onScroll,
      child: Stack(
        children: [
          PageView.builder(
            key: const ValueKey('tiktok-viewport'),
            controller: widget.controller,
            scrollDirection: Axis.vertical,
            dragStartBehavior: DragStartBehavior.down,
            pageSnapping: false,
            physics: _StudyPagePhysics(
              page: () => widget.currentIndex - widget.baseOffset,
              pointerActive: () => _pointers.isNotEmpty || _snap != null,
              dragAllowed: () => _drag?.cancelled == false && _snap == null,
            ),
            itemCount: widget.itemCount,
            // 滑走的卡片可以越过状态栏，不在边上被切断。
            clipBehavior: widget.pile ? Clip.none : Clip.hardEdge,
            itemBuilder: !widget.pile
                ? widget.itemBuilder
                : (context, index) {
                    final child = widget.itemBuilder(context, index);
                    return PilePage(
                      key: _PileKey(child.key),
                      index: index,
                      logicalIndex: index + widget.baseOffset,
                      controller: widget.controller,
                      state: _pile,
                      child: child,
                    );
                  },
            findChildIndexCallback: switch (widget.findChildIndexCallback) {
              final find? when widget.pile => (key) => key is _PileKey && key.page != null ? find(key.page!) : null,
              final find => find,
            },
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: ClipRect(child: LayoutBuilder(builder: _buildHint)),
            ),
          ),
        ],
      ),
    ),
  );
}

/// 卡片堆的一层沿用它里面那一页的标识，页面回收后仍能对上。
class _PileKey extends LocalKey {
  const _PileKey(this.page);

  final Key? page;

  @override
  bool operator ==(Object other) => other is _PileKey && other.page == page;

  @override
  int get hashCode => Object.hash(_PileKey, page);
}

class _PagingDrag {
  _PagingDrag(PointerEvent event, {required this.origin, required this.generation, required this.height})
    : pointer = event.pointer,
      _startY = event.localPosition.dy,
      _startTime = event.timeStamp,
      _lastY = event.localPosition.dy,
      _samples = [(y: event.localPosition.dy, time: event.timeStamp)];

  static const _minimumTravel = 24.0;
  static const _minimumSpeed = 300.0;
  static const _jitterTolerance = 2.0;
  static const _movementTimeout = Duration(milliseconds: 40);
  static const _averageVelocityWindow = Duration(milliseconds: 300);

  final int pointer;
  final int origin;
  final int generation;
  final double height;
  final double _startY;
  final Duration _startTime;
  final List<({double y, Duration time})> _samples;
  double _lastY;
  bool cancelled = false;
  bool direct = false;
  Set<int>? innerDirections;

  void move(double y, Duration time, {required bool sampleVelocity}) {
    _lastY = y;
    if (!sampleVelocity || y == _samples.last.y) return;
    if (time == _samples.last.time) _samples.removeLast();
    _samples.add((y: y, time: time));
    // 保留窗口前的最后一个坐标，作为窗口内首个移动的起点。
    while (_samples.length > 1 && time - _samples[1].time > _movementTimeout) {
      _samples.removeAt(0);
    }
  }

  double releaseVelocity(Duration time) {
    if (cancelled) return 0;
    final last = _samples.last;
    final recentMovement = time - last.time <= _movementTimeout;
    final recentVelocity = recentMovement ? _recentVelocity() : 0.0;
    final elapsed = time - _startTime;
    if (elapsed <= Duration.zero || elapsed > _averageVelocityWindow) return recentVelocity;

    final movement = _lastY - _startY;
    final liftShift = _lastY - last.y;
    // 稀疏输入可能到抬手才给出终点，忽略容差内的抬手抖动。
    final movedOnLift = liftShift.abs() > _jitterTolerance && liftShift.sign == movement.sign;
    if (!movedOnLift && !_hasRecentTravel(time)) return recentVelocity;
    final averageVelocity = movement * Duration.microsecondsPerSecond / elapsed.inMicroseconds;
    return averageVelocity.abs() > recentVelocity.abs() ? averageVelocity : recentVelocity;
  }

  bool _hasRecentTravel(Duration time) {
    var minY = _samples.last.y;
    var maxY = minY;
    for (var index = _samples.length - 1; index > 0; index--) {
      if (time - _samples[index].time > _movementTimeout) break;
      final previousY = _samples[index - 1].y;
      minY = math.min(minY, previousY);
      maxY = math.max(maxY, previousY);
      if (maxY - minY > _jitterTolerance) return true;
    }
    return false;
  }

  double _recentVelocity() {
    final last = _samples.last;
    // 用最近一次连续同向移动估速，避免最后一个间隔主导结果。
    var first = last;
    var direction = 0.0;
    for (var index = _samples.length - 2; index >= 0; index--) {
      final sample = _samples[index];
      if (last.time - sample.time > _movementTimeout) break;
      final step = (first.y - sample.y).sign;
      if (direction != 0 && step != direction) break;
      direction = step;
      first = sample;
    }
    final elapsed = (last.time - first.time).inMicroseconds;
    return elapsed > 0 ? (last.y - first.y) * Duration.microsecondsPerSecond / elapsed : 0;
  }

  /// 达到最小位移后的换页方向；不足时为 0。
  int get travelDirection {
    final movement = _lastY - _startY;
    return cancelled || movement.abs() < _minimumTravel ? 0 : -movement.sign.toInt();
  }

  bool get farEnough => (_lastY - _startY).abs() >= height * .2;

  int releaseDirection(double velocity) {
    final movement = _lastY - _startY;
    if (cancelled || movement.abs() < _minimumTravel) return 0;
    final fastEnough = velocity.abs() >= _minimumSpeed && velocity.sign == movement.sign;
    return farEnough || fastEnough ? -movement.sign.toInt() : 0;
  }
}

class _StudyPagePhysics extends ScrollPhysics {
  const _StudyPagePhysics({required this.page, required this.pointerActive, required this.dragAllowed, super.parent});
  final int Function() page;
  final bool Function() pointerActive;
  final bool Function() dragAllowed;

  @override
  _StudyPagePhysics applyTo(ScrollPhysics? ancestor) => _StudyPagePhysics(
    page: page,
    pointerActive: pointerActive,
    dragAllowed: dragAllowed,
    parent: buildParent(ancestor),
  );

  @override
  Simulation? createBallisticSimulation(ScrollMetrics position, double velocity) {
    // 触摸与触控板拖动只有一个抬手决定。保留鼠标滚轮与辅助操作的原生吸附。
    if (pointerActive()) return null;
    return PageScrollPhysics(parent: parent).createBallisticSimulation(position, velocity);
  }

  @override
  double applyPhysicsToUserOffset(ScrollMetrics position, double offset) {
    // 屏幕阅读器通过拖动回调滚动，没有对应的指针事件。
    if (pointerActive() && !dragAllowed()) return 0;
    final delta = super.applyPhysicsToUserOffset(position, offset);
    if (position is! PageMetrics || position.page == null) return delta;
    final span = position.viewportDimension * position.viewportFraction;
    final distance = (position.page! - page()) * span;
    // 拖动时只预览相邻卡片，抬手后才抵达整页。
    final maxDrag = span - .5;
    return delta.clamp(math.min(0, distance - maxDrag), math.max(0, distance + maxDrag));
  }
}
