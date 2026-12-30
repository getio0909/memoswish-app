import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../accessibility/motion.dart';
import '../../l10n/localization.dart';
import '../../layout/reading_layout.dart';

typedef HeaderAction = (String, IconData, VoidCallback, Key?);

/// 学习页的标题栏：卡组名称就是标题，点按后换卡组；下面一行是今天还剩多少张。
class FeedHeader extends StatelessWidget {
  const FeedHeader({
    super.key,
    required this.deck,
    this.left,
    required this.selectDeck,
    required this.stats,
    this.practise,
    required this.menu,
    this.deckFocusNode,
    this.trailing,
    this.compact = false,
  });
  final String deck;

  /// 今天还剩多少张；没有终点的来源为空，不显示。
  final int? left;
  final VoidCallback? selectDeck;
  final FocusNode? deckFocusNode;
  final VoidCallback? stats;

  /// 听写和跟读；这里没有外语词时为空，不显示。
  final VoidCallback? practise;
  final List<HeaderAction> menu;
  final Widget? trailing;

  /// 横屏时高度紧张，剩余张数与名称一样只放大到标题的上限。
  final bool compact;

  static const _padding = 4.0;
  static const _deckLine = 28.0;
  static const _leftLine = 16.0;

  static TextScaler _deckScaler(BuildContext context) =>
      MediaQuery.textScalerOf(context).clamp(maxScaleFactor: ReadingLayout.maxTitleScale);

  /// 放得下两行文字的高度；系统字号稍大时略高于标准的 56。
  static double heightOf(BuildContext context) => math.max(
    ReadingLayout.touchTarget + _padding * 2,
    _deckScaler(context).scale(_deckLine) + MediaQuery.textScalerOf(context).scale(_leftLine) + _padding * 2,
  );

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final theme = Theme.of(context);
    final color = theme.colorScheme;
    final heading = theme.textTheme.titleLarge!;
    const metadata = ReadingLayout.metadata;
    final deckScaler = _deckScaler(context);
    final leftScaler = compact ? deckScaler : MediaQuery.textScalerOf(context);
    // 名称与其他标签页的标题同字号、同一条左边线；右侧按钮也与它们对齐。
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(8, _padding, 0, _padding),
      child: Row(
        children: [
          Expanded(
            child: Tooltip(
              message: s.selectDeck,
              child: TextButton(
                key: const ValueKey('deck-filter-button'),
                focusNode: deckFocusNode,
                onPressed: selectDeck,
                style: TextButton.styleFrom(
                  minimumSize: const Size.square(ReadingLayout.touchTarget),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  foregroundColor: color.onSurface,
                  textStyle: Theme.of(context).textTheme.bodySmall,
                  // 离线时不能换卡组，名称仍要看得清。
                  disabledForegroundColor: color.onSurface,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      height: deckScaler.scale(_deckLine),
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              deck,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.start,
                              textScaler: deckScaler,
                              style: heading.copyWith(height: _deckLine / heading.fontSize!),
                            ),
                          ),
                          if (selectDeck != null) const Icon(Icons.expand_more, size: 24),
                        ],
                      ),
                    ),
                    // 没有数字时也留着这一行，载入和换卡组时名称不会上下跳动。
                    SizedBox(
                      height: leftScaler.scale(_leftLine),
                      child: switch (left) {
                        final left? when left > 0 => Text(
                          s.studyLeftLabel(left),
                          key: const ValueKey('study-left'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.start,
                          textScaler: leftScaler,
                          style: metadata.copyWith(
                            height: _leftLine / metadata.fontSize!,
                            color: color.onSurfaceVariant,
                          ),
                        ),
                        _ => null,
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: ReadingLayout.gap),
          if (practise != null) ...[
            IconButton(
              key: const ValueKey('practise-words'),
              style: ReadingLayout.buttonStyle,
              tooltip: s.practiceOpen,
              icon: Icon(Icons.draw_outlined, semanticLabel: s.practiceOpen),
              onPressed: practise,
            ),
            const SizedBox(width: ReadingLayout.gap),
          ],
          IconButton(
            key: const ValueKey('stats-starred-button'),
            style: ReadingLayout.buttonStyle,
            tooltip: s.learningStatsTitle,
            icon: Icon(Icons.bar_chart, semanticLabel: s.learningStatsTitle),
            onPressed: stats,
          ),
          if (trailing != null) ...[const SizedBox(width: ReadingLayout.gap), trailing!],
          if (menu.isNotEmpty) ...[
            const SizedBox(width: ReadingLayout.gap),
            PopupMenuButton<VoidCallback>(
              popUpAnimationStyle: motionStyleOf(context),
              key: const ValueKey('feed-overflow'),
              style: ReadingLayout.buttonStyle,
              tooltip: s.navigationMenu,
              icon: Icon(Icons.more_horiz, semanticLabel: s.navigationMenu),
              onSelected: (callback) => callback(),
              itemBuilder: (_) => [
                for (final (label, icon, action, key) in menu)
                  PopupMenuItem(
                    key: key,
                    value: action,
                    child: Row(
                      children: [
                        Icon(icon),
                        const SizedBox(width: 12),
                        Flexible(child: Text(label)),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
