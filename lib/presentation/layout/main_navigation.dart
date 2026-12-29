import 'package:flutter/material.dart';

import '../accessibility/motion.dart';
import '../l10n/localization.dart';
import 'paper.dart';
import 'reading_layout.dart';

enum MainDestination { study, community, profile }

/// 三个首页的标签：四边描边的小卡片，选中的一张是白的，文字下面有红线。
class MainNavigation extends StatelessWidget {
  const MainNavigation({super.key, required this.selected, required this.onSelected});

  final MainDestination selected;
  final ValueChanged<MainDestination> onSelected;

  static const _fontSize = 19.0;
  static const _gap = 8.0;

  /// 与上面一排学习按钮隔开的距离，比按钮之间宽，两排才不会看成一组。
  static const _top = 8.0;

  /// 横屏时高度紧张，上面也没有那一排按钮。
  static const _topWhenShort = 4.0;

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
    final window = MediaQuery.sizeOf(context);
    final short = window.width > window.height && window.height < 480;
    return ColoredBox(
      key: const ValueKey('main-navigation'),
      color: Paper.desk,
      child: SafeArea(
        top: false,
        // 没有手势条的手机上，下面也留出一点桌面。
        minimum: const EdgeInsets.only(bottom: 4),
        child: Align(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: ReadingLayout.maxWidth),
            child: Padding(
              padding: EdgeInsets.fromLTRB(Paper.deskMargin, short ? _topWhenShort : _top, Paper.deskMargin, 4),
              child: SizedBox(
                height: height,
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
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: _gap,
                      children: [
                        for (final (index, label) in labels.indexed)
                          Expanded(
                            child: NavigationTab(
                              label: label,
                              position: MaterialLocalizations.of(context)
                                  .tabLabel(tabIndex: index + 1, tabCount: labels.length),
                              selected: index == selected.index,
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
    required this.fontSize,
    required this.scaler,
    required this.onTap,
  });

  final String label;
  final String position;
  final bool selected;
  final double fontSize;
  final TextScaler scaler;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final duration = reduceMotionOf(context) ? Duration.zero : const Duration(milliseconds: 180);
    final radius = BorderRadius.circular(Paper.radius);
    return MergeSemantics(
      child: Semantics(
        selected: selected,
        label: position,
        child: AnimatedContainer(
          duration: duration,
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            color: selected ? Paper.card(context) : Paper.behind(context),
            borderRadius: radius,
          ),
          foregroundDecoration: BoxDecoration(
            border: Border.fromBorderSide(Paper.edgeSide(context)),
            borderRadius: radius,
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onTap,
              borderRadius: radius,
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
                    bottom: 7,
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
