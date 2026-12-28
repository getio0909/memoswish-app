import 'package:flutter/material.dart';

import '../accessibility/motion.dart';
import '../l10n/localization.dart';
import 'paper.dart';
import 'reading_layout.dart';

enum MainDestination { study, community, profile }

/// 三个首页的标签，像卡片盒里的隔页；选中的一张抽出来一截，下缘有红线。
class MainNavigation extends StatelessWidget {
  const MainNavigation({super.key, required this.selected, required this.onSelected});

  final MainDestination selected;
  final ValueChanged<MainDestination> onSelected;

  static const _fontSize = 19.0;
  static const _raised = 6.0;
  static const _gap = 8.0;

  /// 文字到标签两边的距离。
  static const _inset = 9.0;

  @override
  Widget build(BuildContext context) {
    // 键盘盖住底栏时不再占位，否则搜索结果与键盘之间会空出一条。
    // 键盘属于上层面板时底栏保持原样，免得后面的页面跟着变高。
    if (MediaQuery.viewInsetsOf(context).bottom > 0 && (ModalRoute.isCurrentOf(context) ?? true)) {
      return const SizedBox.shrink();
    }
    final s = stringsOf(context);
    final labels = [s.navStudy, s.communityTitle, s.navProfile];
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: ReadingLayout.maxTitleScale);
    final height = (scaler.scale(_fontSize) * 1.2 + 22).clamp(ReadingLayout.touchTarget, double.infinity);
    return ColoredBox(
      key: const ValueKey('main-navigation'),
      color: Paper.desk(context),
      child: SafeArea(
        top: false,
        child: Align(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: ReadingLayout.maxWidth),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: SizedBox(
                height: height + _raised + 4,
                child: LayoutBuilder(
                  builder: (context, area) {
                    final room = (area.maxWidth - _gap * (labels.length - 1)) / labels.length - _inset * 2;
                    final fit = ReadingLayout.fitTogether(
                      context,
                      [for (final label in labels) (label, room)],
                      written(_fontSize),
                      scaler: scaler,
                    );
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: _gap,
                      children: [
                        for (final (index, label) in labels.indexed)
                          Expanded(
                            child: NavigationTab(
                              label: label,
                              position: MaterialLocalizations.of(context)
                                  .tabLabel(tabIndex: index + 1, tabCount: labels.length),
                              selected: index == selected.index,
                              height: height + (index == selected.index ? _raised : 0),
                              fontSize: _fontSize * fit,
                              scaler: scaler,
                              onTap: () => onSelected(MainDestination.values[index]),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 底栏的一个标签。
class NavigationTab extends StatelessWidget {
  const NavigationTab({
    super.key,
    required this.label,
    required this.position,
    required this.selected,
    required this.height,
    required this.fontSize,
    required this.scaler,
    required this.onTap,
  });

  final String label;
  final String position;
  final bool selected;
  final double height;
  final double fontSize;
  final TextScaler scaler;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final duration = reduceMotionOf(context) ? Duration.zero : const Duration(milliseconds: 180);
    return MergeSemantics(
      child: Semantics(
        selected: selected,
        label: position,
        child: AnimatedContainer(
          duration: duration,
          curve: Curves.easeOutCubic,
          height: height,
          child: Material(
            color: selected ? Paper.card(context) : scheme.surfaceContainerHigh,
            clipBehavior: Clip.antiAlias,
            shape: _HangingTabBorder(side: Paper.edgeSide(context)),
            child: InkWell(
              onTap: onTap,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label,
                        maxLines: 1,
                        textScaler: scaler,
                        style: written(fontSize, color: scheme.onSurface),
                      ),
                    ),
                  ),
                  PositionedDirectional(
                    start: 14,
                    end: 14,
                    bottom: 8,
                    child: AnimatedScale(
                      scale: selected ? 1 : 0,
                      duration: duration,
                      curve: Curves.easeOutCubic,
                      child: const HeadLine(),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 从上缘垂下来的标签，上缘不描边。
class _HangingTabBorder extends OutlinedBorder {
  const _HangingTabBorder({super.side});

  Path _path(Rect rect, {required bool close}) {
    const r = Radius.circular(Paper.radius);
    final path = Path()
      ..moveTo(rect.left, rect.top)
      ..lineTo(rect.left, rect.bottom - r.y)
      ..arcToPoint(Offset(rect.left + r.x, rect.bottom), radius: r, clockwise: false)
      ..lineTo(rect.right - r.x, rect.bottom)
      ..arcToPoint(Offset(rect.right, rect.bottom - r.y), radius: r, clockwise: false)
      ..lineTo(rect.right, rect.top);
    return close ? (path..close()) : path;
  }

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => _path(rect, close: true);

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) => _path(rect, close: true);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) =>
      canvas.drawPath(_path(rect.deflate(side.width / 2), close: false), side.toPaint());

  @override
  _HangingTabBorder copyWith({BorderSide? side}) => _HangingTabBorder(side: side ?? this.side);

  @override
  ShapeBorder scale(double t) => _HangingTabBorder(side: side.scale(t));
}
