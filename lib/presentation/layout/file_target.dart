import 'package:flutter/material.dart';

import 'reading_layout.dart';

/// 选择文件的虚线区域，整块都可以点按。
class FileTarget extends StatelessWidget {
  const FileTarget({super.key, required this.label, required this.hint, required this.onTap});

  final String label;
  final String hint;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final radius = BorderRadius.circular(ReadingLayout.groupRadius);
    return Semantics(
      button: true,
      enabled: onTap != null,
      child: CustomPaint(
        foregroundPainter: _DashedBorder(color: scheme.outline, radius: ReadingLayout.groupRadius),
        child: Material(
          color: scheme.surfaceContainerLowest,
          borderRadius: radius,
          child: InkWell(
            borderRadius: radius,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
              child: Column(
                spacing: 8,
                children: [
                  Icon(Icons.upload_file, size: 32, color: scheme.onSurfaceVariant),
                  Text(label, textAlign: TextAlign.center, style: theme.textTheme.titleMedium),
                  Text(
                    hint,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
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

class _DashedBorder extends CustomPainter {
  const _DashedBorder({required this.color, required this.radius});

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final outline = Path()
      ..addRRect(RRect.fromRectAndRadius((Offset.zero & size).deflate(0.75), Radius.circular(radius)));
    for (final metric in outline.computeMetrics()) {
      for (var start = 0.0; start < metric.length; start += 11) {
        canvas.drawPath(metric.extractPath(start, start + 6), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorder old) => old.color != color || old.radius != radius;
}
