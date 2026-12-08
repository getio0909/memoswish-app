import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'appearance_controller.dart';

class CardTextSizeScope extends InheritedWidget {
  const CardTextSizeScope({super.key, required this.size, required super.child});

  final CardTextSize size;

  static CardTextSize of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<CardTextSizeScope>()?.size ?? CardTextSize.standard;

  @override
  bool updateShouldNotify(CardTextSizeScope oldWidget) => oldWidget.size != size;
}

/// 缩放范围只包含卡片内容和示例。
class CardContentScale extends StatelessWidget {
  const CardContentScale({super.key, required this.child});

  final Widget child;

  static TextScaler systemScalerOf(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    return scaler is _CardTextScaler ? scaler.system : scaler;
  }

  static TextScaler scalerOf(BuildContext context) {
    final size = CardTextSizeScope.of(context);
    final system = systemScalerOf(context);
    return size == CardTextSize.standard ? system : _CardTextScaler(system, size.multiplier);
  }

  @override
  Widget build(BuildContext context) {
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: scalerOf(context)),
      child: child,
    );
  }
}

class _CardTextScaler extends TextScaler {
  const _CardTextScaler(this.system, this.multiplier);

  final TextScaler system;
  final double multiplier;

  @override
  double scale(double fontSize) {
    final scaled = system.scale(fontSize);
    // 限制应用加成，同时尊重高于 200% 的平台字号及各字号的非线性曲线。
    return math.min(scaled * multiplier, math.max(fontSize * 2, scaled));
  }

  @override
  double get textScaleFactor => scale(14) / 14;

  @override
  bool operator ==(Object other) =>
      other is _CardTextScaler && other.system == system && other.multiplier == multiplier;

  @override
  int get hashCode => Object.hash(system, multiplier);
}
