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

/// 通知的性质，决定左侧图标；读屏只播报文字。
enum MessageTone { info, success, error }

extension MotionSnackBar on ScaffoldMessengerState {
  /// 所有短通知都从这里显示，外观由主题统一，可用手势划走。
  /// [above] 是底部要让开的高度，例如学习页的卡片按钮。
  /// 新的直接换掉旧的，不排队，看到的总是刚才那一步的结果。
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason> showMotionSnackBar(
    SnackBar snackBar, {
    MessageTone tone = MessageTone.info,
    double above = 0,
  }) => (this..clearSnackBars()).showSnackBar(
    SnackBar(
      key: snackBar.key,
      content: _MessageContent(tone: tone, child: snackBar.content),
      behavior: above == 0 ? snackBar.behavior : SnackBarBehavior.floating,
      margin: above == 0 ? null : EdgeInsets.fromLTRB(15, 5, 15, 10 + above),
      action: snackBar.action,
      duration: snackBar.duration,
      persist: snackBar.persist,
      onVisible: snackBar.onVisible,
    ),
    // 通知控制器会复用；显式恢复默认时长，避免设置切换后沿用零时长。
    snackBarAnimationStyle:
        motionStyleOf(context) ??
        const AnimationStyle(duration: Duration(milliseconds: 250), reverseDuration: Duration(milliseconds: 250)),
  );
}

class _MessageContent extends StatelessWidget {
  const _MessageContent({required this.tone, required this.child});

  final MessageTone tone;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final icon = switch (tone) {
      MessageTone.info => null,
      MessageTone.success => Icon(Icons.check_circle, size: 20, color: scheme.tertiary),
      MessageTone.error => Icon(Icons.error, size: 20, color: scheme.error),
    };
    return DefaultTextStyle.merge(
      style: TextStyle(color: scheme.onSurface),
      child: icon == null
          ? child
          : Row(
              spacing: 10,
              children: [
                ExcludeSemantics(child: icon),
                Expanded(child: child),
              ],
            ),
    );
  }
}
