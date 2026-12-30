import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart' as crypto;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:markdown/markdown.dart' as md;

import '../../core/logging.dart';
import '../../domain/domain.dart';
import '../accessibility/motion.dart';
import '../community/community_providers.dart';
import '../feed/widgets/rendering_budget.dart';
import '../l10n/localization.dart';
import '../layout/reading_layout.dart';
import '../privacy/privacy_screen.dart';
import '../providers.dart';
import 'recorded_pronunciation.dart';
import 'server_pronunciation.dart';

bool get supportsPronunciation => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

String publicPronunciationPath(String id, int version, int index) =>
    '/v1/community/decks/${Uri.encodeComponent(id)}/versions/$version/cards/$index/pronunciation';

typedef WithStudyAudio = Future<void> Function(Future<void> Function() speak);

final class PronunciationText {
  const PronunciationText._(this.text, this.lang, this.audio, this.blockDigest);

  final String text;
  final String lang;
  final AssetRef? audio;
  final String blockDigest;

  static final _tag = RegExp(r'^[a-zA-Z]{1,8}(?:-[a-zA-Z0-9]{1,8})*$');
  static const _unknown = {'und', 'mul', 'zxx', 'mis', 'x'};

  static PronunciationText? of(String text, String? lang, {bool markdown = false, AssetRef? audio}) {
    if (lang == null ||
        lang.length > 64 ||
        !_tag.hasMatch(lang) ||
        _unknown.contains(lang.split('-').first.toLowerCase())) {
      return null;
    }
    var spoken = text.trim();
    if (markdown && RenderingBudget.markdown(spoken)) {
      spoken = md.Document(
        encodeHtml: false,
        extensionSet: md.ExtensionSet.gitHubFlavored,
      ).parseInline(spoken).map((node) => node.textContent).join().trim();
    }
    if (spoken.isEmpty) return null;
    final digest = crypto.sha256.convert(utf8.encode('$lang\u0000$text')).toString();
    return PronunciationText._(spoken, lang, audio, digest);
  }

  /// 换成别的念法；录音和服务端发音仍按原文查找。
  PronunciationText saying(String text, String lang) => PronunciationText._(text, lang, audio, blockDigest);

  static PronunciationText? block(ContentBlock block, {bool markdown = true}) => switch (block) {
    TextBlock(:final text, :final lang) ||
    QuoteBlock(:final text, :final lang) => of(text, lang, markdown: markdown, audio: block.assetRef),
    _ => null,
  };

  static PronunciationText? firstExample(CardFace face) {
    for (final block in face.blocks) {
      final example = PronunciationText.block(block);
      if (example != null) return example;
    }
    return null;
  }
}

/// 一次请求关联当前卡面。切换卡面、视口所有权或路由时撤销待播及正在播放的请求。
class PronunciationScope extends ConsumerStatefulWidget {
  const PronunciationScope({
    super.key,
    required this.child,
    this.active = true,
    this.back = false,
    this.visit,
    this.front,
    this.example,
    this.canInteract,
    this.studyAudio,
    this.serverPath,
  });

  final Widget child;
  final bool active;
  final bool back;
  final int? visit;
  final PronunciationText? front;
  final PronunciationText? example;
  final bool Function()? canInteract;
  final WithStudyAudio? studyAudio;
  final String? serverPath;

  /// 在外层的范围里读一段文字，读完才返回。放不出来时返回原因，由页面自己说明；正常或被打断时返回 null。
  /// [pace] 乘在设置的语速上，录音也按它放慢，[serverPath] 是这张卡片的服务端发音地址。
  static Future<String?> say(
    BuildContext context,
    PronunciationText value, {
    double pace = 1,
    String? serverPath,
  }) async {
    final scope = context.findAncestorStateOfType<_PronunciationScopeState>();
    if (scope == null || !_offered) return 'unavailable';
    return scope._speak(value, pace: pace, quiet: true, serverPath: serverPath);
  }

  static bool get _offered => supportsPronunciation || (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS);

  static void silence(BuildContext context) => context.findAncestorStateOfType<_PronunciationScopeState>()?._stop();

  @override
  ConsumerState<PronunciationScope> createState() => _PronunciationScopeState();
}

class _PronunciationScopeState extends ConsumerState<PronunciationScope> {
  static const _log = Logger('pronunciation');
  static const _channel = MethodChannel('com.memoswish.app/community-speech');
  static int _nextRequest = 0;
  late final AppLifecycleListener _lifecycle;
  String? _id;
  bool _automatic = false;
  Completer<void>? _cancelled;
  bool _ttsActive = false;
  bool _enabled = false;
  bool _autoEnabled = false;
  int? _seenVisit;
  int _faceGeneration = 0;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) {
        if (state != AppLifecycleState.resumed) _stop();
      },
    );
  }

  @override
  void didUpdateWidget(PronunciationScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.back != oldWidget.back || widget.serverPath != oldWidget.serverPath) _stop();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _stop();
    super.dispose();
  }

  bool get _foreground => switch (WidgetsBinding.instance.lifecycleState) {
    null || AppLifecycleState.resumed => true,
    _ => false,
  };

  bool _canSpeak(bool automatic) =>
      mounted &&
      _enabled &&
      _foreground &&
      ModalRoute.of(context)?.isCurrent != false &&
      (widget.canInteract?.call() ?? true) &&
      (!automatic || _autoEnabled);

  void _stop() {
    _faceGeneration++;
    final id = _id;
    _id = null;
    final cancelled = _cancelled;
    _cancelled = null;
    if (cancelled != null && !cancelled.isCompleted) cancelled.complete();
    if (id != null && _ttsActive) {
      unawaited(_channel.invokeMethod<void>('stop', {'id': id}).catchError((Object _) {}));
    }
    _ttsActive = false;
  }

  Future<String?> _speak(
    PronunciationText value, {
    bool automatic = false,
    double pace = 1,
    bool quiet = false,
    String? serverPath,
  }) async {
    if (!_canSpeak(automatic)) return null;
    _stop();
    final id = '${++_nextRequest}';
    final rate = (ref.read(settingsProvider).speechRate * pace).clamp(0.5, 2.0);
    String? failure;
    void fail(String code, {bool offerConsent = false}) {
      failure = code;
      if (!quiet) _error(code, value.lang, offerConsent: offerConsent);
    }

    _id = id;
    _automatic = automatic;
    final cancelled = _cancelled = Completer<void>();
    final recording = value.audio;
    final player = ref.read(recordedPronunciationProvider);
    await player.stop();
    if (_id != id || !_canSpeak(automatic)) return null;
    Future<void> play() async {
      if (_id != id || !_canSpeak(automatic)) return;
      if (recording != null) {
        try {
          final guest = ref.read(sessionProvider) == null;
          final assets = ref.read(guest ? guestAssetRepositoryProvider : assetRepositoryProvider);
          await player.play(
            recording,
            assets,
            cancelled,
            managedFocus: widget.studyAudio != null,
            automatic: automatic,
            pace: pace,
          );
          return;
        } catch (error, stack) {
          _log.warning('Recorded pronunciation failed', error, stack);
          if (_id != id || cancelled.isCompleted || !_canSpeak(automatic)) return;
        }
      }
      var nativeFailure = 'unavailable';
      try {
        _ttsActive = true;
        await _channel.invokeMethod<void>('speak', {
          'id': id,
          'text': value.text,
          'language': value.lang,
          'rate': rate,
          'automatic': automatic,
          'managedFocus': widget.studyAudio != null,
        });
        return;
      } on PlatformException catch (error) {
        nativeFailure = error.code;
      } on MissingPluginException {
        nativeFailure = 'unavailable';
      } finally {
        if (_id == id) _ttsActive = false;
      }
      bool superseded() => _id != id || cancelled.isCompleted || !_canSpeak(automatic);
      if (superseded()) return;
      var offerConsent = false;
      if (serverPath ?? widget.serverPath case final prefix?) {
        final result = await ref.read(serverPronunciationProvider)('$prefix/${value.blockDigest}', superseded);
        if (superseded()) return;
        if (result.quiet) {
          // 不再弹提示，但要让页面知道没有放出来。
          failure = nativeFailure;
          return;
        }
        offerConsent = result.offerConsent;
        if (result.asset case final asset?) {
          await player.play(
            asset,
            result.repository!,
            cancelled,
            managedFocus: widget.studyAudio != null,
            automatic: automatic,
            pace: pace,
          );
          return;
        }
      }
      if (!automatic && !superseded()) fail(nativeFailure, offerConsent: offerConsent);
    }

    try {
      final studyAudio = widget.studyAudio;
      if (studyAudio == null) {
        await play();
      } else {
        await studyAudio(play);
      }
    } catch (error, stack) {
      _log.warning('Pronunciation playback failed', error, stack);
      if (!automatic && _id == id && _canSpeak(automatic)) fail('unavailable');
    } finally {
      if (_id == id) {
        _id = null;
        _cancelled = null;
        _ttsActive = false;
      }
    }
    return failure;
  }

  void _error(String code, String lang, {bool offerConsent = false}) {
    final s = stringsOf(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.hideCurrentSnackBar();
    final canInstall = code == 'missingVoice' && supportsPronunciation;
    messenger?.showMotionSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(switch (code) {
          'noService' => s.pronunciationNoService,
          'missingVoice' => s.pronunciationMissingVoice(lang),
          _ => s.pronunciationUnavailable,
        }),
        action: offerConsent
            ? SnackBarAction(
                label: s.pronunciationEnableServer,
                onPressed: () =>
                    Navigator.of(context).push(motionPageRoute<void>(context, builder: (_) => const PrivacyScreen())),
              )
            : canInstall
            ? SnackBarAction(
                label: s.pronunciationSettings,
                onPressed: () async {
                  try {
                    await _channel.invokeMethod<void>('settings');
                  } on PlatformException {
                    if (mounted) _error('unavailable', lang);
                  } on MissingPluginException {
                    if (mounted) _error('unavailable', lang);
                  }
                },
              )
            : null,
      ),
      tone: MessageTone.error,
    );
  }

  bool _wasBack = false;

  @override
  Widget build(BuildContext context) {
    final android = supportsPronunciation;
    if (!PronunciationScope._offered) return widget.child;
    final settings = ref.watch(settingsProvider);
    ref.listen(sessionProvider, (_, _) => _stop());
    final routeVisible = ModalRoute.isCurrentOf(context) != false;
    _enabled = widget.active && routeVisible && !settings.muted;
    _autoEnabled = android && settings.listenMode && !MediaQuery.accessibleNavigationOf(context);
    if (!_enabled || (_automatic && !_autoEnabled && _id != null)) _stop();
    final visit = widget.visit;
    final arrival = visit != null && visit != _seenVisit;
    if (arrival) _seenVisit = visit;
    final flipped = widget.back && !_wasBack;
    _wasBack = widget.back;
    final target = visit == null
        ? null
        : flipped && !arrival
        ? widget.example
        : arrival && !widget.back
        ? widget.front
        : null;
    if (target != null && _canSpeak(true)) {
      final generation = _faceGeneration;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (generation == _faceGeneration) unawaited(_speak(target, automatic: true));
      });
    }
    return _PronunciationAction(onSpeak: _enabled ? _speak : null, child: widget.child);
  }
}

class _PronunciationAction extends InheritedWidget {
  const _PronunciationAction({required this.onSpeak, required super.child});
  final Future<void> Function(PronunciationText)? onSpeak;

  @override
  bool updateShouldNotify(_PronunciationAction oldWidget) => oldWidget.onSpeak != onSpeak;
}

/// 朗读按钮与所属文字同排，单独占用 48 dp 的点击区。
class PronunciationRow extends StatelessWidget {
  const PronunciationRow({super.key, required this.value, this.textInset = 0, required this.child});

  /// 喇叭图标在按钮里四周留白；按钮往右多占这么多，图标才和文字右边对齐。
  static const iconBleed = 15.0;

  final PronunciationText? value;

  /// 没有喇叭时文字右边补上的留白；外层留白已减去 [iconBleed] 时使用。
  final double textInset;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final speech = value;
    final action = speech == null ? null : context.dependOnInheritedWidgetOfExactType<_PronunciationAction>();
    if (speech == null || action == null) {
      return textInset == 0
          ? child
          : Padding(
              padding: EdgeInsetsDirectional.only(end: textInset),
              child: child,
            );
    }
    final speak = action.onSpeak;
    final label = speech.text.characters.take(80).join();
    return Row(
      spacing: ReadingLayout.gap,
      children: [
        Expanded(child: child),
        IconButton(
          tooltip: stringsOf(context).pronunciationSpeak(label),
          constraints: const BoxConstraints.tightFor(
            width: ReadingLayout.touchTarget,
            height: ReadingLayout.touchTarget,
          ),
          style: ReadingLayout.buttonStyle,
          onPressed: speak == null ? null : () => unawaited(speak(speech)),
          icon: const Icon(Icons.volume_up_outlined),
        ),
      ],
    );
  }
}
