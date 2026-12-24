import 'package:flutter/material.dart';

import '../../accessibility/motion.dart';
import '../../brand_mark.dart';
import '../../l10n/localization.dart';
import '../../layout/reading_layout.dart';

typedef HeaderAction = (String, IconData, VoidCallback, Key?);

class FeedHeader extends StatelessWidget {
  const FeedHeader({
    super.key,
    required this.brand,
    required this.deck,
    this.left,
    required this.selectDeck,
    required this.stats,
    required this.menu,
    this.deckFocusNode,
    this.trailing,
  });
  final String brand;
  final String deck;

  /// 今天还剩多少张；没有终点的来源为空，不显示。
  final int? left;
  final VoidCallback? selectDeck;
  final FocusNode? deckFocusNode;
  final VoidCallback? stats;
  final List<HeaderAction> menu;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final textScaler = MediaQuery.textScalerOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide =
            constraints.maxWidth > 560 &&
            ReadingLayout.textWidth(context, brand, Theme.of(context).textTheme.titleMedium!) <
                constraints.maxWidth / 4;
        return Row(
          children: [
            Semantics(label: wide ? null : brand, child: const BrandMark(size: 28)),
            if (wide)
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 8),
                child: Text(brand, style: Theme.of(context).textTheme.titleMedium),
              ),
            const SizedBox(width: 8),
            Expanded(
              child: TextButton(
                key: const ValueKey('deck-filter-button'),
                focusNode: deckFocusNode,
                onPressed: selectDeck,
                style: TextButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  padding: const EdgeInsetsDirectional.only(start: 16, end: 8),
                  backgroundColor: Theme.of(context).colorScheme.surfaceContainerHigh,
                  foregroundColor: Theme.of(context).colorScheme.onSurface,
                ),
                child: Row(
                  children: [
                    Expanded(child: Text(deck, maxLines: 1, overflow: TextOverflow.ellipsis)),
                    // 大字号的窄屏先保证卡组名称可读。
                    if (left case final left? when left > 0 && constraints.maxWidth >= textScaler.scale(280))
                      Padding(
                        padding: const EdgeInsetsDirectional.only(start: 8, end: 2),
                        child: Text(
                          s.studyLeft(left),
                          key: const ValueKey('study-left'),
                          maxLines: 1,
                          semanticsLabel: s.studyLeftLabel(left),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    const Icon(Icons.expand_more),
                  ],
                ),
              ),
            ),
            const SizedBox(width: ReadingLayout.gap),
            IconButton(
              key: const ValueKey('stats-starred-button'),
              style: ReadingLayout.buttonStyle,
              tooltip: s.learningStatsTitle,
              icon: Icon(Icons.insights_outlined, semanticLabel: s.learningStatsTitle),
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
                icon: Icon(Icons.more_vert, semanticLabel: s.navigationMenu),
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
        );
      },
    );
  }
}
