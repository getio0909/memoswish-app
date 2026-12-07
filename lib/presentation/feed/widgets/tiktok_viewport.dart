/// TikTok 式全屏吸附滑动容器（TikTok Viewport）。
///
/// - 纵向 PageView，单卡吸附，仅保留上下滑动；
/// - 用原始指针事件 + [VelocityTracker] 测量抬手速度（不干扰手势竞技场）；
/// - 滚动开始（手指拖动）回调 [onSwipeStarted]，滚动结束回调 [onSettled]（最终页码 + 视口高度/秒）。
library;

import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../../engine/feedback/implicit_feedback_tracker.dart';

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
  });

  /// 页面控制器。
  final PageController controller;

  /// 卡片数量。
  final int itemCount;
  final int baseOffset;
  final int currentIndex;
  final int contextGeneration;
  final int? Function(Key)? findChildIndexCallback;

  /// 卡片构建器。
  final IndexedWidgetBuilder itemBuilder;

  /// 手指开始拖动。
  final VoidCallback onSwipeStarted;

  /// 吸附完成：最终页码与划走速度（视口高度/秒）。
  final void Function(int index, double velocity) onSettled;

  /// 布局完成后报告空闲视口中的整页，包括首次显示与原位替换。
  final ValueChanged<int>? onIdlePage;

  @override
  State<TikTokViewport> createState() => _TikTokViewportState();
}

class _TikTokViewportState extends State<TikTokViewport> {
  static const _pageEpsilon = 1e-6;
  final Set<int> _pointers = {};
  VelocityTracker? _velocityTracker;
  double _releaseVelocityPx = 0;
  double _viewportHeight = 1;
  bool _scrolling = false;
  bool _rebasing = false;
  bool _idleCheckScheduled = false;

  @override
  void initState() {
    super.initState();
    if (widget.onIdlePage != null) _scheduleIdleCheck();
  }

  @override
  void didUpdateWidget(covariant TikTokViewport oldWidget) {
    super.didUpdateWidget(oldWidget);
    final historyChanged = oldWidget.baseOffset != widget.baseOffset;
    final contextChanged = oldWidget.contextGeneration != widget.contextGeneration;
    if (historyChanged || contextChanged) {
      _rebasing = true;
      _scrolling = false;
      if (widget.controller.hasClients) {
        widget.controller.jumpToPage(widget.currentIndex - widget.baseOffset);
      }
      _rebasing = false;
    }
    if (widget.onIdlePage != null) _scheduleIdleCheck();
  }

  void _onPointerDown(PointerDownEvent e) {
    _pointers.add(e.pointer);
    _releaseVelocityPx = 0;
    _velocityTracker = VelocityTracker.withKind(e.kind)..addPosition(e.timeStamp, e.position);
  }

  void _onPointerMove(PointerMoveEvent e) => _velocityTracker?.addPosition(e.timeStamp, e.position);

  void _onPointerUp(PointerUpEvent e) {
    final tracker = _velocityTracker;
    if (tracker != null) {
      tracker.addPosition(e.timeStamp, e.position);
      _releaseVelocityPx = tracker.getVelocity().pixelsPerSecond.dy;
    }
    _onPointerFinished(e);
  }

  void _onPointerFinished(PointerEvent event) {
    _pointers.remove(event.pointer);
    _velocityTracker = null;
    if (_scrolling || widget.onIdlePage != null) _scheduleIdleCheck();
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
    // 手指按住惯性滚动时通知可能已经结束，但吸附尚未完成。
    final controller = widget.controller;
    if (_pointers.isNotEmpty || !controller.hasClients) return;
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
    if (_scrolling) {
      _scrolling = false;
      final velocity = ImplicitFeedbackTracker.viewportsPerSecond(_releaseVelocityPx, _viewportHeight);
      _releaseVelocityPx = 0;
      widget.onSettled(index, velocity);
    }
    widget.onIdlePage?.call(index);
  }

  bool _onScroll(ScrollNotification n) {
    // 只关心 PageView 自身（depth 0），忽略卡片内部的滚动视图
    if (n.depth != 0 || _rebasing) {
      return false;
    }
    if (n is ScrollStartNotification) {
      _scrolling = true;
      if (n.dragDetails != null) {
        widget.onSwipeStarted();
      } else {
        // 按钮与键盘导航不沿用上一次触摸的速度。
        _releaseVelocityPx = 0;
      }
    } else if (n is ScrollEndNotification && _scrolling) {
      _scheduleIdleCheck();
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        _viewportHeight = constraints.maxHeight.isFinite ? constraints.maxHeight : 1;
        return Listener(
          onPointerDown: _onPointerDown,
          onPointerMove: _onPointerMove,
          onPointerUp: _onPointerUp,
          onPointerCancel: _onPointerFinished,
          onPointerPanZoomStart: (event) => _pointers.add(event.pointer),
          onPointerPanZoomEnd: _onPointerFinished,
          child: NotificationListener<ScrollNotification>(
            onNotification: _onScroll,
            child: PageView.builder(
              key: const ValueKey('tiktok-viewport'),
              controller: widget.controller,
              scrollDirection: Axis.vertical,
              physics: _AdjacentPageDragPhysics(page: () => widget.currentIndex - widget.baseOffset),
              itemCount: widget.itemCount,
              itemBuilder: widget.itemBuilder,
              findChildIndexCallback: widget.findChildIndexCallback,
            ),
          ),
        );
      },
    );
  }
}

class _AdjacentPageDragPhysics extends ScrollPhysics {
  const _AdjacentPageDragPhysics({required this.page, super.parent});
  final int Function() page;

  @override
  _AdjacentPageDragPhysics applyTo(ScrollPhysics? ancestor) =>
      _AdjacentPageDragPhysics(page: page, parent: buildParent(ancestor));

  @override
  double applyPhysicsToUserOffset(ScrollMetrics position, double offset) {
    final delta = super.applyPhysicsToUserOffset(position, offset);
    if (position is! PageMetrics || position.page == null) return delta;
    final distance = (position.page! - page()) * position.viewportDimension * position.viewportFraction;
    // 留半个逻辑像素，避免原生快速吸附在恰好一页的位置再跳一页。
    final maxDrag = position.viewportDimension * position.viewportFraction - .5;
    return delta.clamp(math.min(0, distance - maxDrag), math.max(0, distance + maxDrag));
  }
}
