import 'package:flutter/material.dart';

import '../../l10n/localization.dart';
import '../../layout/paper.dart';
import '../../layout/reading_layout.dart';

/// 松手后会发生什么：[armed] 表示已经滑过换页所需的距离。
typedef SwipeIntent = ({int direction, bool armed});

/// 拖动时跟着卡片边缘移动的提示，读屏用户使用按钮翻页，不播报这个过程。
class SwipeHint extends StatelessWidget {
  const SwipeHint({super.key, required this.intent});

  final SwipeIntent intent;

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final scheme = Theme.of(context).colorScheme;
    final forward = intent.direction > 0;
    final foreground = intent.armed ? scheme.onInverseSurface : scheme.onSurface;
    final label = switch ((forward, intent.armed)) {
      (true, true) => s.swipeReleaseNext,
      (true, false) => s.nextCard,
      (false, true) => s.swipeReleasePrevious,
      (false, false) => s.previousCard,
    };
    return IgnorePointer(
      child: ExcludeSemantics(
        child: Container(
          key: ValueKey('swipe-hint-${intent.armed ? 'armed' : 'pending'}'),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            // 达到距离后反色，红色只留给可以点的按钮。
            color: intent.armed ? scheme.inverseSurface : Paper.card(context),
            borderRadius: BorderRadius.circular(ReadingLayout.fieldRadius),
            border: Border.fromBorderSide(Paper.edgeSide(context)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              Icon(forward ? Icons.arrow_upward : Icons.arrow_downward, size: 18, color: foreground),
              Flexible(
                // 窄屏大字号时缩小而不截断，结果必须能读完整。
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(fontSize: 14, height: 1.25, fontWeight: FontWeight.w700, color: foreground),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
