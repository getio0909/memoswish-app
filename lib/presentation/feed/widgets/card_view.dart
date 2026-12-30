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
import '../../appearance/card_content_scale.dart';
import '../../audio/pronunciation.dart';
import '../../l10n/localization.dart';
import '../../layout/paper.dart';
import '../../layout/reading_layout.dart';
import '../../providers.dart';
import '../../theme.dart';
import '../reader_screen.dart';
import 'card_action_bar.dart';
import 'card_face_title.dart';
import 'card_metadata.dart';
import 'card_pile.dart';
import 'code_block.dart';
import 'command_examples.dart';
import 'flip_card.dart';
import 'heart_burst.dart';
import 'karaoke_text.dart';
import 'undo_answer_button.dart';

enum _CardScroll { front, back, actions }

const _commandTitleStyle = TextStyle(fontFamily: 'monospace', fontSize: 20, height: 1.25, fontWeight: FontWeight.w700);
final _writtenTitleStyle = written(22, height: 1.25);

TextStyle _backTitleStyle(bool command) => command ? _commandTitleStyle : _writtenTitleStyle;

/// 卡片顶部红线以上的高度；字号正常时正反两面一样高。
double _backHeaderHeight(
  BuildContext context,
  TextScaler titleScaler, {
  required int titleLines,
  required bool hasExamples,
}) {
  final progress = hasExamples ? MediaQuery.textScalerOf(context).scale(12) * 4 / 3 : 0;
  return math.max(Paper.headHeight, 18 + titleScaler.scale(22) * 1.25 * titleLines + progress);
}

typedef _BackProgress = ({int current, int total, bool atEnd});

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
    this.onWriteWord,
    this.onSayWord,
    this.onPractise,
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
  final VoidCallback? onWriteWord;
  final VoidCallback? onSayWord;
  final VoidCallback? onPractise;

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
  final _backProgress = ValueNotifier<_BackProgress>((current: 0, total: 0, atEnd: false));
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

  /// 记下「没记住」后直接到下一张，和「记住了」一样只按一下；按错了可以撤销刚才的作答。
  void _forgot() {
    if (!_available) return;
    final next = widget.onNext;
    final failed = next != null || !_recallFailed;
    if (!(widget.onRecallFailed?.call(failed) ?? false)) return;
    HapticFeedback.selectionClick();
    setState(() => _recallFailed = failed);
    next?.call();
  }

  void _remembered() {
    if (!_available || (_recallFailed && !(widget.onRecallFailed?.call(false) ?? false))) return;
    HapticFeedback.selectionClick();
    setState(() => _recallFailed = false);
    widget.onNext?.call();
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
    final cardColor = Paper.card(context);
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
    final canAdvance = widget.hasNextPage ?? (widget.onNext != null);
    final buffering = widget.buffering && widget.isActive;
    CardCommunityCredit creditOf(VerticalDirection rule) => CardCommunityCredit(
      card: card,
      onOpened: widget.onReaderOpened,
      compact: widget.compact && !studyPreview,
      rule: docked ? rule : null,
    );
    final credit = creditOf(VerticalDirection.up);
    Widget actions() => CardActionBar(
      scrollController: docked ? null : _scrollController(_CardScroll.actions),
      compact: widget.compact,
      docked: docked,
      credit: widget.compact && !studyPreview ? credit : null,
      previewPrimary: widget.previewPrimary,
      callbacks: callbacks,
      isFavorite: widget.isFavorite,
      favoriteLabel: widget.favoriteLabel,
      secondaryActions: widget.previewActions,
      explanationLabel: widget.explanationLabel,
      onCheckSentence: widget.onCheckSentence == null ? null : () => _invoke(widget.onCheckSentence),
      onWriteWord: widget.onWriteWord == null ? null : () => _invoke(widget.onWriteWord),
      onSayWord: widget.onSayWord == null ? null : () => _invoke(widget.onSayWord),
      onPractise: widget.onPractise == null ? null : () => _invoke(widget.onPractise),
      recall: _isBack && widget.onRecallFailed != null
          ? (failed: _recallFailed, onForgot: _forgot, onRemembered: widget.onNext == null ? null : _remembered)
          : null,
      studyActions: [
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
    final cardImage = image == null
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
              // 学习时卡片放在桌面上，底色由整个页面画；其他布局整页就是卡片。
              decoration: BoxDecoration(color: guestPreview ? cardColor : null),
              child: Stack(
                children: [
                  if (guestPreview) ?cardImage,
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
                        Widget front({Widget? footer}) => _FaceView(
                          scrollController: _scrollController(_CardScroll.front),
                          item: widget.item,
                          previewHeader: widget.previewHeader,
                          studyFront: !guestPreview,
                          onPaper: docked,
                          shortPromptMaxSize: compactLargeText ? 48 : (docked ? 72 : 64),
                          footer: footer,
                          accent: accent,
                          command: command,
                          positionStream: widget.isActive ? widget.positionStream : null,
                        );
                        final titleScaler = CardContentScale.scalerOf(context);
                        final largeHeader =
                            docked && (CardActionBar.stacksLabels(context) || titleScaler.scale(20) > 26);
                        final contextTitle = command ?? card.front.title;
                        final titleWidth =
                            math.min(constraints.maxWidth, ReadingLayout.maxWidth) -
                            DeskCard.margin.horizontal -
                            _headPadding.horizontal -
                            (frontSpeech == null ? 0 : 56);
                        final titleStyle = _backTitleStyle(command != null);
                        final titleIsLong =
                            docked &&
                            (contextTitle.contains('\n') ||
                                ReadingLayout.textWidth(context, contextTitle, titleStyle, scaler: titleScaler) >
                                    titleWidth);
                        final hasExamples = shellExamples(card.back).isNotEmpty;
                        double backHeader(int lines) =>
                            _backHeaderHeight(context, titleScaler, titleLines: lines, hasExamples: hasExamples);
                        final spaceForTwoLines =
                            constraints.maxHeight - backHeader(2) - CardActionBar.dockHeight(context) >=
                            constraints.maxHeight * .55;
                        final titleLines = largeHeader && titleIsLong && spaceForTwoLines ? 2 : 1;
                        final headerHeight = backHeader(titleLines);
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
                                paper: cardColor,
                                headerHeight: headerHeight,
                                floatingHeader: largeHeader,
                                titleLines: titleLines,
                                saved: widget.isFavorite,
                                repeatFullTitle: repeatFullTitle,
                                credit: docked || studyPreview ? creditOf(VerticalDirection.down) : null,
                                lapses: widget.item.lapses,
                                onEdit: widget.onEdit == null ? null : () => _invoke(widget.onEdit),
                                scrollController: _scrollController(_CardScroll.back),
                              );
                        final frontCredit = docked
                            ? credit
                            : Padding(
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
                        final ribbon = isPreview && !widget.isFavorite
                            ? null
                            : PositionedDirectional(
                                top: 0,
                                end: 14,
                                child: SavedRibbon(saved: widget.isFavorite, animate: !reduceMotionOf(context)),
                              );
                        final frontPaper = PaperCard(
                          color: cardColor,
                          child: LayoutBuilder(
                            builder: (context, area) {
                              // 提示占去太多高度时，署名随题面一起滚动。
                              final short = area.maxHeight < 220;
                              return Stack(
                                children: [
                                  ?cardImage,
                                  Column(
                                    key: const ValueKey('study-content-zone'),
                                    crossAxisAlignment: CrossAxisAlignment.stretch,
                                    children: [
                                      Expanded(
                                        child: gesture(
                                          Column(
                                            crossAxisAlignment: CrossAxisAlignment.stretch,
                                            children: [
                                              _CardHead(
                                                item: widget.item,
                                                header: widget.previewHeader,
                                                saved: widget.isFavorite,
                                              ),
                                              const HeadLine(),
                                              Expanded(child: front(footer: short ? credit : null)),
                                            ],
                                          ),
                                        ),
                                      ),
                                      if (buffering) Center(child: Text(s.buffering)),
                                      if (!short) frontCredit,
                                    ],
                                  ),
                                  ?ribbon,
                                ],
                              );
                            },
                          ),
                        );
                        // 横屏时没有页眉和底栏，卡片占满左侧。
                        Widget compactPaper(Widget child) => guestPreview
                            ? child
                            : PaperCard(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                                  child: child,
                                ),
                              );
                        final face = Padding(
                          padding: docked
                              ? EdgeInsets.zero
                              : EdgeInsets.symmetric(
                                  horizontal: ReadingLayout.faceInset,
                                  vertical: guestPreview ? 0 : 4,
                                ),
                          child: FlipCard(
                            showBack: _isBack,
                            front: docked
                                ? frontPaper
                                : compactPaper(
                                    studyPreview
                                        ? Column(
                                            children: [
                                              Expanded(child: gesture(front(footer: scrollCredit ? credit : null))),
                                              if (!scrollCredit) frontCredit,
                                            ],
                                          )
                                        : withUndo(gesture(front())),
                                  ),
                            back: docked
                                ? PaperCard(
                                    color: cardColor,
                                    child: Stack(children: [back, ?ribbon]),
                                  )
                                : compactPaper(gesture(back)),
                          ),
                        );
                        if (docked) {
                          return Column(
                            children: [
                              // 没有学习页眉（例如未登录预览）时不预留空白。
                              if (widget.studyHeader case final header?)
                                PileFixed(
                                  child: KeyedSubtree(key: const ValueKey('study-front-header'), child: header),
                                ),
                              if (widget.studyNotices case final notices?) PileFixed(child: notices),
                              Expanded(
                                child: withUndo(
                                  Center(
                                    child: Container(
                                      constraints: const BoxConstraints(maxWidth: ReadingLayout.maxWidth),
                                      padding: DeskCard.margin,
                                      child: Stack(
                                        key: const ValueKey('study-front-card'),
                                        fit: StackFit.expand,
                                        children: [
                                          // 后面还有卡片时，下面露出压着的两张。
                                          PileFixed(
                                            child: PaperPile(count: canAdvance ? 2 : 0, child: const SizedBox.expand()),
                                          ),
                                          PileCard(child: face),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              PileFixed(child: actions()),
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
    this.onPaper = false,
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

  /// 写在有红线的卡片上；页眉里的内容由 [_CardHead] 显示。
  final bool onPaper;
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
    final large = MediaQuery.textScalerOf(context).scale(12) > 12;
    // 喇叭的按钮伸进右边的留白，图标才和文字、标签右边对齐；其余内容补回这段留白。
    final bleed = onPaper ? PronunciationRow.iconBleed : 0.0;
    final content = Focus(
      canRequestFocus: large,
      includeSemantics: false,
      child: _InsetColumn(
        inset: bleed,
        children: [
          if (onPaper)
            ...const []
          else if (previewHeader case final header?) ...[
            header,
            const SizedBox(height: ReadingLayout.gap),
          ] else if (!back) ...[
            _CardLabels(item: item),
            const SizedBox(height: ReadingLayout.gap),
          ],
          if (face.title.isNotEmpty)
            PronunciationRow(
              textInset: bleed,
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
              child: Text(face.subtitle!, style: ReadingLayout.description.copyWith(color: scheme.onSurfaceVariant)),
            ),
          ],
          if (!onPaper && !back && card.tags.isNotEmpty) ...[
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
              textInset: bleed,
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
    );
    // 实际内容超出可用高度时才接管纵向手势。
    final physics = studyFront ? const ClampingScrollPhysics() : const NeverScrollableScrollPhysics();
    if (onPaper) {
      return LayoutBuilder(
        builder: (context, area) => SingleChildScrollView(
          key: ValueKey(back),
          controller: scrollController,
          primary: false,
          physics: physics,
          child: RuledRest(
            minHeight: area.maxHeight,
            child: Container(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 20, 16 - PronunciationRow.iconBleed, 20),
              decoration: BoxDecoration(border: Border(bottom: Paper.rule(context))),
              child: content,
            ),
          ),
        ),
      );
    }
    final faceView = Align(
      alignment: AlignmentDirectional.centerStart,
      child: SingleChildScrollView(
        key: ValueKey(back),
        controller: scrollController,
        primary: false,
        physics: physics,
        child: content,
      ),
    );
    if (previewHeader == null) return faceView;
    // 保留页面滑动的手势所有权，完整卡面可在卡组预览中阅读。
    return ClipRect(child: faceView);
  }
}

/// 竖排内容；除了自己处理右边留白的 [PronunciationRow]，其余都补上 [inset]。
class _InsetColumn extends StatelessWidget {
  const _InsetColumn({required this.inset, required this.children});

  final double inset;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final child in children)
        if (inset == 0 || child is PronunciationRow)
          child
        else
          Padding(
            padding: EdgeInsetsDirectional.only(end: inset),
            child: child,
          ),
    ],
  );
}

/// 卡片顶部夹着收藏丝带时的留白。
const _headPadding = EdgeInsetsDirectional.only(start: 16, end: 44);

/// 右边对齐到同一条线；收藏时跟着丝带一起让开。
class _HeadInset extends StatelessWidget {
  const _HeadInset({required this.saved, this.bleed = 0, required this.child});

  final bool saved;

  /// 右边是喇叭时，按钮多占的宽度。
  final double bleed;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedPadding(
    duration: reduceMotionOf(context) ? Duration.zero : const Duration(milliseconds: 220),
    curve: Curves.easeOutCubic,
    padding: saved ? _headPadding : EdgeInsetsDirectional.only(start: 16, end: 16 - bleed),
    child: child,
  );
}

/// 红线以上：左边是为什么出现这张卡片，右边是标签。
class _CardHead extends StatelessWidget {
  const _CardHead({required this.item, required this.saved, this.header});

  final FeedItem item;
  final bool saved;
  final Widget? header;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: Paper.headHeight),
    padding: const EdgeInsets.symmetric(vertical: 8),
    alignment: AlignmentDirectional.centerStart,
    child: _HeadInset(
      saved: saved,
      child: header == null
          ? LayoutBuilder(
              builder: (context, constraints) => Row(
                spacing: 16,
                children: [
                  // 大字号时说明可以换行，标签用剩下的宽度。
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: constraints.maxWidth - 16),
                    child: _CardLabels(item: item),
                  ),
                  Expanded(
                    child: Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: item.card.tags.isEmpty
                          ? null
                          // 按有丝带时的宽度决定放几个，收藏时标签只移动，不增减。
                          : _TagRow(tags: item.card.tags, reserve: saved ? 0 : _headPadding.end - 16),
                    ),
                  ),
                ],
              ),
            )
          : Align(alignment: AlignmentDirectional.centerStart, heightFactor: 1, child: header),
    ),
  );
}

class _CardLabels extends StatelessWidget {
  const _CardLabels({required this.item});

  final FeedItem item;

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final scheme = Theme.of(context).colorScheme;
    final reason = switch (item.reason) {
      FeedReason.due => s.due,
      FeedReason.new_ => s.newCard,
      FeedReason.reinforce => s.reinforce,
      FeedReason.surprise => s.surpriseBanner,
    };
    final template = switch (item.card.template) {
      'formula' => s.cardFormula,
      'cloze' => s.cardCloze,
      _ => null,
    };
    return Wrap(
      spacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          reason,
          style: ReadingLayout.metadata.copyWith(fontSize: 13, fontWeight: FontWeight.w700, color: scheme.primary),
        ),
        if (template != null)
          Text(template, style: ReadingLayout.metadata.copyWith(fontSize: 13, color: scheme.onSurfaceVariant)),
      ],
    );
  }
}

class _TagRow extends StatelessWidget {
  const _TagRow({required this.tags, this.reserve = 0});
  final List<String> tags;

  /// 不占用、但要为丝带留着的宽度。
  final double reserve;

  static final _cjk = RegExp(r'[\p{Script=Han}\p{Script=Hiragana}\p{Script=Katakana}\p{Script=Hangul}]', unicode: true);

  /// 不少卡片把同一个标签用两种语言各写一遍，先放界面语言的那些。
  static List<String> _ownLanguageFirst(BuildContext context, List<String> tags) {
    final cjk = const {'zh', 'ja', 'ko'}.contains(Localizations.localeOf(context).languageCode);
    return [...tags.where((tag) => _cjk.hasMatch(tag) == cjk), ...tags.where((tag) => _cjk.hasMatch(tag) != cjk)];
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final style = ReadingLayout.metadata.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);
      final ordered = _ownLanguageFirst(context, tags);
      for (var n = tags.length.clamp(0, 2); n > 0; n--) {
        final labels = [
          for (final tag in ordered.take(n)) '#$tag',
          if (n < tags.length) stringsOf(context).cardMoreTags(tags.length - n),
        ];
        final width =
            labels.fold<double>(0, (sum, label) => sum + ReadingLayout.textWidth(context, label, style)) +
            ReadingLayout.gap * (labels.length - 1);
        if (width <= constraints.maxWidth - reserve) {
          return Row(
            mainAxisSize: MainAxisSize.min,
            spacing: ReadingLayout.gap,
            // 汉字和字母的行高不同，按基线对齐。
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [for (final label in labels) Text(label, style: style)],
          );
        }
      }
      return const SizedBox.shrink();
    },
  );
}

/// 忘记这么多次后，多半是卡片本身不好记，建议改写。
const _oftenForgotten = 5;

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
    required this.saved,
    required this.floatingHeader,
    required this.titleLines,
    required this.repeatFullTitle,
    this.readingGesture,
    required this.paper,
    this.credit,
    this.lapses = 0,
    this.onEdit,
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
  final bool saved;
  final bool floatingHeader;
  final int titleLines;
  final bool repeatFullTitle;
  final Widget Function(Widget)? readingGesture;

  /// 记住后又忘记的次数。
  final int lapses;
  final VoidCallback? onEdit;
  final Color paper;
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
      widget.progress.value = (current: current, total: _exampleCount, atEnd: atEnd);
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
    final bleed = widget.docked ? PronunciationRow.iconBleed : 0.0;
    final rows = hasExamples
        ? commandBackContent(back, widget.accent, pronunciation: true, study: widget.docked).toList()
        : <Widget>[
            if (back.title.isNotEmpty)
              PronunciationRow(
                textInset: bleed,
                value: PronunciationText.of(back.title, back.titleLang, audio: back.titlePronunciationAudio),
                child: CardFaceTitle(title: back.title),
              ),
            if (back.subtitle?.isNotEmpty == true)
              Text(back.subtitle!, style: ReadingLayout.description.copyWith(color: colors.onSurfaceVariant)),
            for (final block in back.blocks)
              PronunciationRow(
                textInset: bleed,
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
      saved: widget.saved,
    );
    // 每块内容占满整行，下面画一条线。
    Widget onRule(Widget child, {Key? key, double bleed = 0}) => Container(
      key: key,
      padding: EdgeInsetsDirectional.fromSTEB(16, 12, 16 - bleed, 12),
      decoration: BoxDecoration(border: Border(bottom: Paper.rule(context))),
      child: child,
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
          crossAxisMargin: widget.docked ? 2 : 0,
          thumbColor: colors.onSurfaceVariant.withValues(alpha: .4),
          timeToFade: const Duration(seconds: 1),
          // 指示条单独占用尾侧留白，始终避开正文和复制目标。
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
                  toolbarHeight: header.height + 2,
                  backgroundColor: widget.paper,
                  surfaceTintColor: Colors.transparent,
                  flexibleSpace: Column(children: [header, const HeadLine()]),
                ),
              if (widget.repeatFullTitle)
                SliverToBoxAdapter(
                  child: onRule(
                    // 标题栏已经提供完整的读屏名称，正文只补足视觉上的换行。
                    ExcludeSemantics(
                      child: CardContentScale(
                        child: CardFaceTitle(title: card.front.title, command: widget.command, compact: true),
                      ),
                    ),
                  ),
                ),
              SliverPadding(
                padding: widget.docked
                    ? EdgeInsets.zero
                    : const EdgeInsetsDirectional.only(end: ReadingLayout.gap, bottom: ReadingLayout.gap),
                sliver: SliverList.builder(
                  key: _rowList,
                  itemCount: rowCount + 1,
                  itemBuilder: (_, index) {
                    if (index == rowCount) {
                      final cue = _StudyBackEnd(progress: widget.progress, hint: hint);
                      final forgotten = widget.lapses >= _oftenForgotten;
                      if (!widget.docked && widget.credit == null && !forgotten) return cue;
                      final reminder = [
                        if (forgotten) ...[
                          Text(
                            s.cardOftenForgotten(widget.lapses),
                            key: const ValueKey('often-forgotten'),
                            style: ReadingLayout.metadata.copyWith(color: colors.onSurfaceVariant),
                          ),
                          if (widget.onEdit != null)
                            TextButton(
                              style: ReadingLayout.inlineButtonStyle,
                              onPressed: widget.onEdit,
                              child: Text(s.contentEditCard),
                            ),
                          const SizedBox(height: 8),
                        ],
                      ];
                      if (widget.docked) {
                        // 署名和到底提示各占一行，和上面的内容一样写在蓝线上。
                        return Column(
                          key: const ValueKey('study-back-colophon'),
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            ?widget.credit,
                            onRule(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [...reminder, cue])),
                          ],
                        );
                      }
                      return KeyedSubtree(
                        key: const ValueKey('study-back-colophon'),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Divider(height: 1, thickness: 1, color: colors.outlineVariant),
                            if (widget.credit case final credit?) ...[
                              const SizedBox(height: 12),
                              credit,
                              const SizedBox(height: 8),
                            ],
                            if (widget.credit == null) const SizedBox(height: 12),
                            ...reminder,
                            cue,
                          ],
                        ),
                      );
                    }
                    final content = heading != null && index == 0 ? heading : rows[index - (heading == null ? 0 : 1)];
                    final row = content == heading ? content : CardContentScale(child: content);
                    if (widget.docked) {
                      return onRule(
                        row,
                        key: _markdownRows[index],
                        bleed: content is PronunciationRow ? PronunciationRow.iconBleed : 0,
                      );
                    }
                    return Padding(
                      key: _markdownRows[index],
                      padding: EdgeInsets.only(bottom: gap),
                      child: row,
                    );
                  },
                ),
              ),
              if (widget.docked) const SliverFillRemaining(hasScrollBody: false, child: RuledSpace()),
            ],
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
        if (!floatingHeader) ...[header, const HeadLine()],
        Expanded(
          child: readingGesture(KeyedSubtree(key: const ValueKey('study-content-zone'), child: reading)),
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
    required this.saved,
  });

  final bool saved;
  final String title;
  final bool command;
  final PronunciationText? speech;
  final bool hasExamples;
  final ValueNotifier<_BackProgress> progress;
  final double height;
  final int titleLines;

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
        child: _HeadInset(
          saved: saved,
          bleed: PronunciationRow.iconBleed,
          child: PronunciationRow(
            textInset: PronunciationRow.iconBleed,
            value: speech,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    title,
                    textScaler: CardContentScale.scalerOf(context),
                    maxLines: titleLines,
                    overflow: TextOverflow.ellipsis,
                    style: _backTitleStyle(command).copyWith(color: colors.onSurface),
                  ),
                ),
                if (hasExamples)
                  Text(
                    status.total == 0 ? s.cardExamples : s.cardBackContextProgress(status.current, status.total),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ReadingLayout.metadata.copyWith(
                      height: 4 / 3,
                      color: colors.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
              ],
            ),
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
