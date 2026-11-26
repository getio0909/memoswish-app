/// 从品牌母版生成的标记；使用当前主题的边框令深浅背景下的轮廓均可辨认。
library;

import 'package:flutter/material.dart';

class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 40}) : assert(size >= 8);

  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.24),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(1),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(size * 0.24 - 1),
          child: Image.asset(
            'assets/brand/icon.png',
            package: 'memoswish',
            width: size - 2,
            height: size - 2,
            excludeFromSemantics: true,
            filterQuality: FilterQuality.medium,
          ),
        ),
      ),
    ),
  );
}
