/// 双击爱心爆裂动效层。
library;

import 'package:flutter/material.dart';

import '../../accessibility/motion.dart';

import '../../theme.dart';

/// 爱心动效层控制句柄。
class HeartBurstController extends ChangeNotifier {
  final List<_Burst> _bursts = [];
  int _seq = 0;

  /// 在 [position]（局部坐标）处触发一次爱心爆裂。
  void burst(Offset position) {
    _bursts.add(_Burst(_seq++, position));
    notifyListeners();
  }

  void _remove(int id) {
    _bursts.removeWhere((b) => b.id == id);
    notifyListeners();
  }
}

class _Burst {
  _Burst(this.id, this.position);

  final int id;
  final Offset position;
}

/// 爱心动效层（叠在卡片上方，不拦截手势）。
class HeartBurstLayer extends StatelessWidget {
  /// 构造。
  const HeartBurstLayer({super.key, required this.controller});

  /// 控制句柄。
  final HeartBurstController controller;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ListenableBuilder(
        listenable: controller,
        builder: (context, _) => Stack(
          children: [
            for (final b in controller._bursts)
              Positioned(
                key: ValueKey('heart-${b.id}'),
                left: b.position.dx - 48,
                top: b.position.dy - 48,
                child: _HeartAnim(onDone: () => controller._remove(b.id)),
              ),
          ],
        ),
      ),
    );
  }
}

class _HeartAnim extends StatefulWidget {
  const _HeartAnim({required this.onDone});

  final VoidCallback onDone;

  @override
  State<_HeartAnim> createState() => _HeartAnimState();
}

class _HeartAnimState extends State<_HeartAnim> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 750))
    ..forward().whenComplete(() {
      if (mounted) {
        widget.onDone();
      }
    });

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = reduceMotionOf(context);
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) {
        final t = _c.value;
        if (reduceMotion) {
          return Opacity(opacity: (1 - t).clamp(0.0, 1.0), child: child);
        }
        // 先弹性放大，后上浮淡出
        final scale = t < 0.3 ? Curves.elasticOut.transform(t / 0.3) * 1.2 : 1.2 + (t - 0.3) * 0.4;
        final opacity = t < 0.6 ? 1.0 : (1 - (t - 0.6) / 0.4).clamp(0.0, 1.0);
        return Transform.translate(
          offset: Offset(0, -60 * t),
          child: Opacity(
            opacity: opacity,
            child: Transform.scale(scale: scale, child: child),
          ),
        );
      },
      child: const Icon(Icons.favorite, size: 96, color: BrandColors.accentRed),
    );
  }
}
