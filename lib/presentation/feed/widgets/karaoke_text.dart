/// 卡拉 OK 逐字高亮字幕。
///
/// 订阅 TTS 位置流，用 [KaraokeTimeline] 二分定位当前词：
/// 当前词变为强调色并做微距放大弹跳，已读词为白色，未读词为半透明。
library;

import 'dart:async';

import 'package:flutter/material.dart';

import '../../../domain/entities/card.dart';
import '../../../engine/karaoke/karaoke_timeline.dart';
import '../../accessibility/motion.dart';

/// 卡拉 OK 字幕组件别名（兼容 [KaraokeSubtitle] 命名）。
typedef KaraokeSubtitle = KaraokeText;

/// 卡拉 OK 字幕组件。
class KaraokeText extends StatefulWidget {
  /// 构造；[positionStream] 为 null 时静态展示（非当前卡）。
  const KaraokeText({
    super.key,
    required this.track,
    required this.accent,
    this.positionStream,
    this.initialPosition = Duration.zero,
    this.fontSize = 22,
  });

  /// TTS 音轨（含逐词时间戳）。
  final TtsTrack track;

  /// 强调色。
  final Color accent;

  /// 播放位置流。
  final Stream<Duration>? positionStream;

  /// 初始位置。
  final Duration initialPosition;

  /// 字号。
  final double fontSize;

  @override
  State<KaraokeText> createState() => _KaraokeTextState();
}

class _KaraokeTextState extends State<KaraokeText> {
  late KaraokeTimeline _timeline;
  KaraokeFrame _frame = KaraokeFrame.initial;
  StreamSubscription<Duration>? _sub;

  @override
  void initState() {
    super.initState();
    _timeline = KaraokeTimeline(widget.track.words);
    _frame = widget.positionStream == null
        ? KaraokeFrame.initial
        : _timeline.frameAt(widget.initialPosition.inMilliseconds);
    _subscribe();
  }

  @override
  void didUpdateWidget(covariant KaraokeText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.track, widget.track)) {
      _timeline = KaraokeTimeline(widget.track.words);
      _frame = KaraokeFrame.initial;
    }
    if (oldWidget.positionStream != widget.positionStream) {
      _subscribe();
      if (widget.positionStream == null) {
        _frame = KaraokeFrame.initial;
      }
    }
  }

  void _subscribe() {
    _sub?.cancel();
    _sub = widget.positionStream?.listen(_onPosition);
  }

  void _onPosition(Duration position) {
    final next = _timeline.frameAt(position.inMilliseconds);
    // 只有词边界变化时才重建，避免 60fps 无谓刷新
    if (next.activeIndex != _frame.activeIndex || next.spokenUntil != _frame.spokenUntil) {
      setState(() => _frame = next);
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final words = widget.track.words;
    if (words.isEmpty) {
      return Semantics(
        label: widget.track.text,
        excludeSemantics: true,
        child: Text(
          widget.track.text,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: widget.fontSize, color: Theme.of(context).colorScheme.onSurface),
        ),
      );
    }
    return Semantics(
      label: widget.track.text,
      excludeSemantics: true,
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 8,
        runSpacing: 6,
        children: [
          for (var i = 0; i < words.length; i++)
            _KaraokeWord(
              key: ValueKey('karaoke-word-$i'),
              text: KaraokeTimeline.sliceText(widget.track.text, words[i]),
              active: i == _frame.activeIndex,
              spoken: i <= _frame.spokenUntil,
              accent: widget.accent,
              fontSize: widget.fontSize,
            ),
        ],
      ),
    );
  }
}

class _KaraokeWord extends StatelessWidget {
  const _KaraokeWord({
    super.key,
    required this.text,
    required this.active,
    required this.spoken,
    required this.accent,
    required this.fontSize,
  });

  final String text;
  final bool active;
  final bool spoken;
  final Color accent;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final color = active
        ? accent
        : (spoken ? Theme.of(context).colorScheme.onSurface : Theme.of(context).colorScheme.onSurfaceVariant);
    final disableAnimations = reduceMotionOf(context);
    return AnimatedScale(
      scale: (active && !disableAnimations) ? 1.22 : 1.0,
      duration: disableAnimations ? Duration.zero : const Duration(milliseconds: 180),
      // 弹性曲线制造“微距放大弹跳”的多巴胺反馈
      curve: active ? Curves.elasticOut : Curves.easeOut,
      child: AnimatedDefaultTextStyle(
        duration: disableAnimations ? Duration.zero : const Duration(milliseconds: 120),
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: active ? FontWeight.w800 : FontWeight.w600,
          color: color,
          shadows: active ? [Shadow(color: accent.withValues(alpha: 0.6), blurRadius: 12)] : const [],
        ),
        child: Text(text),
      ),
    );
  }
}
