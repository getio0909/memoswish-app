/// 换卡片时的动作：最上面一张从卡片堆上滑走，露出下面已经放好的一张；往回翻则是放回来。
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../layout/paper.dart';

/// 当前几页各自的卡片，以及手指按在卡片的哪一侧。
class PileState {
  final _cards = <int, RenderBox>{};

  /// 按在右侧为正，松手后卡片朝另一侧歪。
  double grip = .4;
}

/// 把 [child] 放进卡片堆的第 [index] 层。[index] 与 [controller] 的页码对应。
class PilePage extends StatelessWidget {
  const PilePage({
    super.key,
    required this.index,
    required this.logicalIndex,
    required this.controller,
    required this.state,
    required this.child,
  });

  final int index;

  /// 前面的卡片被回收后 [index] 会变，这个编号不变。
  final int logicalIndex;
  final PageController controller;
  final PileState state;
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => AnimatedBuilder(
      animation: controller,
      builder: (context, child) {
        // 旋转屏幕的一帧里新旧两个视口会同时使用同一个控制器。
        final position = controller.positions.length == 1 ? controller.position : null;
        final page = position?.hasContentDimensions == true ? controller.page : null;
        // 正数在下面等着，负数正在离开。
        final depth = page == null ? 0.0 : (index - page).clamp(-1.0, 1.0);
        final below = depth > 0 && depth < 1;
        final height = constraints.maxHeight;
        return Transform.translate(
          offset: Offset(0, below ? -depth * height : 0),
          child: ClipPath(
            // 页面按先后次序绘制，后一张会盖住前一张；这里把前一张的位置让出来。
            clipper: below ? _Uncovered(controller, () => state._cards[logicalIndex - 1]) : null,
            clipBehavior: below ? Clip.antiAlias : Clip.none,
            child: _PileScope(depth: depth, height: height, state: state, index: logicalIndex, child: child!),
          ),
        );
      },
      child: child,
    ),
  );
}

class _Uncovered extends CustomClipper<Path> {
  _Uncovered(PageController controller, this.above) : super(reclip: controller);

  final ValueGetter<RenderBox?> above;

  @override
  Path getClip(Size size) {
    // 滑出边缘的部分也要画，范围放宽。
    final all = Path()..addRect((Offset.zero & size).inflate(size.longestSide));
    final card = above();
    if (card == null || !card.hasSize) return all;
    final viewport = RenderAbstractViewport.maybeOf(card);
    if (viewport is! RenderObject) return all;
    final outline = Path()
      ..addRRect(RRect.fromRectAndRadius(Offset.zero & card.size, const Radius.circular(Paper.radius)));
    return Path.combine(
      PathOperation.difference,
      all,
      outline.transform(card.getTransformTo(viewport as RenderObject).storage),
    );
  }

  @override
  bool shouldReclip(_Uncovered old) => true;
}

class _PileScope extends InheritedWidget {
  const _PileScope({
    required this.depth,
    required this.height,
    required this.state,
    required this.index,
    required super.child,
  });

  final double depth;
  final double height;
  final PileState state;
  final int index;

  static _PileScope? of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<_PileScope>();

  @override
  bool updateShouldNotify(_PileScope old) => old.depth != depth || old.height != height || old.index != index;
}

/// 换卡片时留在原处的部分：标题栏、提示和底部按钮。两页各有一份，滑过一半时换成另一份。
class PileFixed extends StatelessWidget {
  const PileFixed({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scope = _PileScope.of(context);
    final depth = scope?.depth ?? 0;
    final leaving = depth < 0;
    final hidden = leaving ? depth <= -.5 : depth > .5;
    return Transform.translate(
      offset: Offset(0, leaving && depth > -1 ? -depth * scope!.height : 0),
      child: Opacity(opacity: hidden && depth.abs() < 1 ? 0 : 1, child: child),
    );
  }
}

/// 卡片本身：离开时朝手指的另一侧歪，等在下面时略微歪着，轮到它时摆正。
class PileCard extends StatelessWidget {
  const PileCard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scope = _PileScope.of(context);
    if (scope == null) return child;
    final depth = scope.depth;
    final angle = depth < 0 ? -depth * .16 * -scope.state.grip : -.018 * Curves.easeIn.transform(depth);
    return Transform.rotate(
      angle: depth.abs() >= 1 ? 0 : angle,
      alignment: depth < 0 ? Alignment.bottomCenter : Alignment.center,
      child: _CardOutline(state: scope.state, index: scope.index, child: child),
    );
  }
}

/// 登记卡片此刻的位置，供下面一张让出来。
class _CardOutline extends SingleChildRenderObjectWidget {
  const _CardOutline({required this.state, required this.index, required super.child});

  final PileState state;
  final int index;

  @override
  _RenderCardOutline createRenderObject(BuildContext context) => _RenderCardOutline(state, index);

  @override
  void updateRenderObject(BuildContext context, _RenderCardOutline renderObject) => renderObject.move(state, index);
}

class _RenderCardOutline extends RenderProxyBox {
  _RenderCardOutline(this._state, this._index);

  PileState _state;
  int _index;

  void move(PileState state, int index) {
    if (state == _state && index == _index) return;
    _leave();
    _state = state;
    _index = index;
    if (attached) _state._cards[_index] = this;
  }

  void _leave() {
    if (_state._cards[_index] == this) _state._cards.remove(_index);
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _state._cards[_index] = this;
  }

  @override
  void detach() {
    _leave();
    super.detach();
  }
}

/// 翻到一半时卡片离桌面最远，稍微放大。
double liftScale(double turn) => 1 + .035 * math.sin(turn * math.pi);
