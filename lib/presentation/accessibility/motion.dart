import 'package:flutter/material.dart';

/// Android 移除动画与 iOS 减少动态效果是不同平台标志，交互时同时核验。
bool reduceMotionOf(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context) || View.of(context).platformDispatcher.accessibilityFeatures.reduceMotion;

AnimationStyle? motionStyleOf(BuildContext context) => reduceMotionOf(context) ? AnimationStyle.noAnimation : null;

/// 弹出页面时立即交还底层路由的焦点与交互。
MaterialPageRoute<T> motionPageRoute<T>(BuildContext context, {required WidgetBuilder builder}) =>
    _MotionPageRoute<T>(builder: builder, reduceMotion: reduceMotionOf(context));

class _MotionPageRoute<T> extends MaterialPageRoute<T> {
  _MotionPageRoute({required super.builder, required this.reduceMotion});

  final bool reduceMotion;

  @override
  Duration get transitionDuration => reduceMotion ? Duration.zero : super.transitionDuration;

  @override
  Duration get reverseTransitionDuration => reduceMotion ? Duration.zero : super.reverseTransitionDuration;
}

extension MotionSnackBar on ScaffoldMessengerState {
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason> showMotionSnackBar(SnackBar snackBar) => showSnackBar(
    snackBar,
    // 通知控制器会复用；显式恢复默认时长，避免设置切换后沿用零时长。
    snackBarAnimationStyle:
        motionStyleOf(context) ??
        const AnimationStyle(duration: Duration(milliseconds: 250), reverseDuration: Duration(milliseconds: 250)),
  );
}
