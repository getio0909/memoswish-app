/// 3D 翻转卡片容器（正面 ↔ 背面）。
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../accessibility/motion.dart';
import 'card_pile.dart';

/// 3D 翻转容器。
class FlipCard extends StatefulWidget {
  /// 构造。
  const FlipCard({super.key, required this.front, required this.back, required this.showBack});

  /// 正面。
  final Widget front;

  /// 背面。
  final Widget back;

  /// 是否显示背面。
  final bool showBack;

  @override
  State<FlipCard> createState() => _FlipCardState();
}

class _FlipCardState extends State<FlipCard> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
    value: widget.showBack ? 1 : 0,
  );

  @override
  void didUpdateWidget(covariant FlipCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.showBack != widget.showBack) {
      if (reduceMotionOf(context)) {
        _controller.value = widget.showBack ? 1 : 0;
      } else if (widget.showBack) {
        _controller.forward();
      } else {
        _controller.reverse();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final disableAnimations = reduceMotionOf(context);
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        if (disableAnimations) {
          return widget.showBack ? widget.back : widget.front;
        }
        final t = Curves.easeInOutCubic.transform(_controller.value);
        final angle = t * math.pi;
        final showingBack = angle > math.pi / 2;
        // 透视 + 绕 Y 轴旋转；背面再额外旋转 180° 以免文字镜像
        final transform = Matrix4.identity()
          ..setEntry(3, 2, 0.0012)
          ..rotateY(angle);
        final lift = liftScale(_controller.value);
        return Transform.scale(
          scale: lift,
          child: Transform(
            alignment: Alignment.center,
            transform: transform,
            child: showingBack
                ? Transform(alignment: Alignment.center, transform: Matrix4.rotationY(math.pi), child: widget.back)
                : widget.front,
          ),
        );
      },
    );
  }
}
