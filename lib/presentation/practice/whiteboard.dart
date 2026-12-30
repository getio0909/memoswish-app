import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../engine/practice/practice_judge.dart';
import '../accessibility/motion.dart';
import '../l10n/localization.dart';
import '../layout/paper.dart';
import '../layout/reading_layout.dart';

/// 写在白板上的笔画，按先后排列。
class WhiteboardController extends ChangeNotifier {
  final _strokes = <List<Offset>>[];
  int? _pointer;

  bool get isEmpty => _strokes.isEmpty;

  List<Stroke> get strokes => [
    for (final stroke in _strokes)
      Float32List.fromList([
        for (final point in stroke) ...[point.dx, point.dy],
      ]),
  ];

  void _down(PointerEvent event) {
    // 一次只跟一根手指，手掌碰到不会多出笔画。
    if (_pointer != null) return;
    _pointer = event.pointer;
    _strokes.add([event.localPosition]);
    notifyListeners();
  }

  void _move(PointerEvent event) {
    if (event.pointer != _pointer) return;
    final stroke = _strokes.last;
    if ((stroke.last - event.localPosition).distance < 1.5) return;
    stroke.add(event.localPosition);
    notifyListeners();
  }

  void _up(PointerEvent event) {
    if (event.pointer == _pointer) _pointer = null;
  }

  void undo() {
    if (_strokes.isEmpty) return;
    _strokes.removeLast();
    _pointer = null;
    notifyListeners();
  }

  void clear() {
    _strokes.clear();
    _pointer = null;
    notifyListeners();
  }
}

/// 手写的白板。汉字给出田字格，格数就是字数；其他文字给几条线，写在哪里、写多大都行。
class Whiteboard extends StatelessWidget {
  const Whiteboard({
    super.key,
    required this.controller,
    required this.enabled,
    this.cells = 0,
    this.mark,
    this.action,
    this.semanticLabel,
  });

  final WhiteboardController controller;
  final bool enabled;
  final int cells;

  /// 核对以后用红笔画的记号。
  final Widget? mark;

  /// 核对以后放在右下角，代替撤回和擦掉。
  final Widget? action;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final scheme = Theme.of(context).colorScheme;
    return PaperCard(
      child: ListenableBuilder(
        listenable: controller,
        builder: (context, _) => Stack(
          fit: StackFit.expand,
          children: [
            CustomPaint(
              painter: _GuidePainter(cells: cells, color: scheme.outlineVariant),
            ),
            if (controller.isEmpty && enabled)
              IgnorePointer(
                child: CustomSingleChildLayout(
                  delegate: _HintLayout(cells),
                  child: ExcludeSemantics(
                    child: Text(s.dictationBoardHint, style: written(20, color: scheme.onSurfaceVariant)),
                  ),
                ),
              ),
            Semantics(
              label: semanticLabel ?? s.dictationBoard,
              child: IgnorePointer(
                ignoring: !enabled,
                child: RawGestureDetector(
                  behavior: HitTestBehavior.opaque,
                  // 白板先拿下手势，外面的滚动和系统返回以外的滑动都不会抢走笔画。
                  gestures: {
                    EagerGestureRecognizer: GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(
                      EagerGestureRecognizer.new,
                      (_) {},
                    ),
                  },
                  child: Listener(
                    behavior: HitTestBehavior.opaque,
                    onPointerDown: controller._down,
                    onPointerMove: controller._move,
                    onPointerUp: controller._up,
                    onPointerCancel: controller._up,
                    child: RepaintBoundary(
                      child: CustomPaint(painter: _InkPainter(controller, scheme.onSurface), size: Size.infinite),
                    ),
                  ),
                ),
              ),
            ),
            if (mark case final mark?) IgnorePointer(child: ExcludeSemantics(child: mark)),
            if (action case final action?) PositionedDirectional(end: 12, bottom: 4, child: action),
            if (enabled)
              PositionedDirectional(
                end: 4,
                bottom: 4,
                child: Row(
                  spacing: ReadingLayout.gap,
                  children: [
                    IconButton(
                      key: const ValueKey('board-undo'),
                      style: ReadingLayout.buttonStyle,
                      tooltip: s.dictationUndo,
                      onPressed: controller.isEmpty ? null : controller.undo,
                      icon: const Icon(Icons.undo),
                    ),
                    IconButton(
                      key: const ValueKey('board-clear'),
                      style: ReadingLayout.buttonStyle,
                      tooltip: s.dictationClear,
                      onPressed: controller.isEmpty ? null : controller.clear,
                      icon: const Icon(Icons.cleaning_services_outlined),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 提示写在中间那条线上，或第一个格子里，不压着线。
class _HintLayout extends SingleChildLayoutDelegate {
  const _HintLayout(this.cells);
  final int cells;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) => constraints.loosen();

  @override
  Offset getPositionForChild(Size size, Size child) {
    if (cells > 0) {
      final cell = _GuidePainter.cellsOf(size, cells).first;
      return Offset(cell.center.dx - child.width / 2, cell.top + cell.height * .25 - child.height / 2);
    }
    final lines = _GuidePainter.linesOf(size);
    return Offset((size.width - child.width) / 2, lines[lines.length ~/ 2] - child.height - 2);
  }

  @override
  bool shouldRelayout(_HintLayout old) => old.cells != cells;
}

class _GuidePainter extends CustomPainter {
  const _GuidePainter({required this.cells, required this.color});

  final int cells;
  final Color color;

  /// 工具按钮占去的底边。
  static const _tools = 52.0;

  /// 写字用的线比卡片上的蓝线疏，手指写得下。
  static List<double> linesOf(Size size) {
    final area = size.height - _tools;
    final rows = math.max(1, (area / 104).round());
    return [for (var row = 1; row <= rows; row++) area * row / rows - 18];
  }

  /// 在一行几个字里挑格子最大的排法。
  static List<Rect> cellsOf(Size size, int cells) {
    final area = Size(size.width - 24, size.height - _tools - 12);
    var columns = 1;
    var side = 0.0;
    for (var count = 1; count <= cells; count++) {
      final fit = math.min(area.width / count, area.height / (cells / count).ceil());
      if (fit > side + .5) {
        side = fit;
        columns = count;
      }
    }
    final left = (size.width - side * columns) / 2;
    final top = 12 + math.max(0, (area.height - side * (cells / columns).ceil()) / 2);
    return [
      for (var i = 0; i < cells; i++)
        Rect.fromLTWH(left + (i % columns) * side, top + (i ~/ columns) * side, side, side).deflate(3),
    ];
  }

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = color
      ..strokeWidth = 1;
    if (cells == 0) {
      for (final y in linesOf(size)) {
        canvas.drawLine(Offset(16, y), Offset(size.width - 16, y), line);
      }
      return;
    }
    final edge = Paint()
      ..color = color
      ..strokeWidth = 1.6
      ..style = PaintingStyle.stroke;
    for (final box in cellsOf(size, cells)) {
      canvas.drawRect(box, edge);
      _dashes(canvas, box.centerLeft, box.centerRight, line);
      _dashes(canvas, box.topCenter, box.bottomCenter, line);
    }
  }

  static void _dashes(Canvas canvas, Offset from, Offset to, Paint paint) {
    final length = (to - from).distance;
    final step = (to - from) / length;
    for (var at = 4.0; at < length - 4; at += 10) {
      canvas.drawLine(from + step * at, from + step * math.min(at + 5, length), paint);
    }
  }

  @override
  bool shouldRepaint(_GuidePainter old) => old.cells != cells || old.color != color;
}

class _InkPainter extends CustomPainter {
  _InkPainter(this.controller, this.color) : super(repaint: controller);

  final WhiteboardController controller;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..color = color
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    for (final stroke in controller._strokes) {
      if (stroke.length < 3) {
        canvas.drawLine(stroke.first, stroke.last + const Offset(.1, .1), pen);
        continue;
      }
      // 经过相邻两点的中点画曲线，笔迹没有折角。
      final path = Path()..moveTo(stroke.first.dx, stroke.first.dy);
      for (var i = 1; i < stroke.length - 1; i++) {
        final middle = (stroke[i] + stroke[i + 1]) / 2;
        path.quadraticBezierTo(stroke[i].dx, stroke[i].dy, middle.dx, middle.dy);
      }
      path.lineTo(stroke.last.dx, stroke.last.dy);
      canvas.drawPath(path, pen);
    }
  }

  @override
  bool shouldRepaint(_InkPainter old) => old.controller != controller || old.color != color;
}

/// 老师批作业那样用红笔打的勾，一笔画出来。
class RedTick extends StatelessWidget {
  const RedTick({super.key});

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: reduceMotionOf(context) ? 1 : 0, end: 1),
    duration: const Duration(milliseconds: 380),
    curve: const Cubic(.3, .1, .2, 1),
    builder: (context, drawn, _) =>
        CustomPaint(painter: _TickPainter(drawn, Theme.of(context).colorScheme.primary), size: Size.infinite),
  );
}

class _TickPainter extends CustomPainter {
  const _TickPainter(this.drawn, this.color);

  final double drawn;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (drawn <= 0) return;
    final unit = math.min(size.width, size.height) * .3;
    final corner = Offset(size.width - unit * 1.25, size.height - unit * .35);
    final path = Path()
      ..moveTo(corner.dx - unit * .42, corner.dy - unit * .46)
      ..quadraticBezierTo(corner.dx - unit * .16, corner.dy - unit * .2, corner.dx, corner.dy)
      ..quadraticBezierTo(
        corner.dx + unit * .3,
        corner.dy - unit * .72,
        corner.dx + unit * .98,
        corner.dy - unit * 1.12,
      );
    final metric = path.computeMetrics().first;
    canvas.drawPath(
      metric.extractPath(0, metric.length * drawn),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(5, unit * .07)
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_TickPainter old) => old.drawn != drawn || old.color != color;
}
