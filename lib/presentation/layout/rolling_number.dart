import 'dart:math';

import 'package:flutter/material.dart';

import '../accessibility/motion.dart';

/// 数值变化时逐位滚动，静止后就是普通文本。
///
/// 读屏只播报最终值；减少动态效果时直接显示结果。
class RollingNumber extends StatefulWidget {
  const RollingNumber(this.text, {super.key, required this.style});

  final String text;
  final TextStyle style;

  @override
  State<RollingNumber> createState() => _RollingNumberState();
}

class _RollingNumberState extends State<RollingNumber> with SingleTickerProviderStateMixin {
  late final AnimationController _controller =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 450))..addStatusListener((status) {
        if (status == AnimationStatus.completed) setState(() => _previous = null);
      });
  String? _previous;

  @override
  void didUpdateWidget(RollingNumber old) {
    super.didUpdateWidget(old);
    if (old.text == widget.text) return;
    if (reduceMotionOf(context)) {
      _controller.stop();
      _previous = null;
    } else {
      _previous = old.text;
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  static int _magnitude(String text) => int.tryParse(text.replaceAll(RegExp('[^0-9]'), '')) ?? 0;

  @override
  Widget build(BuildContext context) {
    final style = widget.style.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
    final previous = _previous;
    final next = widget.text;
    if (previous == null) return Text(next, style: style);
    final up = _magnitude(next) >= _magnitude(previous);
    final length = max(previous.length, next.length);
    final before = previous.padLeft(length);
    final after = next.padLeft(length);
    return Semantics(
      label: next,
      excludeSemantics: true,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < length; i++)
              if (before[i] == after[i])
                Text(after[i], style: style)
              else
                _RollingDigit(
                  before: before[i],
                  after: after[i],
                  up: up,
                  style: style,
                  // 低位先动，高位稍后跟上。
                  progress: Interval(
                    min(0.4, (length - 1 - i) * 0.08),
                    1,
                    curve: Curves.easeOutCubic,
                  ).transform(_controller.value),
                ),
          ],
        ),
      ),
    );
  }
}

class _RollingDigit extends StatelessWidget {
  const _RollingDigit({
    required this.before,
    required this.after,
    required this.up,
    required this.style,
    required this.progress,
  });

  final String before;
  final String after;
  final bool up;
  final TextStyle style;
  final double progress;

  @override
  Widget build(BuildContext context) {
    final direction = up ? 1.0 : -1.0;
    Widget digit(String text, double offset, double opacity) => FractionalTranslation(
      translation: Offset(0, offset),
      child: Opacity(
        opacity: opacity,
        child: Text(text, style: style),
      ),
    );
    return ClipRect(
      child: Stack(
        alignment: Alignment.center,
        children: [
          digit(before, -direction * progress, 1 - progress),
          digit(after, direction * (1 - progress), progress),
        ],
      ),
    );
  }
}
