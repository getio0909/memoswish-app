/// 紧凑刷卡、显式操作与完整阅读入口。
library;

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/domain.dart';
import '../../accessibility/motion.dart';
import '../../accessibility/study_actions.dart';
import '../../appearance/appearance_background.dart';
import '../../appearance/card_content_scale.dart';
import '../../audio/pronunciation.dart';
import '../../l10n/localization.dart';
import '../../layout/reading_layout.dart';
import '../../providers.dart';
import '../../theme.dart';
import '../reader_screen.dart';
import 'card_action_bar.dart';
import 'card_face_title.dart';
import 'card_metadata.dart';
import 'code_block.dart';
import 'command_examples.dart';
import 'flip_card.dart';
import 'heart_burst.dart';
import 'karaoke_text.dart';
import 'undo_answer_button.dart';

enum _CardScroll { front, back, actions }

TextStyle _studyContextTitleStyle(bool command) =>
    TextStyle(fontFamily: command ? 'monospace' : null, fontSize: 20, height: 1.2, fontWeight: FontWeight.w700);

double _studyHeaderHeight(
  BuildContext context,
  TextScaler titleScaler, {
  required bool large,
  required int titleLines,
}) {
  if (!large) return 56;
  final scale = MediaQuery.textScalerOf(context);
  final titleSize = math.max(scale.scale(20), titleScaler.scale(20));
  return 16 + titleSize * 1.2 * titleLines + scale.scale(12) * 4 / 3;
}

typedef _BackProgress = ({int current, int total, bool atEnd, bool scrolled});

/// 保留已加载卡片的阅读状态，卡片出窗后由信息流释放。
class CardReadingState {
  bool _showBack = false;
  final _offsets = <_CardScroll, double>{};
  ScrollPosition? _frontPosition;
  bool _frontOffsetCaptured = false;

  bool get showBack => _showBack;

  void _saveOffset(_CardScroll section, ScrollPosition position) {
    _offsets[section] = position.pixels.clamp(position.minScrollExtent, position.maxScrollExtent);
  }

  void _captureFrontOffset() {
    final position = _frontPosition;
    if (_frontOffsetCaptured || position == null || !position.hasContentDimensions) return;
    _saveOffset(_CardScroll.front, position);
    _frontOffsetCaptured = true;
  }

  void restoreFrontOffsetAfterLayout() {
    if (!_frontOffsetCaptured || _showBack) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_frontOffsetCaptured || _showBack) return;
      _frontOffsetCaptured = false;
      final position = _frontPosition;
      if (position == null || !position.hasContentDimensions) return;
      // 正面重新挂载时也可能被临时视口截短，等顶栏布局完成后恢复。
      final offset = _offsets[_CardScroll.front]!.clamp(position.minScrollExtent, position.maxScrollExtent);
      if (position.pixels != offset) position.jumpTo(offset);
    });
  }
}

class _CardScrollController extends ScrollController {
  _CardScrollController(this.reading, this.section)
    : super(
        keepScrollOffset: false,
        onAttach: section == _CardScroll.front ? (position) => reading._frontPosition = position : null,
        onDetach: (position) {
          if (section == _CardScroll.front) {
            if (identical(reading._frontPosition, position)) reading._frontPosition = null;
            if (reading._frontOffsetCaptured) return;
          }
          if (position.hasContentDimensions) {
            reading._saveOffset(section, position);
          }
        },
      );

  final CardReadingState reading;
  final _CardScroll section;

  @override
  double get initialScrollOffset => reading._offsets[section] ?? 0;
}

/// 所有操作使用宿主捕获的卡片与世代回调。
class LearnCardView extends ConsumerStatefulWidget {
  const LearnCardView({
    super.key,
    required this.item,
    required this.isActive,
    required this.isFavorite,
    required this.muted,
    required this.buffering,
    required this.onDoubleTap,
    required this.onFlip,
    required this.onLongPress,
    this.explanationLabel,
    this.onCheckSentence,
    this.onRecallFailed,
    this.onUndoAnswer,
    required this.onToggleMute,
    required this.onReplay,
    this.onReaderOpened,
    this.studySession,
    this.onPrevious,
    this.onNext,
    this.hasNextPage,
    this.onHide,
    this.onEdit,
    this.canInteract,
    this.positionStream,
    this.compact = false,
    this.previewHeader,
    this.previewFooter,
    this.previewPrimary,
    this.favoriteLabel,
    this.previewActions,
    this.onReportCard,
    this.onPreviewDeck,
    this.readingState,
    this.studyHeader,
    this.studyNotices,
    this.backActions = const [],
    this.onToggleTopBar,
    this.topBarShown = false,
    this.pronunciationActive,
    this.publicPronunciationSource,
    this.pronunciationVisit,
    this.studyAudio,
  });
  final FeedItem item;
  final CardReadingState? readingState;
  final Widget? studyHeader;
  final Widget? studyNotices;
  final List<(String, IconData, VoidCallback?)> backActions;
  final VoidCallback? onToggleTopBar;
  final bool topBarShown;
  final bool? pronunciationActive;
  final int? pronunciationVisit;
  final String? publicPronunciationSource;
  final WithStudyAudio? studyAudio;
  final Widget? previewHeader;
  final Widget? previewFooter;
  final PreviewPrimaryAction? previewPrimary;
  final String? favoriteLabel;
  final List<(String, IconData, VoidCallback?)>? previewActions;
  final VoidCallback? onPreviewDeck;
  final bool compact;
  final VoidCallback Function()? onReaderOpened;
  final Session? studySession;
  final bool isActive;
  final bool isFavorite;
  final bool muted;
  final bool buffering;
  final Stream<Duration>? positionStream;
  final VoidCallback onDoubleTap;
  final ValueChanged<bool> onFlip;
  final VoidCallback? onLongPress;
  final String? explanationLabel;
  final VoidCallback? onCheckSentence;

  /// 标记或撤销「没记住」；返回 false 表示这次浏览已经结束，未作记录。
  final bool Function(bool failed)? onRecallFailed;

  /// 撤回上一张的答案；答案已经上传或没有可撤回的内容时为空。
  final VoidCallback? onUndoAnswer;
  final VoidCallback onToggleMute;
  final VoidCallback onReplay;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
  final bool? hasNextPage;
  final VoidCallback? onHide;

  /// 从学习里直接修改这张卡片。
  final VoidCallback? onEdit;
  final VoidCallback? onReportCard;
  final bool Function()? canInteract;

  @override
  ConsumerState<LearnCardView> createState() => _LearnCardViewState();
}

class _LearnCardViewState extends ConsumerState<LearnCardView> {
  final HeartBurstController _hearts = HeartBurstController();
  final _scrollControllers = <_CardScroll, ScrollController>{};
  final _backProgress = ValueNotifier<_BackProgress>((current: 0, total: 0, atEnd: false, scrolled: false));
  bool _showBack = false;
  bool _recallFailed = false;
  Offset _lastDoubleTap = Offset.zero;

  bool get _isBack => widget.readingState?._showBack ?? _showBack;

  ScrollController? _scrollController(_CardScroll section) {
    final reading = widget.readingState;
    if (reading == null) return null;
    return _scrollControllers.putIfAbsent(section, () => _CardScrollController(reading, section));
  }

  @override
  void didUpdateWidget(covariant LearnCardView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isActive && !widget.isActive) {
      _showBack = false;
      _recallFailed = false;
    }
  }

  @override
  void dispose() {
    _hearts.dispose();
    _backProgress.dispose();
    for (final controller in _scrollControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  bool get _available => mounted && widget.isActive && (widget.canInteract?.call() ?? true);

  void _toggleFlip() {
    if (!_available) return;
    HapticFeedback.selectionClick();
    final toBack = !_isBack;
    setState(() {
      final reading = widget.readingState;
      if (reading == null) {
        _showBack = toBack;
      } else {
        // 顶栏收起前记录正面的读位，避免卸载时写入临时视口限制后的偏移。
        if (toBack && widget.onToggleTopBar != null && !reduceMotionOf(context)) reading._captureFrontOffset();
        reading._showBack = toBack;
      }
    });
    if (!toBack && widget.onToggleTopBar == null) widget.readingState?.restoreFrontOffsetAfterLayout();
    widget.onFlip(toBack);
  }

  void _favorite({Offset? position}) {
    if (!_available) return;
    if (widget.onPreviewDeck == null && !reduceMotionOf(context)) {
      final box = context.findRenderObject() as RenderBox?;
      _hearts.burst(position ?? box?.size.center(Offset.zero) ?? Offset.zero);
    }
    widget.onDoubleTap();
  }

  void _toggleRecallFailed() {
    if (!_available) return;
    final failed = !_recallFailed;
    if (widget.onRecallFailed?.call(failed) ?? false) setState(() => _recallFailed = failed);
  }

  void _invoke(VoidCallback? callback) {
    if (_available) callback?.call();
  }

  void _read() {
    if (!_available || ModalRoute.of(context)?.isCurrent == false) return;
    final card = widget.item.card;
    final closeReader = widget.onReaderOpened?.call();
    Navigator.of(context)
        .push<void>(
          motionPageRoute(
            context,
            builder: (_) => ReaderScreen(card: card, studySession: widget.studySession),
          ),
        )
        .whenComplete(() => closeReader?.call());
  }

  @override
  Widget build(BuildContext context) {
    final card = widget.item.card;
    final s = stringsOf(context);
    final scheme = Theme.of(context).colorScheme;
    final custom = BackgroundSelection.customOf(context);
    final rawBackground = parseHexColor(card.visual.background, BrandColors.defaultCardBackground).withValues(alpha: 1);
    // 未指定颜色的卡片用纯净的卡片底色，不混入默认值带来的灰调。
    final cardColor = rawBackground == BrandColors.defaultCardBackground
        ? scheme.surfaceContainerLowest
        : Color.alphaBlend(scheme.surfaceContainerLowest.withValues(alpha: 0.96), rawBackground);
    final accent = readableAccent(parseHexColor(card.visual.accent, scheme.primary), scheme.surface);
    String? path;
    if (card.visual.image != null) {
      try {
        path = ref.watch(assetRepositoryProvider).cachedPath(card.visual.image!.sha256);
      } catch (_) {
        path = null;
      }
    }
    final image = path == null ? null : File(path);
    final callbacks = <StudyAction, VoidCallback?>{
      StudyAction.previous: widget.onPrevious == null ? null : () => _invoke(widget.onPrevious),
      StudyAction.next: widget.onNext == null ? null : () => _invoke(widget.onNext),
      StudyAction.flip: _toggleFlip,
      StudyAction.favorite: _favorite,
      StudyAction.explanation: widget.onLongPress == null ? null : () => _invoke(widget.onLongPress),
      StudyAction.hide: widget.onHide == null ? null : () => _invoke(widget.onHide),
      StudyAction.reader: widget.onPreviewDeck ?? _read,
    };
    final capturedGuard = widget.canInteract;
    final slot = widget.item.slot;
    final command = commandTitle(card);
    final frontSpeech = PronunciationText.of(
      card.front.title,
      card.front.titleLang,
      audio: card.front.titlePronunciationAudio,
    );
    final isPreview = widget.onPreviewDeck != null;
    final studyPreview = widget.previewPrimary != null;
    final guestPreview = isPreview && !studyPreview;
    final docked = !guestPreview && !widget.compact;
    final immersiveBack = _isBack && !guestPreview;
    final canAdvance = widget.hasNextPage ?? (widget.onNext != null);
    final buffering = widget.buffering && widget.isActive;
    final credit = CardCommunityCredit(
      card: card,
      onOpened: widget.onReaderOpened,
      compact: widget.compact && !studyPreview,
      alignBottom: docked,
    );
    Widget actions({bool scrolled = false}) => CardActionBar(
      scrollController: docked ? null : _scrollController(_CardScroll.actions),
      compact: widget.compact,
      docked: docked,
      scrolled: scrolled,
      credit: widget.compact && !studyPreview ? credit : null,
      previewPrimary: widget.previewPrimary,
      callbacks: callbacks,
      isFavorite: widget.isFavorite,
      favoriteLabel: widget.favoriteLabel,
      secondaryActions: widget.previewActions,
      explanationLabel: widget.explanationLabel,
      onCheckSentence: widget.onCheckSentence == null ? null : () => _invoke(widget.onCheckSentence),
      recall: _isBack && widget.onRecallFailed != null ? (failed: _recallFailed, onPressed: _toggleRecallFailed) : null,
      studyActions: [
        if (_isBack) ...widget.backActions,
        if (_isBack && widget.onToggleTopBar != null)
          (
            widget.topBarShown ? s.hideStudyTopBar : s.showStudyTopBar,
            widget.topBarShown ? Icons.expand_less : Icons.expand_more,
            () => _invoke(widget.onToggleTopBar),
          ),
      ],
      onEditCard: widget.onEdit == null ? null : () => _invoke(widget.onEdit),
      onReportCard: widget.onReportCard == null ? null : () => _invoke(widget.onReportCard),
      muted: widget.muted,
      onMute: () => _invoke(widget.onToggleMute),
      onReplay: card.tts == null ? null : () => _invoke(widget.onReplay),
      canInteract: () =>
          mounted &&
          widget.isActive &&
          widget.item.slot == slot &&
          widget.item.card.id == card.id &&
          (capturedGuard?.call() ?? true),
    );
    final cardImage = custom || immersiveBack || image == null
        ? null
        : Positioned.fill(
            child: ExcludeSemantics(
              child: Opacity(
                opacity: 0.03,
                child: Image.file(
                  image,
                  key: ValueKey('card-bg-image-${card.visual.image!.sha256}'),
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            ),
          );
    final view = ExcludeSemantics(
      excluding: !widget.isActive,
      child: ExcludeFocus(
        excluding: !widget.isActive,
        child: IgnorePointer(
          ignoring: !widget.isActive,
          child: StudyActionScope(
            callbacks: callbacks,
            enabled: widget.isActive,
            child: Container(
              key: guestPreview ? null : const ValueKey('study-card-surface'),
              // 页面与安全区同色，正面题目放在页面上的一张卡片里。
              decoration: BoxDecoration(color: custom || immersiveBack ? null : (docked ? scheme.surface : cardColor)),
              child: Stack(
                children: [
                  if (!docked) ?cardImage,
                  SafeArea(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        Widget gesture(Widget child) => GestureDetector(
                          key: ValueKey(('card-gesture', widget.key)),
                          excludeFromSemantics: true,
                          behavior: HitTestBehavior.opaque,
                          onTap: _toggleFlip,
                          onDoubleTapDown: (details) {
                            final box = context.findRenderObject() as RenderBox?;
                            _lastDoubleTap = box?.globalToLocal(details.globalPosition) ?? details.localPosition;
                          },
                          onDoubleTap: () => _favorite(position: _lastDoubleTap),
                          onLongPress: widget.onLongPress == null ? null : () => _invoke(widget.onLongPress),
                          child: child,
                        );
                        // 横屏大字号时让署名随正面一起滚动，给题面留出首屏高度。
                        final compactLargeText = widget.compact && CardActionBar.stacksLabels(context);
                        final scrollCredit = studyPreview && compactLargeText;
                        final front = _FaceView(
                          scrollController: _scrollController(_CardScroll.front),
                          item: widget.item,
                          previewHeader: widget.previewHeader,
                          studyFront: !guestPreview,
                          raisedPrompt: studyPreview && docked,
                          shortPromptMaxSize: compactLargeText ? 48 : 64,
                          footer: scrollCredit ? credit : null,
                          accent: accent,
                          command: command,
                          positionStream: widget.isActive ? widget.positionStream : null,
                        );
                        final titleScaler = CardContentScale.scalerOf(context);
                        final largeHeader =
                            docked && (CardActionBar.stacksLabels(context) || titleScaler.scale(20) > 26);
                        final contextTitle = command ?? card.front.title;
                        final titleWidth = constraints.maxWidth - 32 - (frontSpeech == null ? 0 : 56);
                        final titleStyle = _studyContextTitleStyle(command != null);
                        final titleIsLong =
                            docked &&
                            (contextTitle.contains('\n') ||
                                ReadingLayout.textWidth(context, contextTitle, titleStyle, scaler: titleScaler) >
                                    titleWidth);
                        final twoLineHeight = _studyHeaderHeight(context, titleScaler, large: true, titleLines: 2);
                        final spaceForTwoLines =
                            constraints.maxHeight - twoLineHeight - CardActionBar.dockHeight(context) >=
                            constraints.maxHeight * .55;
                        final titleLines = largeHeader && titleIsLong && spaceForTwoLines ? 2 : 1;
                        final headerHeight = _studyHeaderHeight(
                          context,
                          titleScaler,
                          large: largeHeader,
                          titleLines: titleLines,
                        );
                        final repeatFullTitle =
                            titleIsLong &&
                            (titleLines == 1 ||
                                !ReadingLayout.fitsPrompt(context, contextTitle, titleStyle, titleWidth, titleScaler));
                        final back = guestPreview
                            ? _FaceView(
                                item: widget.item,
                                accent: accent,
                                back: true,
                                previewHeader: widget.previewHeader,
                                scrollController: _scrollController(_CardScroll.back),
                              )
                            : _StudyBack(
                                card: card,
                                command: command,
                                accent: accent,
                                canAdvance: canAdvance,
                                frontSpeech: frontSpeech,
                                progress: _backProgress,
                                docked: docked,
                                readingGesture: docked ? gesture : null,
                                headerHeight: headerHeight,
                                floatingHeader: largeHeader,
                                titleLines: titleLines,
                                repeatFullTitle: repeatFullTitle,
                                credit: docked || studyPreview ? credit : null,
                                scrollController: _scrollController(_CardScroll.back),
                              );
                        final frontCredit = Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                          child: Align(alignment: AlignmentDirectional.centerStart, child: credit),
                        );
                        final undo = widget.isActive ? widget.onUndoAnswer : null;
                        Widget withUndo(Widget child) => undo == null
                            ? child
                            : Stack(
                                children: [
                                  Positioned.fill(child: child),
                                  Positioned(
                                    left: 16,
                                    right: 16,
                                    bottom: 12,
                                    child: Center(child: UndoAnswerButton(onPressed: () => _invoke(undo))),
                                  ),
                                ],
                              );
                        final frontContent = docked
                            ? Column(
                                key: const ValueKey('study-content-zone'),
                                children: [
                                  ?widget.studyNotices,
                                  Expanded(
                                    child: Container(
                                      key: const ValueKey('study-front-card'),
                                      margin: const EdgeInsets.fromLTRB(12, 0, 12, 4),
                                      clipBehavior: Clip.antiAlias,
                                      decoration: BoxDecoration(
                                        color: custom ? null : cardColor,
                                        borderRadius: BorderRadius.circular(ReadingLayout.studyRadius),
                                        border: Border.all(color: scheme.outlineVariant),
                                      ),
                                      child: Stack(
                                        children: [
                                          ?cardImage,
                                          Column(
                                            children: [
                                              Expanded(
                                                child: gesture(
                                                  Padding(
                                                    padding: const EdgeInsets.symmetric(
                                                      horizontal: ReadingLayout.faceInset,
                                                    ),
                                                    child: front,
                                                  ),
                                                ),
                                              ),
                                              if (buffering) Text(s.buffering),
                                              frontCredit,
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              )
                            : front;
                        final face = ClipRect(
                          child: Padding(
                            padding: EdgeInsets.symmetric(horizontal: docked ? 0 : ReadingLayout.faceInset),
                            child: FlipCard(
                              showBack: _isBack,
                              front: docked
                                  ? Column(
                                      children: [
                                        // 没有学习页眉（例如未登录预览）时不预留空白。
                                        if (widget.studyHeader != null)
                                          SizedBox(
                                            key: const ValueKey('study-front-header'),
                                            height: headerHeight,
                                            child: Center(child: widget.studyHeader),
                                          ),
                                        Expanded(child: withUndo(frontContent)),
                                      ],
                                    )
                                  : studyPreview
                                  ? Column(
                                      children: [
                                        Expanded(child: gesture(front)),
                                        if (!scrollCredit) frontCredit,
                                      ],
                                    )
                                  : withUndo(gesture(front)),
                              back: docked ? back : gesture(back),
                            ),
                          ),
                        );
                        if (docked) {
                          return Column(
                            children: [
                              Expanded(child: face),
                              ValueListenableBuilder(
                                valueListenable: _backProgress,
                                builder: (_, progress, _) => actions(scrolled: _isBack && progress.scrolled),
                              ),
                            ],
                          );
                        }
                        if (widget.compact) {
                          return Row(
                            children: [
                              Expanded(
                                child: widget.previewFooter == null
                                    ? face
                                    : Column(
                                        children: [
                                          Expanded(child: face),
                                          Padding(
                                            padding: const EdgeInsetsDirectional.only(start: ReadingLayout.faceInset),
                                            child: widget.previewFooter!,
                                          ),
                                        ],
                                      ),
                              ),
                              Padding(
                                padding: const EdgeInsetsDirectional.only(end: ReadingLayout.gap),
                                child: SizedBox(
                                  width: 2 * ReadingLayout.touchTarget + ReadingLayout.gap,
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Flexible(child: actions()),
                                      if (buffering) Text(s.buffering, maxLines: 1, overflow: TextOverflow.ellipsis),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          );
                        }
                        return Column(
                          children: [
                            Expanded(child: face),
                            Padding(
                              padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 8, 8),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Expanded(child: widget.previewFooter ?? credit),
                                  ConstrainedBox(
                                    constraints: BoxConstraints(
                                      maxWidth: constraints.maxWidth * .29,
                                      maxHeight: constraints.maxHeight * .46,
                                    ),
                                    child: actions(),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                  if (!isPreview) Positioned.fill(child: HeartBurstLayer(controller: _hearts)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    final pronunciationActive = widget.pronunciationActive;
    if (pronunciationActive == null) return view;
    return PronunciationScope(
      active: widget.isActive && pronunciationActive,
      back: _isBack,
      visit: widget.pronunciationVisit,
      serverPath: isPreview
          ? widget.publicPronunciationSource
          : '/v1/cards/${Uri.encodeComponent(card.id)}/pronunciation/${card.revision}',
      front: frontSpeech,
      example: PronunciationText.firstExample(card.back),
      canInteract: () => _available,
      studyAudio: widget.studyAudio,
      child: view,
    );
  }
}

class _FaceView extends StatelessWidget {
  const _FaceView({
    required this.item,
    required this.accent,
    required this.scrollController,
    this.command,
    this.back = false,
    this.studyFront = false,
    this.raisedPrompt = false,
    this.shortPromptMaxSize = 64,
    this.footer,
    this.positionStream,
    this.previewHeader,
  });
  final FeedItem item;
  final Color accent;
  final ScrollController? scrollController;
  final bool back;
  final bool studyFront;
  final bool raisedPrompt;
  final double shortPromptMaxSize;
  final Widget? footer;
  final String? command;
  final Stream<Duration>? positionStream;
  final Widget? previewHeader;

  @override
  Widget build(BuildContext context) {
    final card = item.card;
    final face = back ? card.back : card.front;
    final scheme = Theme.of(context).colorScheme;
    final s = stringsOf(context);
    final reason = switch (item.reason) {
      FeedReason.due => s.due,
      FeedReason.new_ => s.newCard,
      FeedReason.reinforce => s.reinforce,
      FeedReason.surprise => s.surprise,
    };
    final template = switch (card.template) {
      'formula' => s.cardFormula,
      'cloze' => s.cardCloze,
      _ => null,
    };
    final large = MediaQuery.textScalerOf(context).scale(12) > 12;
    final faceView = Align(
      alignment: raisedPrompt ? const AlignmentDirectional(-1, -.2) : AlignmentDirectional.centerStart,
      child: SingleChildScrollView(
        key: ValueKey(back),
        controller: scrollController,
        primary: false,
        // 实际内容超出可用高度时才接管纵向手势。
        physics: studyFront ? const ClampingScrollPhysics() : const NeverScrollableScrollPhysics(),
        child: Focus(
          canRequestFocus: large,
          includeSemantics: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (previewHeader case final header?) ...[
                header,
                const SizedBox(height: ReadingLayout.gap),
              ] else if (!back) ...[
                Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    DecoratedBox(
                      decoration: ShapeDecoration(color: accent.withValues(alpha: 0.1), shape: const StadiumBorder()),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                        child: Text(
                          reason,
                          style: ReadingLayout.metadata.copyWith(fontWeight: FontWeight.w700, color: accent),
                        ),
                      ),
                    ),
                    if (template != null)
                      Text(template, style: ReadingLayout.metadata.copyWith(color: scheme.onSurfaceVariant)),
                  ],
                ),
                if (item.reason == FeedReason.surprise) _SurpriseCelebrationBanner(slot: item.slot),
                const SizedBox(height: ReadingLayout.gap),
              ],
              if (face.title.isNotEmpty)
                PronunciationRow(
                  value: PronunciationText.of(face.title, face.titleLang, audio: face.titlePronunciationAudio),
                  child: CardContentScale(
                    child: CardFaceTitle(
                      title: face.title,
                      command: command,
                      enlargeShortPrompt: studyFront,
                      shortPromptMaxSize: shortPromptMaxSize,
                    ),
                  ),
                ),
              if (face.subtitle?.isNotEmpty == true) ...[
                const SizedBox(height: ReadingLayout.descriptionGap),
                CardContentScale(
                  child: Text(
                    face.subtitle!,
                    style: ReadingLayout.description.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ),
              ],
              if (!back && card.tags.isNotEmpty) ...[
                const SizedBox(height: ReadingLayout.gap),
                _TagRow(tags: card.tags),
              ],
              if (!back && card.tts != null) ...[
                const SizedBox(height: ReadingLayout.sectionGap),
                CardContentScale(
                  child: KaraokeText(track: card.tts!, accent: accent, positionStream: positionStream),
                ),
              ],
              if (!back)
                for (final label in visibleCardAttributes(card))
                  Text(label, style: ReadingLayout.metadata.copyWith(color: scheme.onSurfaceVariant)),
              for (final block in face.blocks) ...[
                const SizedBox(height: ReadingLayout.sectionGap),
                PronunciationRow(
                  value: PronunciationText.block(block),
                  child: CardContentScale(
                    child: ContentBlockView(block: block, accent: accent, textAlign: TextAlign.start),
                  ),
                ),
              ],
              if (footer != null) ...[
                const SizedBox(height: ReadingLayout.gap),
                Align(alignment: AlignmentDirectional.centerStart, child: footer),
              ],
            ],
          ),
        ),
      ),
    );
    if (previewHeader == null) return faceView;
    // 保留页面滑动的手势所有权，完整卡面可在卡组预览中阅读。
    return ClipRect(child: faceView);
  }
}

class _TagRow extends StatelessWidget {
  const _TagRow({required this.tags});
  final List<String> tags;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final style = ReadingLayout.metadata.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);
      for (var n = tags.length.clamp(0, 2); n >= 0; n--) {
        final labels = [
          for (final tag in tags.take(n)) '#$tag',
          if (n < tags.length) stringsOf(context).cardMoreTags(tags.length - n),
        ];
        final width =
            labels.fold<double>(0, (sum, label) => sum + ReadingLayout.textWidth(context, label, style)) +
            ReadingLayout.gap * (labels.length - 1);
        if (width <= constraints.maxWidth || n == 0) {
          return Wrap(
            spacing: ReadingLayout.gap,
            children: [for (final label in labels) Text(label, style: style)],
          );
        }
      }
      return const SizedBox.shrink();
    },
  );
}

class _StudyBack extends StatefulWidget {
  const _StudyBack({
    required this.card,
    required this.command,
    required this.accent,
    required this.canAdvance,
    required this.frontSpeech,
    required this.progress,
    required this.docked,
    required this.headerHeight,
    required this.floatingHeader,
    required this.titleLines,
    required this.repeatFullTitle,
    this.readingGesture,
    this.credit,
    required this.scrollController,
  });

  final LearnCard card;
  final String? command;
  final Color accent;
  final bool canAdvance;
  final PronunciationText? frontSpeech;
  final ValueNotifier<_BackProgress> progress;
  final bool docked;
  final double headerHeight;
  final bool floatingHeader;
  final int titleLines;
  final bool repeatFullTitle;
  final Widget Function(Widget)? readingGesture;
  final Widget? credit;
  final ScrollController? scrollController;

  @override
  State<_StudyBack> createState() => _StudyBackState();
}

class _StudyBackState extends State<_StudyBack> {
  final _localController = ScrollController();
  final _rowList = GlobalKey();
  final _announcement = ValueNotifier<String?>(null);
  bool _progressUpdateScheduled = false;
  var _exampleByRow = <int>[];
  final _markdownRows = <int, GlobalKey>{};
  int _exampleCount = 0;

  ScrollController get _controller => widget.scrollController ?? _localController;

  @override
  void dispose() {
    _localController.dispose();
    _announcement.dispose();
    super.dispose();
  }

  void _scheduleProgressUpdate() {
    if (_progressUpdateScheduled) return;
    _progressUpdateScheduled = true;
    // 懒布局可能在当前帧校正滚动范围，使用该帧结束后的实际位置。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _progressUpdateScheduled = false;
      if (!mounted || !_controller.hasClients) return;
      final position = _controller.position;
      if (!position.hasContentDimensions) return;
      final atEnd = position.extentAfter == 0;
      final current = atEnd ? _exampleCount : _leadingExample();
      widget.progress.value = (
        current: current,
        total: _exampleCount,
        atEnd: atEnd,
        scrolled: position.extentBefore > 0,
      );
      if (!position.isScrollingNotifier.value) {
        final s = stringsOf(context);
        _announcement.value = atEnd
            ? widget.canAdvance
                  ? s.cardBackEndNext
                  : s.cardBackEnd
            : _exampleCount == 0
            ? null
            : s.cardBackContextProgress(current, _exampleCount);
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  int _leadingExample() {
    if (_exampleCount == 0) return 0;
    final list = _rowList.currentContext?.findRenderObject() as RenderSliverList?;
    if (list == null) return 1;
    // 懒列表只扫描已布局的行，使用实际高度处理换行和字号变化。
    for (var row = list.firstChild; row != null; row = list.childAfter(row)) {
      if (list.childScrollOffset(row)! + row.size.height > list.constraints.scrollOffset) {
        final index = list.indexOf(row);
        if (index >= _exampleByRow.length) return _exampleCount;
        final example = _exampleByRow[index];
        final markdown = _markdownRows[index]?.currentContext;
        if (markdown is Element) {
          final start = index == 0 ? 0 : _exampleByRow[index - 1];
          final offset = list.constraints.scrollOffset - list.childScrollOffset(row)!;
          return _markdownExample(markdown, row, offset, start, example);
        }
        return math.max(1, example);
      }
    }
    return _exampleCount;
  }

  int _countMarkdownExamples(TextBlock block, int index, Set<int> indices) {
    final count = shellExamplesInBlock(block).length;
    if (count > 1) {
      indices.add(index);
      _markdownRows.putIfAbsent(index, GlobalKey.new);
    }
    return count;
  }

  int _markdownExample(Element element, RenderBox row, double offset, int start, int end) {
    var index = start;
    int? leading;
    // 使用实际围栏底边，正文换行或嵌套引用时也逐段推进。
    void visit(Element child) {
      if (leading != null) return;
      if (child.widget case CodeBlockView(:final block) when isShellLanguage(block.language)) {
        final box = child.findRenderObject()! as RenderBox;
        index++;
        if (box.localToGlobal(Offset(0, box.size.height), ancestor: row).dy > offset) leading = index;
      } else {
        child.visitChildElements(visit);
      }
    }

    element.visitChildElements(visit);
    return leading ?? end;
  }

  @override
  Widget build(BuildContext context) {
    final card = widget.card;
    final back = card.back;
    final s = stringsOf(context);
    final colors = Theme.of(context).colorScheme;
    final hasExamples = shellExamples(back).isNotEmpty;
    final floatingHeader = widget.floatingHeader;
    final rows = hasExamples
        ? commandBackContent(back, widget.accent, pronunciation: true, study: widget.docked).toList()
        : <Widget>[
            if (back.title.isNotEmpty)
              PronunciationRow(
                value: PronunciationText.of(back.title, back.titleLang, audio: back.titlePronunciationAudio),
                child: CardFaceTitle(title: back.title),
              ),
            if (back.subtitle?.isNotEmpty == true)
              Text(back.subtitle!, style: ReadingLayout.description.copyWith(color: colors.onSurfaceVariant)),
            for (final block in back.blocks)
              PronunciationRow(
                value: PronunciationText.block(block),
                child: ContentBlockView(block: block, accent: widget.accent, textAlign: TextAlign.start),
              ),
          ];
    final heading = hasExamples && !widget.docked
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CardContentScale(
                child: PronunciationRow(
                  value: widget.frontSpeech,
                  child: CardFaceTitle(title: card.front.title, command: widget.command, compact: true),
                ),
              ),
              Semantics(header: true, child: Text(s.cardExamples, style: ReadingLayout.metadata)),
            ],
          )
        : null;
    final hint = widget.canAdvance ? s.cardBackEndNext : s.cardBackEnd;
    final gap = !widget.docked && hasExamples ? ReadingLayout.exampleGap : ReadingLayout.sectionGap;
    var count = 0;
    _exampleByRow = [if (heading != null) 0];
    final markdownIndices = <int>{};
    if (widget.docked && hasExamples) {
      for (final row in rows) {
        count += switch (row) {
          CommandExampleRow() => 1,
          PronunciationRow(child: ContentBlockView(block: final TextBlock block)) => _countMarkdownExamples(
            block,
            _exampleByRow.length,
            markdownIndices,
          ),
          _ => 0,
        };
        _exampleByRow.add(count);
      }
    }
    _markdownRows.removeWhere((index, _) => !markdownIndices.contains(index));
    _exampleCount = count;
    _scheduleProgressUpdate();
    final rowCount = rows.length + (heading == null ? 0 : 1);
    final header = _StudyBackHeader(
      title: widget.command ?? card.front.title,
      command: widget.command != null,
      speech: widget.frontSpeech,
      hasExamples: hasExamples,
      progress: widget.progress,
      height: widget.headerHeight,
      titleLines: widget.titleLines,
      gutter: floatingHeader ? 0 : ReadingLayout.faceInset,
    );
    final scrollView = NotificationListener<ScrollMetricsNotification>(
      onNotification: (notification) {
        if (notification.depth == 0 && notification.metrics.axis == Axis.vertical) _scheduleProgressUpdate();
        return false;
      },
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification.depth == 0 && notification.metrics.axis == Axis.vertical) _scheduleProgressUpdate();
          return false;
        },
        child: RawScrollbar(
          controller: _controller,
          interactive: false,
          thickness: 3,
          radius: const Radius.circular(2),
          crossAxisMargin: widget.docked ? 0.5 : 0,
          thumbColor: colors.onSurfaceVariant.withValues(alpha: .4),
          timeToFade: const Duration(seconds: 1),
          // 指示条单独占用尾侧留白，始终避开正文和复制目标。
          child: Padding(
            padding: EdgeInsetsDirectional.only(end: widget.docked ? 4 : 0),
            child: CustomScrollView(
              key: ValueKey(hasExamples ? 'command-examples' : 'study-back'),
              controller: _controller,
              primary: false,
              physics: const ClampingScrollPhysics(),
              scrollBehavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
              slivers: [
                if (floatingHeader)
                  SliverAppBar(
                    automaticallyImplyLeading: false,
                    primary: false,
                    floating: true,
                    snap: !reduceMotionOf(context),
                    toolbarHeight: header.height,
                    backgroundColor: colors.surface,
                    surfaceTintColor: Colors.transparent,
                    flexibleSpace: header,
                  ),
                if (widget.repeatFullTitle)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 12),
                      // 标题栏已经提供完整的读屏名称，正文只补足视觉上的换行。
                      child: ExcludeSemantics(
                        child: CardContentScale(
                          child: CardFaceTitle(title: card.front.title, command: widget.command, compact: true),
                        ),
                      ),
                    ),
                  ),
                SliverPadding(
                  padding: widget.docked
                      ? const EdgeInsets.only(top: 12, bottom: 16)
                      : const EdgeInsetsDirectional.only(end: ReadingLayout.gap, bottom: ReadingLayout.gap),
                  sliver: SliverList.builder(
                    key: _rowList,
                    itemCount: rowCount + 1,
                    itemBuilder: (_, index) {
                      if (index == rowCount) {
                        final cue = _StudyBackEnd(progress: widget.progress, hint: hint);
                        if (!widget.docked && widget.credit == null) return cue;
                        return Column(
                          key: const ValueKey('study-back-colophon'),
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Divider(height: 1, thickness: 1, color: colors.outlineVariant),
                            if (widget.credit case final credit?) ...[
                              const SizedBox(height: 12),
                              credit,
                              const SizedBox(height: 8),
                            ],
                            cue,
                          ],
                        );
                      }
                      final row = heading != null && index == 0
                          ? heading
                          : CardContentScale(child: rows[index - (heading == null ? 0 : 1)]);
                      return Padding(
                        key: _markdownRows[index],
                        padding: EdgeInsets.only(bottom: gap),
                        child: row,
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    final keyboardReading = Shortcuts(
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.arrowUp): ScrollIntent(direction: AxisDirection.up),
        SingleActivator(LogicalKeyboardKey.arrowDown): ScrollIntent(direction: AxisDirection.down),
      },
      child: Actions(
        actions: {
          ScrollIntent: CallbackAction<ScrollIntent>(
            onInvoke: (intent) {
              // 焦点留在视口外层，Tab 进入时不会改变背面的滚动位置。
              final scrollContext = _controller.hasClients ? _controller.position.context.notificationContext : null;
              if (scrollContext != null) ScrollAction().invoke(intent, scrollContext);
              return null;
            },
          ),
        },
        child: Focus(key: const ValueKey('study-back-focus'), includeSemantics: false, child: scrollView),
      ),
    );
    // 播报节点留在视口外，浮动标题离开屏幕后仍可读取上一次停稳的进度。
    final reading = Stack(
      children: [
        keyboardReading,
        // 放在末尾，读屏先读答案，再读到底提示。
        PositionedDirectional(
          bottom: 0,
          start: 0,
          child: ValueListenableBuilder(
            valueListenable: _announcement,
            builder: (_, label, _) => Semantics(
              key: const ValueKey('study-back-announcement'),
              container: true,
              liveRegion: true,
              label: label,
              child: const SizedBox.square(dimension: 1),
            ),
          ),
        ),
      ],
    );
    final readingGesture = widget.readingGesture;
    if (readingGesture == null) return reading;
    return Column(
      children: [
        if (!floatingHeader) header,
        Expanded(
          child: readingGesture(
            Padding(
              key: const ValueKey('study-content-zone'),
              padding: const EdgeInsetsDirectional.only(start: 16, end: 12),
              child: reading,
            ),
          ),
        ),
      ],
    );
  }
}

class _StudyBackHeader extends StatelessWidget {
  const _StudyBackHeader({
    required this.title,
    required this.command,
    required this.speech,
    required this.hasExamples,
    required this.progress,
    required this.height,
    required this.titleLines,
    required this.gutter,
  });

  final String title;
  final bool command;
  final PronunciationText? speech;
  final bool hasExamples;
  final ValueNotifier<_BackProgress> progress;
  final double height;
  final int titleLines;
  final double gutter;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final s = stringsOf(context);
    return ValueListenableBuilder(
      valueListenable: progress,
      builder: (_, status, _) => SizedBox(
        key: const ValueKey('study-back-header'),
        width: double.infinity,
        height: height,
        child: Material(
          color: colors.surface,
          elevation: status.scrolled ? 1 : 0,
          shadowColor: Colors.transparent,
          surfaceTintColor: colors.surfaceTint,
          child: Stack(
            alignment: AlignmentDirectional.centerStart,
            children: [
              Padding(
                padding: EdgeInsets.symmetric(horizontal: gutter),
                child: PronunciationRow(
                  value: speech,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          title,
                          textScaler: CardContentScale.scalerOf(context),
                          maxLines: titleLines,
                          overflow: TextOverflow.ellipsis,
                          style: _studyContextTitleStyle(command).copyWith(color: colors.onSurface),
                        ),
                      ),
                      Semantics(
                        container: true,
                        child: Text(
                          !hasExamples
                              ? s.cardBackContext
                              : status.total == 0
                              ? s.cardExamples
                              : s.cardBackContextProgress(status.current, status.total),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: ReadingLayout.metadata.copyWith(
                            height: 4 / 3,
                            color: colors.onSurfaceVariant,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (status.scrolled)
                PositionedDirectional(
                  bottom: 0,
                  start: 0,
                  end: 0,
                  child: ColoredBox(color: colors.outlineVariant, child: const SizedBox(height: 1)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StudyBackEnd extends StatelessWidget {
  const _StudyBackEnd({required this.progress, required this.hint});

  final ValueNotifier<_BackProgress> progress;
  final String hint;

  @override
  Widget build(BuildContext context) {
    final style = ReadingLayout.metadata.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);
    return ValueListenableBuilder(
      valueListenable: progress,
      builder: (_, status, _) => ExcludeSemantics(
        child: Visibility(
          visible: status.atEnd,
          maintainState: true,
          maintainAnimation: true,
          maintainSize: true,
          child: Text(hint, style: style),
        ),
      ),
    );
  }
}

class _SurpriseCelebrationBanner extends StatelessWidget {
  const _SurpriseCelebrationBanner({required this.slot});

  final int slot;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: ValueKey('surprise-banner-$slot'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Theme.of(context).colorScheme.secondary.withValues(alpha: 0.22),
            Theme.of(context).colorScheme.tertiary.withValues(alpha: 0.22),
          ],
        ),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Theme.of(context).colorScheme.secondary.withValues(alpha: 0.55)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.auto_awesome, size: 15, color: Theme.of(context).colorScheme.secondary),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              stringsOf(context).surpriseBanner,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurface,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Icon(Icons.celebration, size: 15, color: Theme.of(context).colorScheme.tertiary),
        ],
      ),
    );
  }
}
