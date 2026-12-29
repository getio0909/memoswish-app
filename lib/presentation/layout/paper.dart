/// 索引卡片的外观：蓝色桌面、带红线和蓝线的白卡片、像卡片盒隔页一样的标签。
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../accessibility/motion.dart';

/// 写在卡片和标签上的字：标题、卡组名、题面、分组名和主要按钮。
/// 其他说明文字用系统字体。
const paperFont = 'LXGW WenKai Lite';

TextStyle written(double size, {double height = 1.2, Color? color}) => TextStyle(
  fontFamily: paperFont,
  // 字体只有一种字重；写成别的字重会被系统描粗。
  fontWeight: FontWeight.w400,
  fontSize: size,
  height: height,
  letterSpacing: 0,
  color: color,
);

abstract final class Paper {
  static const radius = 7.0;
  static const edgeWidth = 1.2;

  /// 蓝线的间距和卡片顶部红线的位置。
  static const lineGap = 36.0;
  static const headHeight = 48.0;

  /// 三个首页的底色：透明，露出整个 App 后面的桌面。
  static const desk = Colors.transparent;

  /// 桌面上的内容到屏幕两边的距离，标题、卡片、按钮和标签都在这两条线上。
  static const deskMargin = 16.0;

  static Color card(BuildContext context) => Theme.of(context).colorScheme.surfaceContainerLowest;

  /// 没有翻到的标签：介于桌面和卡片之间，深色里也比翻到的一张暗。
  static Color behind(BuildContext context) => Color.lerp(Theme.of(context).colorScheme.surfaceDim, card(context), .5)!;

  /// 卡片和标签的描边。
  static Color edge(BuildContext context) => _edge(Theme.of(context).colorScheme);

  static Color _edge(ColorScheme scheme) => scheme.brightness == Brightness.light ? scheme.onSurface : scheme.outline;

  static BorderSide edgeSide(BuildContext context) => BorderSide(color: edge(context), width: edgeWidth);

  static BorderSide rule(BuildContext context) => BorderSide(color: Theme.of(context).colorScheme.outlineVariant);
}

/// 标题下面的红线。
class HeadLine extends StatelessWidget {
  const HeadLine({super.key});

  @override
  Widget build(BuildContext context) => Container(height: 2, color: Theme.of(context).colorScheme.primary);
}

/// 一张有描边的白卡片；[under] 是压在下面露出边的张数，最多两张。
class PaperCard extends StatelessWidget {
  const PaperCard({super.key, required this.child, this.under = 0, this.color});

  final Widget child;
  final int under;

  /// 换掉默认的白色；卡片内容自带颜色时使用。
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final card = CustomPaint(
      painter: _CardPainter(fill: color ?? Paper.card(context)),
      // 描边画在内容上面，滚动的内容不会盖住它。
      foregroundPainter: _CardPainter(edge: Paper.edge(context)),
      child: ClipRRect(borderRadius: BorderRadius.circular(Paper.radius), child: child),
    );
    return under == 0 ? card : PaperPile(count: under, child: card);
  }
}

/// 桌面上的一张卡片，占满学习卡片的位置；内容不多时下面留着空行。
class DeskCard extends StatelessWidget {
  const DeskCard({
    super.key,
    required this.title,
    this.titleKey,
    this.live = false,
    this.children = const [],
    this.rows = const [],
  });

  /// 学习卡片四周露出桌面的宽度；下面留出压着的卡片。
  static const margin = EdgeInsets.fromLTRB(Paper.deskMargin, 8, Paper.deskMargin, 20);
  static const maxWidth = 760.0;

  final String title;
  final Key? titleKey;

  /// 内容出现时由读屏播报。
  final bool live;
  final List<Widget> children;

  /// 自己带蓝线的行，排在 [children] 之后；文字左右留白，线画满整张卡片。
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => Center(
    child: Container(
      constraints: const BoxConstraints(maxWidth: maxWidth),
      padding: margin,
      child: PaperCard(
        child: LayoutBuilder(
          builder: (context, area) => SingleChildScrollView(
            primary: false,
            child: RuledRest(
              minHeight: area.maxHeight,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                    child: Semantics(
                      header: true,
                      liveRegion: live,
                      child: Text(
                        title,
                        key: titleKey,
                        style: written(24, height: 1.3, color: Theme.of(context).colorScheme.onSurface),
                      ),
                    ),
                  ),
                  const HeadLine(),
                  for (final child in children)
                    Container(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                      decoration: BoxDecoration(border: Border(bottom: Paper.rule(context))),
                      alignment: AlignmentDirectional.centerStart,
                      child: child,
                    ),
                  for (final row in rows) RowInset(child: row),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// 卡片里自带蓝线的行：文字离卡片边缘留白，线画满整张卡片。
class RowInset extends InheritedWidget {
  const RowInset({super.key, required super.child});

  static double of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<RowInset>() == null ? 0 : 16;

  @override
  bool updateShouldNotify(RowInset oldWidget) => false;
}

/// 压在 [child] 下面、略微歪斜的卡片。
class PaperPile extends StatelessWidget {
  const PaperPile({super.key, required this.count, required this.child});

  final int count;
  final Widget child;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _PilePainter(count: count, fill: Paper.card(context), edge: Paper.edge(context)),
    child: child,
  );
}

void _paintCard(Canvas canvas, Size size, {Color? fill, Color? edge}) {
  final shape = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(Paper.radius));
  if (fill != null) canvas.drawRRect(shape, Paint()..color = fill);
  if (edge != null) {
    canvas.drawRRect(
      shape.deflate(Paper.edgeWidth / 2),
      Paint()
        ..color = edge
        ..style = PaintingStyle.stroke
        ..strokeWidth = Paper.edgeWidth,
    );
  }
}

class _CardPainter extends CustomPainter {
  const _CardPainter({this.fill, this.edge});

  final Color? fill;
  final Color? edge;

  @override
  void paint(Canvas canvas, Size size) => _paintCard(canvas, size, fill: fill, edge: edge);

  @override
  bool shouldRepaint(_CardPainter old) => old.fill != fill || old.edge != edge;
}

class _PilePainter extends CustomPainter {
  const _PilePainter({required this.count, required this.fill, required this.edge});

  /// 每张露出的宽度，按卡片高度换算成角度，大屏上也不会歪得更厉害。
  static const _shifts = [9.0, -6.0];

  final int count;
  final Color fill;
  final Color edge;

  @override
  void paint(Canvas canvas, Size size) {
    for (final shift in _shifts.skip(_shifts.length - count.clamp(0, 2))) {
      canvas
        ..save()
        ..translate(size.width / 2, size.height / 2)
        ..rotate(math.atan(shift / (size.longestSide / 2)))
        ..translate(-size.width / 2, -size.height / 2);
      _paintCard(canvas, size, fill: fill, edge: edge);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_PilePainter old) => old.count != count || old.fill != fill || old.edge != edge;
}

/// 内容不足 [minHeight] 时，剩下的地方画蓝线；线从不穿过文字。
class RuledRest extends SingleChildRenderObjectWidget {
  const RuledRest({super.key, required this.minHeight, required super.child});

  final double minHeight;

  @override
  RenderRuledRest createRenderObject(BuildContext context) =>
      RenderRuledRest(minHeight, Theme.of(context).colorScheme.outlineVariant);

  @override
  void updateRenderObject(BuildContext context, RenderRuledRest renderObject) => renderObject
    ..minHeight = minHeight
    ..color = Theme.of(context).colorScheme.outlineVariant;
}

class RenderRuledRest extends RenderProxyBox {
  RenderRuledRest(this._minHeight, this._color);

  double _minHeight;
  set minHeight(double value) {
    if (value == _minHeight) return;
    _minHeight = value;
    markNeedsLayout();
  }

  Color _color;
  set color(Color value) {
    if (value == _color) return;
    _color = value;
    markNeedsPaint();
  }

  double _extent(double child) => math.max(child, _minHeight.isFinite ? _minHeight : 0);

  @override
  double computeMinIntrinsicHeight(double width) => _extent(super.computeMinIntrinsicHeight(width));

  @override
  double computeMaxIntrinsicHeight(double width) => _extent(super.computeMaxIntrinsicHeight(width));

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final content = child!.getDryLayout(constraints.copyWith(minHeight: 0));
    return constraints.constrain(Size(content.width, _extent(content.height)));
  }

  @override
  void performLayout() {
    child!.layout(constraints.copyWith(minHeight: 0), parentUsesSize: true);
    size = constraints.constrain(Size(child!.size.width, _extent(child!.size.height)));
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset);
    paintRules(context.canvas, offset & size, _color, from: child!.size.height);
  }
}

/// 从 [from] 到底边均分成行，行距接近 [Paper.lineGap]，最后一行正好到底，不剩半截空白。
void paintRules(Canvas canvas, Rect area, Color color, {double from = 0}) {
  final paint = Paint()
    ..color = color
    ..strokeWidth = 1;
  final rest = area.height - from;
  final rows = (rest / Paper.lineGap).round();
  for (var row = 1; row < rows; row++) {
    final y = area.top + from + rest * row / rows;
    canvas.drawLine(Offset(area.left, y), Offset(area.right, y), paint);
  }
}

/// 只画蓝线的空白。
class RuledSpace extends StatelessWidget {
  const RuledSpace({super.key});

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _RulesPainter(Theme.of(context).colorScheme.outlineVariant), size: Size.infinite);
}

class _RulesPainter extends CustomPainter {
  const _RulesPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) => paintRules(canvas, Offset.zero & size, color);

  @override
  bool shouldRepaint(_RulesPainter old) => old.color != color;
}

/// 卡片盒里的隔页：上缘凸出一个标签，下面的内容和标签连成一张。
class DividerTabBorder extends OutlinedBorder {
  const DividerTabBorder({super.side, required this.tabStart, required this.tabWidth, this.closed = false});

  static const tabHeight = 28.0;
  static const _slope = 8.0;

  /// 标签左缘到卡片左缘的距离。
  final double tabStart;
  final double tabWidth;

  /// 最后一张画出下缘；其余的下缘被后面一张挡住。
  final bool closed;

  Path _path(Rect rect, {required bool close, double inset = 0}) {
    const h = tabHeight;
    const r = Paper.radius;
    final left = rect.left + tabStart;
    final right = left + tabWidth - inset * 2;
    final top = rect.top;
    final body = top + h;
    final path = Path()
      ..moveTo(rect.left, rect.bottom)
      ..lineTo(rect.left, body + r)
      ..quadraticBezierTo(rect.left, body, rect.left + r, body)
      ..lineTo(left - _slope, body)
      ..quadraticBezierTo(left, body, left + 2, body - 7)
      ..lineTo(left + _slope - 2, top + 6)
      ..quadraticBezierTo(left + _slope, top, left + _slope + 6, top)
      ..lineTo(right - _slope - 6, top)
      ..quadraticBezierTo(right - _slope, top, right - _slope + 2, top + 6)
      ..lineTo(right - 2, body - 7)
      ..quadraticBezierTo(right, body, right + _slope, body)
      ..lineTo(rect.right - r, body)
      ..quadraticBezierTo(rect.right, body, rect.right, body + r)
      ..lineTo(rect.right, rect.bottom);
    return close ? (path..close()) : path;
  }

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => _path(rect, close: true);

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) => _path(rect, close: true);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) =>
      // 描边整条画在卡片里面；标签右边也往里收，否则会被裁掉一半。
      canvas.drawPath(_path(rect.deflate(side.width / 2), close: closed, inset: side.width / 2), side.toPaint());

  @override
  DividerTabBorder copyWith({BorderSide? side}) =>
      DividerTabBorder(side: side ?? this.side, tabStart: tabStart, tabWidth: tabWidth, closed: closed);

  @override
  ShapeBorder scale(double t) =>
      DividerTabBorder(side: side.scale(t), tabStart: tabStart * t, tabWidth: tabWidth * t, closed: closed);
}

/// 收藏后夹在卡片右上角的红丝带。
class SavedRibbon extends StatelessWidget {
  const SavedRibbon({super.key, required this.saved, required this.animate});

  static const size = Size(18, 40);

  final bool saved;
  final bool animate;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: ClipRect(
      child: SizedBox.fromSize(
        size: size,
        child: AnimatedSlide(
          offset: Offset(0, saved ? 0 : -1),
          duration: animate ? const Duration(milliseconds: 320) : Duration.zero,
          curve: saved ? Curves.easeOutBack : Curves.easeIn,
          child: CustomPaint(painter: _RibbonPainter(Theme.of(context).colorScheme.primary)),
        ),
      ),
    ),
  );
}

class _RibbonPainter extends CustomPainter {
  const _RibbonPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    // 上端多画一截，弹回时不会露出缝。
    final path = Path()
      ..moveTo(0, -12)
      ..lineTo(w, -12)
      ..lineTo(w, size.height - 2)
      ..lineTo(w / 2, size.height - 10)
      ..lineTo(0, size.height - 2)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_RibbonPainter old) => old.color != color;
}

/// 卡片盒里的一张：标签写分类，点按时稍稍抽起。相同分类的标签总在同一个位置。
class BoxCard extends StatefulWidget {
  const BoxCard({
    super.key,
    required this.tab,
    required this.position,
    this.last = false,
    this.selected = false,
    required this.builder,
  });

  final String tab;

  /// 标签的位置，按分类取；左、中、右三处轮流。
  final int position;
  final bool last;
  final bool selected;

  /// 卡片内容；把第二个参数交给可以点按的部分，按下时整张卡片抬起。
  final Widget Function(BuildContext context, ValueChanged<bool> onPressed) builder;

  @override
  State<BoxCard> createState() => _BoxCardState();
}

class _BoxCardState extends State<BoxCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tabStyle = Theme.of(context).textTheme.labelMedium!
        .copyWith(fontWeight: FontWeight.w700, color: scheme.onSecondaryContainer);
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final painter = TextPainter(
          text: TextSpan(text: widget.tab, style: tabStyle),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.4),
          maxLines: 1,
        )..layout();
        final tabWidth = (painter.width + 44).clamp(104.0, width * .6);
        painter.dispose();
        final start = 16 + (widget.position % 3) * (width - tabWidth - 32) / 2;
        return AnimatedContainer(
          duration: reduceMotionOf(context) ? Duration.zero : const Duration(milliseconds: 120),
          curve: Curves.easeOut,
          transform: Matrix4.translationValues(0, _pressed ? -5 : 0, 0),
          child: Semantics(
            container: true,
            child: Material(
              color: widget.selected ? scheme.secondaryContainer : Paper.card(context),
              clipBehavior: Clip.antiAlias,
              shape: DividerTabBorder(
                side: Paper.edgeSide(context),
                tabStart: start,
                tabWidth: tabWidth,
                closed: widget.last,
              ),
              child: Stack(
                children: [
                  PositionedDirectional(
                    start: start,
                    top: 0,
                    width: tabWidth,
                    height: DividerTabBorder.tabHeight,
                    child: ColoredBox(
                      color: scheme.surfaceContainerHigh,
                      child: Center(
                        // 卡片自己的语义里已经报出标签上的内容。
                        child: ExcludeSemantics(
                          child: Text(
                            widget.tab,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.4),
                            style: tabStyle,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: DividerTabBorder.tabHeight),
                    child: widget.builder(context, (pressed) => setState(() => _pressed = pressed)),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
