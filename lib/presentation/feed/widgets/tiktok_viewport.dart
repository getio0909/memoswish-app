/// TikTok 式全屏吸附滑动容器（TikTok Viewport）。
///
/// - 纵向 PageView，单卡吸附，仅保留上下滑动；
/// - 用原始指针事件 + [VelocityTracker] 测量抬手速度（不干扰手势竞技场）；
/// - 滚动开始（手指拖动）回调 [onSwipeStarted]，滚动结束回调 [onSettled]（最终页码 + 视口高度/秒）。
library;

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
    this.enabled = true,
    this.findChildIndexCallback,
  });

  /// 页面控制器。
  final PageController controller;

  /// 卡片数量。
  final int itemCount;
  final int baseOffset;
  final int currentIndex;
  final int contextGeneration;
  final bool enabled;
  final int? Function(Key)? findChildIndexCallback;

  /// 卡片构建器。
  final IndexedWidgetBuilder itemBuilder;

  /// 手指开始拖动。
  final VoidCallback onSwipeStarted;

  /// 吸附完成：最终页码与划走速度（视口高度/秒）。
  final void Function(int index, double velocity) onSettled;

  @override
  State<TikTokViewport> createState() => _TikTokViewportState();
}

class _TikTokViewportState extends State<TikTokViewport> {
  VelocityTracker? _velocityTracker;
  double _releaseVelocityPx = 0;
  double _viewportHeight = 1;
  bool _scrolling = false;
  bool _rebasing = false;

  @override
  void didUpdateWidget(covariant TikTokViewport oldWidget) {
    super.didUpdateWidget(oldWidget);
    final historyChanged = oldWidget.baseOffset != widget.baseOffset;
    final contextChanged = oldWidget.contextGeneration != widget.contextGeneration;
    final newlyBlocked = oldWidget.enabled && !widget.enabled;
    if (!historyChanged && !contextChanged && !newlyBlocked) return;
    _rebasing = true;
    _scrolling = false;
    if (widget.controller.hasClients) {
      widget.controller.jumpToPage(widget.currentIndex - widget.baseOffset);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _rebasing = false;
    });
  }

  void _onPointerDown(PointerDownEvent e) {
    _velocityTracker = VelocityTracker.withKind(e.kind)..addPosition(e.timeStamp, e.position);
  }

  void _onPointerMove(PointerMoveEvent e) => _velocityTracker?.addPosition(e.timeStamp, e.position);

  void _onPointerUp(PointerUpEvent e) {
    final tracker = _velocityTracker;
    if (tracker != null) {
      tracker.addPosition(e.timeStamp, e.position);
      _releaseVelocityPx = tracker.getVelocity().pixelsPerSecond.dy;
    }
    _velocityTracker = null;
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
      _scrolling = false;
      final page = widget.controller.hasClients ? (widget.controller.page ?? 0).round() : 0;
      final velocity = ImplicitFeedbackTracker.viewportsPerSecond(_releaseVelocityPx, _viewportHeight);
      _releaseVelocityPx = 0;
      widget.onSettled(widget.baseOffset + page, velocity);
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
          child: NotificationListener<ScrollNotification>(
            onNotification: _onScroll,
            child: PageView.builder(
              key: const ValueKey('tiktok-viewport'),
              controller: widget.controller,
              scrollDirection: Axis.vertical,
              physics: widget.enabled ? null : const NeverScrollableScrollPhysics(),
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
