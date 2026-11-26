import 'package:flutter/material.dart';

/// Android 移除动画与 iOS 减少动态效果是不同平台标志，交互时同时核验。
bool reduceMotionOf(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context) || View.of(context).platformDispatcher.accessibilityFeatures.reduceMotion;
