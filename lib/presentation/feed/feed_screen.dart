/// 信息流页面：全屏刷卡主界面（含顶部卡组筛选、统计与重点库抽屉、实时调试 HUD）。
library;

/// 信息流页面。

import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors.dart';
import '../../domain/domain.dart';
import '../../engine/ai/study_ai.dart';
import '../../engine/lifecycle/feed_lifecycle.dart';
import '../accessibility/motion.dart';
import '../account/profile_tab.dart';
import '../ai/ai_providers.dart';
import '../community/catalog_screen.dart';
import '../community/community_closed.dart';
import '../community/community_common.dart';
import '../community/community_navigation.dart';
import '../community/community_providers.dart';
import '../community/preview_card.dart';
import '../content/content_screen.dart';
import '../l10n/localization.dart';
import '../layout/app_sheet.dart';
import '../layout/deck_labels.dart';
import '../layout/main_navigation.dart';
import '../layout/paper.dart';
import '../layout/reading_layout.dart';
import '../library/library_screen.dart';
import '../practice/practice_providers.dart';
import '../practice/practice_round.dart';
import '../practice/practice_screen.dart';
import '../privacy/local_recovery_access.dart';
import '../privacy/privacy_controller.dart';
import '../providers.dart';
import '../settings/learning_controls_screen.dart';
import '../settings/sign_out.dart';
import 'feed_controller.dart';
import 'widgets/card_action_bar.dart';
import 'widgets/card_pile.dart';
import 'widgets/card_view.dart';
import 'widgets/community_update_banner.dart';
import 'widgets/deck_picker.dart';
import 'widgets/deep_explain_drawer.dart';
import 'widgets/feed_end_card.dart';
import 'widgets/feed_header.dart';
import 'widgets/stats_starred_sheet.dart';
import 'widgets/study_loading_card.dart';
import 'widgets/study_tip.dart';
import 'widgets/tiktok_viewport.dart';

class FeedScreen extends ConsumerStatefulWidget {
  /// 构造。
  const FeedScreen({super.key});

  @override
  ConsumerState<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends ConsumerState<FeedScreen> {
  final PageController _pageController = PageController();
  final FocusNode _deckPickerFocus = FocusNode();
  final _cardReadingStates = <Key, CardReadingState>{};
  List<MixedFeedItem>? _readingEntries;
  int? _readingGeneration;
  late final AppLifecycleListener _lifecycle;
  bool _started = false;
  bool _openingLive = false;
  bool _onlineStarted = false;

  /// 正在修改内容，回来由 [_openContent] 决定学哪个卡组。
  bool _contentOpen = false;
  bool _studyStale = false;
  bool _acting = false;
  bool _showBackTopBar = false;
  MainDestination _destination = MainDestination.study;
  bool _catalogVisited = false;
  VoidCallback? _resumeStudy;
  VoidCallback? _resumeAfterPolicy;

  void _selectDestination(MainDestination destination) {
    if (destination == _destination) return;
    if (_destination == MainDestination.study) {
      _resumeStudy = ref.read(feedControllerProvider.notifier).openReader();
    }
    if (destination == MainDestination.study) {
      _resumeStudy?.call();
      _resumeStudy = null;
    }
    if (destination == MainDestination.study && _studyStale) {
      _studyStale = false;
      // 在其他页面加入的卡组留到回来时一次更新，连续加入多个不必反复拉取。
      if (!ref.read(feedControllerProvider).discovering) ref.read(feedControllerProvider.notifier).retry();
    }
    setState(() {
      _destination = destination;
      if (destination == MainDestination.community) _catalogVisited = true;
    });
  }

  void _start() {
    final access = ref.read(studyAccessProvider);
    _started = true;
    ref
        .read(feedControllerProvider.notifier)
        .beginStartup(
          allowCache:
              access != StudyAccess.unavailable &&
              access != StudyAccess.decision &&
              ref.read(cachedReadingSessionProvider) != null,
        );
    if (access == StudyAccess.confirmed) _openLive();
  }

  Future<void> _openLive() async {
    if (_openingLive || !_started || ref.read(studyAccessProvider) != StudyAccess.confirmed) return;
    _openingLive = true;
    final session = ref.read(sessionProvider);
    try {
      if (ref.read(communityAccountProvider)) {
        try {
          await ref.read(communityPreferenceProvider.future);
        } catch (_) {}
      }
      if (!mounted ||
          !identical(session, ref.read(sessionProvider)) ||
          ref.read(studyAccessProvider) != StudyAccess.confirmed) {
        return;
      }
      _onlineStarted = true;
      ref.read(feedControllerProvider.notifier).loadStartupPage();
      final intent = ref.read(pendingCommunityIntentProvider.notifier).take();
      if (intent != null && session?.baseUrl == intent.server) {
        if (intent.action == CommunityAction.reportCard) {
          final id = intent.deckId;
          final version = intent.version;
          final cardId = intent.cardId;
          if (id != null && version != null && cardId != null) {
            await _reportCard(CommunityCardTarget(publicDeckId: id, publicVersion: version, cardId: cardId));
          }
        } else if (ref.read(communityAccountProvider)) {
          await _act(intent.action, id: intent.deckId, version: intent.version);
        }
      }
    } finally {
      _openingLive = false;
    }
  }

  Future<void> _act(CommunityAction action, {String? id, int? version, CommunityPreview? preview}) => _holdStudy(
    () => communityAction(
      context,
      ref,
      action,
      id: id,
      version: version,
      preview: preview,
      // 提示不挡住卡片下方的按钮。
      noticeAbove: CardActionBar.dockHeight(context),
    ),
  );

  /// 旧服务端没有单独的社区浏览页，改为打开社区目录。
  void _browseCommunity() {
    if (ref.read(sessionProvider)?.serverInfo.supportsStudyList != true) {
      return _selectDestination(MainDestination.community);
    }
    _selectDestination(MainDestination.study);
    ref.read(feedControllerProvider.notifier).browseCommunity();
  }

  Future<void> _reportCard(CommunityCardTarget target) =>
      _holdStudy(() => communityAction(context, ref, CommunityAction.reportCard, reportTarget: target));

  Future<void> _holdStudy(Future<void> Function() action) async {
    if (_acting) return;
    _acting = true;
    final release = ref.read(feedControllerProvider.notifier).openReader();
    try {
      await action();
    } finally {
      release();
      _acting = false;
    }
  }

  /// 学习页停下，练完回来接着学；练习不计入复习。
  Future<void> _practise({required String? deckId, required Deck? deck}) => _holdStudy(() async {
    final source = PracticeSource(
      deckId: deckId,
      loaded: [
        for (final entry in ref.read(feedControllerProvider).entries)
          if (entry case MixedLearningItem(:final learning) when deckId == null || learning.card.deckId == deckId)
            learning,
      ],
    );
    await Navigator.of(context).push(
      motionPageRoute<void>(
        context,
        builder: (_) => PracticeScreen(source: source, deck: deck),
      ),
    );
  });

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onStateChange: _onAppLifecycle);
    // 首帧之后再启动，避免在构建期间修改 Provider 状态
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _start();
      }
    });
  }

  void _onAppLifecycle(AppLifecycleState s) {
    final controller = ref.read(feedControllerProvider.notifier);
    switch (s) {
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
        controller.onAppPaused();
      case AppLifecycleState.resumed:
        final session = ref.read(sessionProvider);
        final access = ref.read(studyAccessProvider);
        if (session != null && (access == StudyAccess.offline || access == StudyAccess.unavailable)) {
          refreshStudyPolicy(ref, session);
        }
        if (_onlineStarted &&
            access == StudyAccess.confirmed &&
            ref.read(communityAccountProvider) &&
            !ref.read(communityPreferenceProvider).isLoading) {
          ref.invalidate(communityPreferenceProvider);
          ref.invalidate(subscriptionsProvider);
          ref.invalidate(publicSourceProvider);
        }
        controller.onAppResumed();
        // 即使尾页未持有音频，也要重新检查当前视口。
        if (mounted) setState(() {});
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        break;
    }
  }

  @override
  void dispose() {
    _resumeStudy?.call();
    _resumeAfterPolicy?.call();
    _lifecycle.dispose();
    _pageController.dispose();
    _deckPickerFocus.dispose();
    super.dispose();
  }

  Future<void> _openDeckPicker(BuildContext context, FeedController controller) async {
    final release = controller.openReader();
    // 卡组可能是在另一台设备上或由 AI 助手新建的。
    unawaited(controller.loadDecks());
    var open = true;
    var studyListChanged = false;
    void refreshStudyList() {
      if (!mounted) return;
      final state = ref.read(feedControllerProvider);
      // 选择其他卡组时已经重新拉取，只有仍停留在全部卡组时需要更新。
      if (state.selectedDeckId == null && !state.discovering) controller.retry();
    }

    try {
      await showModalBottomSheet<void>(
        context: context,
        sheetAnimationStyle: motionStyleOf(context),
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => DeckPicker(
          controller: controller,
          onStudyListChanged: () {
            studyListChanged = true;
            if (!open) refreshStudyList();
          },
        ),
      );
    } finally {
      open = false;
      release();
    }
    if (studyListChanged) refreshStudyList();
  }

  void _pickStarter() => unawaited(_openContent(pickStarter: true));

  /// 离开时选了卡组就去学它，返回 true；修改内容期间学习页停下，回来重新取卡。
  Future<bool> _openContent({LearnCard? card, String? deckId, bool pickStarter = false}) async {
    final session = ref.read(sessionProvider);
    _contentOpen = true;
    ref.read(feedControllerProvider.notifier).stop();
    final selectedDeck = await Navigator.of(context).push<String>(
      motionPageRoute<String>(
        context,
        builder: (_) => ContentScreen(initialCard: card, initialDeckId: deckId, pickStarter: pickStarter),
      ),
    );
    if (mounted && identical(ref.read(sessionProvider), session)) {
      final controller = ref.read(feedControllerProvider.notifier);
      if (selectedDeck != null) _selectDestination(MainDestination.study);
      if (selectedDeck != null && selectedDeck != ref.read(feedControllerProvider).selectedDeckId) {
        // 卡组可能刚刚改名或新建。
        unawaited(controller.loadDecks());
        controller.selectDeck(selectedDeck);
      } else {
        _startStudy();
      }
    }
    _contentOpen = false;
    return selectedDeck != null;
  }

  /// 内容改动会换掉整个学习页，停在别的标签时重新压住它，不在背后朗读。
  void _startStudy() {
    final controller = ref.read(feedControllerProvider.notifier);
    if (_destination != MainDestination.study && !controller.covered) _resumeStudy = controller.openReader();
    controller.start();
  }

  bool _needsRestart(ModalRoute<Object?>? route) =>
      _onlineStarted &&
      !_contentOpen &&
      !_openingLive &&
      (route?.isCurrent ?? true) &&
      ref.read(sessionProvider) != null &&
      ref.read(studyAccessProvider) == StudyAccess.confirmed &&
      ref.read(feedControllerProvider).lifecycle is FeedIdle &&
      !ref.read(feedControllerProvider.notifier).stopped;

  @override
  Widget build(BuildContext context) {
    final strings = stringsOf(context);
    ref.listen(communityStudySelectionProvider, (_, selection) {
      if (selection == null || !identical(selection.session, ref.read(sessionProvider))) return;
      _selectDestination(MainDestination.study);
      ref.read(feedControllerProvider.notifier).selectDeck(selection.deckId);
    });
    // 朗读循环和预加载统计分别由字幕和调试面板订阅。
    ref.watch(
      feedControllerProvider.select(
        (s) => (
          s.entries,
          s.decks,
          s.selectedDeckId,
          s.source,
          s.progress,
          s.undo,
          s.provenance,
          s.currentIndex,
          s.baseOffset,
          s.favorites,
          s.prefetchHasMore,
          s.loadingMore,
          s.error,
          s.audioInterrupted,
          s.lifecycle is FeedIdle,
          s.lifecycle is FeedLoading,
          s.lifecycle is FeedError,
          s.lifecycle is FeedEmpty,
          s.lifecycle is FeedPaused,
          s.lifecycle is FeedPlaying,
          s.isSettlingFromEnd,
          s.buffering,
        ),
      ),
    );
    final state = ref.read(feedControllerProvider);
    ref.listen(feedControllerProvider.select((s) => s.currentIndex), (_, index) {
      _showBackTopBar = false;
      // 翻过几张就已经会用了。
      if (index >= 3 && ref.read(studyGuideWantedProvider) && !ref.read(settingsProvider).studyGuideSeen) {
        unawaited(ref.read(settingsProvider.notifier).finishStudyGuide());
      }
    });
    ref.listen(feedControllerProvider.select((s) => s.progress), (_, progress) {
      final session = ref.read(sessionProvider);
      if (progress == null || progress.lastReviewAt != null) return;
      if (session?.serverInfo.supportsReviewPortions == true) ref.read(studyGuideWantedProvider.notifier).want();
    });
    final controller = ref.read(feedControllerProvider.notifier);
    final settings = ref.watch(settingsProvider);
    final session = ref.watch(sessionProvider);
    final access = ref.watch(studyAccessProvider);
    final online = access == StudyAccess.confirmed;
    final phoneAi =
        online && ref.watch(byoAiSettingsProvider.select((settings) => settings.asData?.value.ready == true));
    final studyTasks = phoneAi || (online && ref.watch(serverStudyTasksProvider));
    final studyInsights = online && session?.serverInfo.supportsStudyInsights == true;
    final canReportCards = online && ref.watch(communityCardReportsProvider).asData?.value == true;
    final canRead = ref.watch(studyReadingAllowedProvider);
    final snapshotDate = controller.currentSnapshotDate;
    final cachedAt = snapshotDate ?? (state.provenance is Cached<FeedPage> ? state.provenance?.acquiredAt : null);
    final offline =
        access == StudyAccess.offline ||
        state.offlineMode ||
        (state.provenance == null && state.error is NetworkException);
    final statusLabel = offline
        ? strings.offlineModeBadge
        // 已经连上时，存在手机上的那张和刚取来的没有区别，不必提。
        : cachedAt == null || !canRead || online
        ? null
        : strings.startupSavedCard;
    void retryStartup() {
      if (!online) {
        if (session != null) refreshStudyPolicy(ref, session);
      } else {
        controller.retry();
      }
    }

    ref.listen(studyAccessProvider, (_, next) {
      if (next == StudyAccess.decision || next == StudyAccess.unavailable) {
        _resumeAfterPolicy ??= controller.openReader();
      } else if (next == StudyAccess.confirmed || next == StudyAccess.offline) {
        _resumeAfterPolicy?.call();
        _resumeAfterPolicy = null;
      }
      if (next == StudyAccess.confirmed) _openLive();
      if (next == StudyAccess.unavailable && mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && ref.read(studyAccessProvider) == StudyAccess.unavailable) {
            Navigator.of(context).popUntil((route) => route.isFirst);
          }
        });
      }
    });
    ref.listen(cachedReadingSessionProvider, (previous, next) {
      if (previous != null && next == null && !online) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && ref.read(studyAccessProvider) != StudyAccess.confirmed) {
            Navigator.of(context).popUntil((route) => route.isFirst);
          }
        });
      }
    });
    bool canRefresh() =>
        _onlineStarted &&
        online &&
        session != null &&
        identical(session, ref.read(sessionProvider)) &&
        ref.read(feedControllerProvider).lifecycle is! FeedIdle;
    final visible = online && ref.watch(communityVisibleProvider);
    final current = state.entries.elementAtOrNull(state.currentIndex - state.baseOffset);
    final studySelected = _destination == MainDestination.study;
    final studyRoute = ModalRoute.of(context);
    // 恢复备份、从社区打开自己的卡组等都会改动内容并清空学习页，回到这里时重新取卡。
    if (_needsRestart(studyRoute)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _needsRestart(studyRoute)) _startStudy();
      });
    }
    final origin = visible && studySelected && current is MixedLearningItem
        ? cardCommunityOrigin(current.learning.card)
        : null;
    final subscriptionState = visible && (origin != null || current is MixedCommunityPreview)
        ? ref.watch(subscriptionsProvider)
        : null;
    final subscriptions = subscriptionState?.asData?.value;
    final currentPreview = visible && studySelected && current is MixedCommunityPreview ? current.preview : null;
    final previewLookupKey = currentPreview == null ? null : (publicDeckId: currentPreview.publicDeckId, deckId: null);
    final canLookupPreview = previewLookupKey != null && ref.watch(communityForkLookupProvider);
    final previewLookup = canLookupPreview ? ref.watch(currentCommunityForkProvider(previewLookupKey)) : null;
    final rememberedCopies = currentPreview == null
        ? const <String, CommunityCopy>{}
        : ref.watch(communityCopiesProvider);
    final canUpdatePreview = currentPreview != null && ref.watch(communityForkUpdatesProvider);
    final observedCopies = visible && (_catalogVisited || origin != null || currentPreview != null)
        ? ref.watch(_observedCommunityCopiesProvider)
        : const <String, CommunityCopy>{};
    PreviewPrimaryAction previewPrimary(CommunityPreview preview) {
      final id = preview.publicDeckId;
      final current = preview == currentPreview;
      final lookup = current ? previewLookup : null;
      if (lookup?.hasError == true) {
        return (
          label: strings.retry,
          dockLabel: null,
          icon: Icons.refresh,
          onPressed: () => ref.invalidate(currentCommunityForkProvider(previewLookupKey!)),
        );
      }
      final found = lookup?.asData?.value;
      final remembered = rememberedCopies[id];
      final observed = observedCopies[id];
      final copy = canLookupPreview
          ? (found == null ? null : (deckId: found.deckId, version: found.publicVersion))
          : ((remembered?.version ?? 0) >= (observed?.version ?? 0) ? remembered : observed);
      final subscription = subscriptions?[id];
      final latest = max(preview.publicVersion, subscription?.deck.publicVersion ?? 0);
      final update = copy != null ? latest > copy.version : !canLookupPreview && subscription?.hasNewVersion == true;
      if (update) {
        return (
          label: strings.catalogUpdate,
          dockLabel: strings.communityUpdateAction,
          icon: Icons.update,
          onPressed: () => _holdStudy(() async {
            try {
              await offerCommunityVersion(
                context,
                ref,
                command: CommunityFork(publicDeckId: id, publicVersion: latest),
                updateDeckId: canUpdatePreview ? copy?.deckId : null,
                title: shortDeckTitle(context, preview.snapshot.title),
              );
            } catch (error) {
              if (context.mounted) communityToast(context, communityError(context, error));
            }
          }),
        );
      }
      if (copy != null) {
        return (
          label: strings.studyPreviewContinue,
          dockLabel: null,
          icon: Icons.play_arrow_outlined,
          onPressed: () => controller.selectDeck(copy.deckId),
        );
      }
      return (
        label: strings.communityJoin,
        dockLabel: strings.studyPreviewJoinShort,
        icon: Icons.add,
        onPressed: lookup?.isLoading == true
            ? null
            : () => _act(CommunityAction.add, id: id, version: preview.publicVersion, preview: preview),
      );
    }

    CommunityUpdateBanner Function({required bool compact})? sourceUpdate;
    if (origin != null && current is MixedLearningItem && !state.offlineMode && subscriptionState?.isLoading == false) {
      final id = origin.publicDeckId;
      final canLookup = ref.watch(communityForkLookupProvider);
      final canUpdate = ref.watch(communityForkUpdatesProvider);
      final deckId = current.learning.card.deckId;
      final copy = canLookup
          ? ref.watch(currentCommunityForkProvider((publicDeckId: id, deckId: deckId))).asData?.value
          : null;
      final latestCopy = canLookup
          ? (copy?.deckId == deckId ? copy?.publicVersion : null)
          : max(
              ref.watch(communityCopiesProvider)[id]?.version ?? 0,
              observedCopies[id]?.version ?? origin.publicVersion,
            );
      final scope = ref.watch(accountScopeProvider);
      ref.watch(communityVersionNoticesProvider);
      final notices = ref.read(communityVersionNoticesProvider.notifier);
      final followed = subscriptions?[id]?.deck;
      final source = followed == null ? ref.watch(publicSourceProvider(id)).asData?.value : null;
      final version = followed?.publicVersion ?? source?.publicVersion;
      final title = followed?.title ?? source?.snapshot.title;
      if (version != null &&
          title != null &&
          version > notices.acknowledged(scope, id) &&
          latestCopy != null &&
          version > latestCopy) {
        final label = shortDeckTitle(context, title);
        sourceUpdate = ({required compact}) => CommunityUpdateBanner(
          compact: compact,
          title: label,
          onDismiss: () => notices.acknowledge(scope, id, version),
          onUpdate: () => _holdStudy(() async {
            try {
              await offerCommunityVersion(
                context,
                ref,
                command: CommunityFork(publicDeckId: id, publicVersion: version),
                updateDeckId: canUpdate ? copy?.deckId : null,
                title: label,
              );
            } catch (error) {
              if (context.mounted) communityToast(context, communityError(context, error));
            }
          }),
        );
      }
    }
    ref.listen(communityVisibleProvider, (_, next) {
      if (!next && canRefresh() && ref.read(feedControllerProvider).discovering) controller.selectDeck(null);
    });
    ref.listen(communityRevisionProvider, (_, _) {
      if (canRefresh()) {
        controller.retry();
        controller.loadDecks();
      }
    });
    ref.listen(communityCopyRevisionProvider, (_, _) {
      if (!canRefresh()) return;
      controller.loadDecks();
      // 浏览时加入卡组不打断当前位置，回到学习时再拉取。
      if (ref.read(feedControllerProvider).discovering) return;
      if (_destination == MainDestination.study) {
        controller.retry();
      } else {
        _studyStale = true;
      }
    });
    final viewportGeneration = controller.viewportGeneration;
    final favoriteStates = ref.watch(favoriteStatesProvider);
    final errorMessage = state.audioInterrupted
        ? strings.audioInterrupted
        : (state.error == null ? null : localizedError(strings, state.error!));

    void navigate(int index) {
      if (!_pageController.hasClients || controller.viewportGeneration != viewportGeneration) return;
      if (ref.read(feedControllerProvider).lifecycle is FeedSettling) return;
      if (index < state.baseOffset || index >= state.endIndex + (state.hasEndCard ? 1 : 0)) return;
      controller.onSwipeStarted(generation: viewportGeneration);
      _pageController.jumpToPage(index - state.baseOffset);
    }

    final endKey = ValueKey('end-$viewportGeneration');
    Key entryKey(MixedFeedItem entry, int logicalIndex) => switch (entry) {
      MixedLearningItem(:final learning) => ValueKey(('card', viewportGeneration, controller.favoriteSlot(learning))),
      MixedCommunityPreview() => ValueKey(('preview', viewportGeneration, logicalIndex)),
    };
    // 使用视口的稳定键，缓存卡升级后继续复用阅读状态。
    if (_readingGeneration != viewportGeneration) {
      _cardReadingStates.clear();
      _readingGeneration = viewportGeneration;
      _showBackTopBar = false;
    } else if (!identical(_readingEntries, state.entries)) {
      final retainedKeys = {
        for (final (index, entry) in state.entries.indexed) entryKey(entry, state.baseOffset + index),
      };
      _cardReadingStates.removeWhere((key, _) => !retainedKeys.contains(key));
    }
    _readingEntries = state.entries;
    final currentReading = current == null ? null : _cardReadingStates[entryKey(current, state.currentIndex)];
    final hideTopBar = canRead && !state.isSettlingFromEnd && currentReading?.showBack == true && !_showBackTopBar;

    final dailyLimitReached =
        studyInsights &&
        state.lifecycle is FeedEmpty &&
        ref.watch(dailyNewCardLimitReachedProvider).asData?.value == true;

    final adjustLimit = TextButton(
      style: ReadingLayout.inlineButtonStyle,
      onPressed: () =>
          Navigator.of(context).push(motionPageRoute<void>(context, builder: (_) => const LearningControlsScreen())),
      child: Text(strings.feedEmptyAdjustLimit),
    );

    final showFinished =
        studyInsights &&
        state.progress != null &&
        !state.discovering &&
        !state.loadingMore &&
        (state.lifecycle is FeedEnd || state.lifecycle is FeedEmpty);
    // 到达终点且答案都已上传后才读取，离开终点后释放，下次重新读取。
    final today = showFinished ? ref.watch(_studyTodayProvider).asData?.value : null;

    PracticeWord? wordOn(LearnCard card) => supportsPractice
        ? practiceWord(card, interface: strings.localeName, chosen: settings.practiceLanguages[card.deckId])
        : null;
    final selectedDeck = state.decks.where((deck) => deck.id == state.selectedDeckId).firstOrNull;
    // 给卡组选过语言，或学习页上有外语词，才显示入口；一个卡组里只有零星几张像外语时不算。
    var cards = [
      for (final entry in state.entries)
        if (entry is MixedLearningItem) entry.learning.card,
    ];
    // 打开时今天的已经学完，页面上没有卡片，就看看学过的。
    if (cards.isEmpty && showFinished && online && supportsPractice) {
      cards = ref.watch(_learnedCardsProvider(state.selectedDeckId)).asData?.value ?? const [];
    }
    final words = supportsPractice && !state.discovering ? cards.where((card) => wordOn(card) != null).length : 0;
    final hasWords =
        words > 0 &&
        (state.selectedDeckId == null ||
            settings.practiceLanguages.containsKey(state.selectedDeckId) ||
            words * 2 >= cards.length);
    final practise = hasWords ? () => unawaited(_practise(deckId: state.selectedDeckId, deck: selectedDeck)) : null;

    StudyFinished? finished({required bool active}) {
      final progress = state.progress;
      if (progress == null || state.discovering) return null;
      return StudyFinished(
        progress: progress,
        practised: state.source == FeedSource.practice,
        now: ref.read(clockProvider).nowUtc(),
        today: today,
        onPractise: active && online ? controller.practise : null,
        onStudy: active && online ? () => controller.selectDeck(state.selectedDeckId) : null,
        perDay: settings.reviewsPerDay,
        onWriteAndSay: active ? practise : null,
        onMore: active && online && settings.reviewsPerDay != null
            ? () {
                ref.read(extraReviewsProvider.notifier).add(settings.reviewsPerDay!);
                controller.retry();
              }
            : null,
      );
    }

    // 有学过或隔天再出现的卡片时说明今天已经学完；清单里没有卡片时仍按空清单处理。
    final progress = state.progress;
    final studied =
        state.source == FeedSource.practice ||
        (progress != null && (progress.practice > 0 || progress.later > 0 || progress.nextDueAt != null));
    final offerCommunity = visible && !dailyLimitReached && state.selectedDeckId == null;
    final canAddDecks = online && session?.user?.role != 'learner' && (session?.serverInfo.contentLifecycle ?? false);

    Widget textAction(String label, VoidCallback onPressed) =>
        TextButton(style: ReadingLayout.inlineButtonStyle, onPressed: onPressed, child: Text(label));

    Widget buildStudyContent({
      required bool compact,
      required Widget header,
      required Widget notices,
      required Widget Function(Widget) withHeader,
    }) => switch (state.lifecycle) {
      FeedIdle() || FeedLoading() => const StudyLoadingCard(),
      FeedError() => DeskCard(
        title: errorMessage ?? strings.genericError,
        children: [FilledButton(onPressed: controller.retry, child: Text(stringsOf(context).retry))],
      ),
      FeedEmpty() when state.discovering => DeskCard(
        title: strings.communityBrowseEmpty,
        children: [
          FilledButton(onPressed: () => controller.selectDeck(null), child: Text(strings.communityBrowseBack)),
          textAction(strings.controlsReload, controller.retry),
        ],
      ),
      FeedEmpty() when studied => DeskCard(
        title: dailyLimitReached
            ? strings.feedEmptyDailyLimit
            : finished(active: true)?.title(context) ?? strings.feedEnd,
        children: [
          ...?finished(active: true)?.rows(context),
          if (dailyLimitReached) adjustLimit,
          if (offerCommunity) textAction(strings.communityBrowse, _browseCommunity),
          textAction(strings.controlsReload, controller.retry),
        ],
      ),
      FeedEmpty() => DeskCard(
        title: dailyLimitReached
            ? strings.feedEmptyDailyLimit
            : offerCommunity
            ? strings.studyListEmpty
            : strings.contentEmpty,
        children: [
          // 只突出一个下一步：选现成的卡组，加入后马上能学；社区可能还是空的。
          if (dailyLimitReached) ...[
            FilledButton(onPressed: controller.retry, child: Text(strings.controlsReload)),
            adjustLimit,
            textAction(strings.contentTitle, _openContent),
          ] else ...[
            Wrap(
              spacing: ReadingLayout.gap,
              runSpacing: ReadingLayout.gap,
              children: [
                if (canAddDecks)
                  FilledButton(
                    key: const ValueKey('pick-starter'),
                    onPressed: _pickStarter,
                    child: _ButtonLabel(strings.contentStarter),
                  ),
                if (offerCommunity)
                  canAddDecks
                      ? OutlinedButton(onPressed: _browseCommunity, child: _ButtonLabel(strings.communityBrowse))
                      : FilledButton(onPressed: _browseCommunity, child: _ButtonLabel(strings.communityBrowse)),
                OutlinedButton(onPressed: _openContent, child: _ButtonLabel(strings.studyCreateOrImport)),
              ],
            ),
            textAction(strings.controlsReload, controller.retry),
          ],
          if (session?.accessToken != null) textAction(strings.communityAgent, () => _act(CommunityAction.agent)),
        ],
      ),
      _ => TikTokViewport(
        controller: _pageController,
        itemCount: state.entries.length + (state.hasEndCard ? 1 : 0),
        baseOffset: state.baseOffset,
        currentIndex: state.currentIndex,
        contextGeneration: viewportGeneration,
        chainInnerScrolls: studySelected && studyRoute?.isCurrent == true,
        pile: !compact && !reduceMotionOf(context),
        cardInset: compact ? 0 : CardActionBar.dockHeight(context) + DeskCard.margin.bottom,
        findChildIndexCallback: (key) {
          if (key == endKey) return state.hasEndCard ? state.entries.length : null;
          for (final (index, entry) in state.entries.indexed) {
            if (key == entryKey(entry, state.baseOffset + index)) return index;
          }
          return null;
        },
        onSwipeStarted: () => controller.onSwipeStarted(generation: viewportGeneration),
        onSettled: (index, velocity) => controller.onSwipeSettled(index, velocity, generation: viewportGeneration),
        onIdlePage: studySelected && studyRoute?.isCurrent == true
            ? (index) {
                if (_destination != MainDestination.study || studyRoute?.isCurrent != true) return;
                final entry = state.entries.elementAtOrNull(index - state.baseOffset);
                if (entry != null) controller.onStudyPageVisible(index, entry, generation: viewportGeneration);
              }
            : null,
        itemBuilder: (context, index) {
          final logicalIndex = index + state.baseOffset;
          final settled = logicalIndex == state.currentIndex && !state.isSettlingFromEnd;
          final active = settled && studySelected;
          if (logicalIndex == state.endIndex) {
            return KeyedSubtree(
              key: endKey,
              child: withHeader(
                FeedEndCard(
                  loading: state.loadingMore,
                  hasMore: state.prefetchHasMore,
                  error: state.audioInterrupted ? null : errorMessage,
                  finished: finished(active: active),
                  onLeaveDemo: active && state.demoMode ? () => confirmSignOut(context, ref) : null,
                  offline: state.offlineMode,
                  onRefresh: !active
                      ? null
                      : state.demoMode
                      ? controller.retry
                      : online && !state.loadingMore
                      ? controller.retryMore
                      : null,
                  onPrevious: active ? () => navigate(logicalIndex - 1) : null,
                ),
              ),
            );
          }
          final entry = state.entries[index];
          final previous = active && index > 0 ? () => navigate(logicalIndex - 1) : null;
          final hasNextPage = logicalIndex + 1 < state.endIndex || state.hasEndCard;
          final next = active && hasNextPage ? () => navigate(logicalIndex + 1) : null;
          void toggleTopBar() {
            setState(() => _showBackTopBar = !_showBackTopBar);
            if (_showBackTopBar && online) _deckPickerFocus.requestFocus();
          }

          if (entry case MixedCommunityPreview(:final preview)) {
            if (!visible) return const SizedBox.shrink();
            return KeyedSubtree(
              key: entryKey(entry, logicalIndex),
              child: CommunityPreviewCard(
                compact: compact,
                preview: preview,
                followed: subscriptions?.containsKey(preview.publicDeckId) ?? false,
                studyPrimary: previewPrimary(preview),
                studyHeader: compact ? null : header,
                studyNotices: compact ? null : notices,
                readingState: _cardReadingStates.putIfAbsent(entryKey(entry, logicalIndex), CardReadingState.new),
                onToggleTopBar: compact ? toggleTopBar : null,
                topBarShown: _showBackTopBar,
                onFlip: (_) {
                  if (compact) setState(() => _showBackTopBar = false);
                },
                active: settled,
                tabSelected: studySelected,
                onPrevious: previous,
                onNext: next,
                hasNextPage: hasNextPage,
                onReaderOpened: controller.openReader,
                canInteract: () => controller.canInteract(logicalIndex, generation: viewportGeneration),
                onReportCard: canReportCards ? _reportCard : null,
                onAction: (a) {
                  if (_destination == MainDestination.study) {
                    return _act(a, id: preview.publicDeckId, version: preview.publicVersion, preview: preview);
                  }
                },
              ),
            );
          }
          final item = (entry as MixedLearningItem).learning;
          final key = entryKey(entry, logicalIndex);
          final reportTarget = canReportCards ? item.communityReportTarget : null;
          final deck = state.decks.where((deck) => deck.id == item.card.deckId).firstOrNull;
          final word = wordOn(item.card);
          bool canUseAi() =>
              mounted &&
              _destination == MainDestination.study &&
              identical(session, ref.read(sessionProvider)) &&
              controller.canInteract(logicalIndex, generation: viewportGeneration);
          return LearnCardView(
            hasNextPage: hasNextPage,
            onReportCard: reportTarget == null ? null : () => _reportCard(reportTarget),
            onReaderOpened: controller.openReader,
            studySession: session,
            key: key,
            readingState: _cardReadingStates.putIfAbsent(key, CardReadingState.new),
            item: item,
            compact: compact,
            canInteract: () =>
                _destination == MainDestination.study &&
                controller.canInteract(logicalIndex, generation: viewportGeneration),
            isActive: settled,
            isFavorite:
                favoriteStates[item.card.id]?.starred ?? state.favorites.contains(controller.favoriteSlot(item)),
            muted: settings.muted,
            pronunciationActive: studySelected && state.lifecycle is FeedPlaying,
            pronunciationVisit: settled && state.lifecycle is FeedPlaying ? controller.pronunciationVisit : null,
            // 没有朗读和音乐的卡片只在发音时短暂占用音频。
            studyAudio: online && controller.playsSound(item)
                ? (speak) => controller.pronounce(logicalIndex, viewportGeneration, speak)
                : null,
            buffering: active && state.buffering,
            positionStream: active ? controller.ttsPositionStream : null,
            onDoubleTap: () => controller.onDoubleTap(logicalIndex, generation: viewportGeneration),
            studyHeader: compact ? null : header,
            studyNotices: compact ? null : notices,
            onFlip: (toBack) {
              if (compact) setState(() => _showBackTopBar = false);
              controller.onFlipped(logicalIndex, toBack: toBack, generation: viewportGeneration);
            },
            onToggleTopBar: compact ? toggleTopBar : null,
            topBarShown: _showBackTopBar,
            onLongPress: online
                ? () {
                    if (!canUseAi()) return;
                    controller.onLongPress(logicalIndex, generation: viewportGeneration);
                    showDeepExplainDrawer(context, item.card, deck: deck);
                  }
                : null,
            explanationLabel: phoneAi ? strings.byoAiExplain : null,
            onRecallFailed: studyInsights || state.demoMode
                ? (failed) => controller.onRecallFailed(logicalIndex, failed, generation: viewportGeneration)
                : null,
            onUndoAnswer: state.undo?.index == logicalIndex - 1
                ? () async {
                    final index = await controller.undoAnswer(generation: viewportGeneration);
                    if (index != null && mounted) navigate(index);
                  }
                : null,
            onCheckSentence: studyTasks && studyLanguage(item.card, deck) != null
                ? () async {
                    if (!canUseAi()) return;
                    final sentence = await showStudySentenceDialog(context);
                    if (sentence == null || !context.mounted || !canUseAi()) return;
                    await showDeepExplainDrawer(context, item.card, deck: deck, sentence: sentence);
                  }
                : null,
            onWriteWord: word == null
                ? null
                : () => unawaited(_holdStudy(() => openPracticeRound(context, PracticeKind.dictation, [word]))),
            onSayWord: word == null
                ? null
                : () => unawaited(_holdStudy(() => openPracticeRound(context, PracticeKind.speaking, [word]))),
            // 两面都是同一种文字又没有注明语言，例如英语和西班牙语，要学习者选一下。
            onPractise: word == null && deck != null && supportsPractice && mayBeWord(item.card, strings.localeName)
                ? () => unawaited(_practise(deckId: deck.id, deck: deck))
                : null,
            onEdit:
                online &&
                    session?.user?.role != 'learner' &&
                    session?.mode != ConnectionMode.demo &&
                    (session?.serverInfo.contentLifecycle ?? false)
                ? () {
                    if (controller.canInteract(logicalIndex, generation: viewportGeneration)) {
                      unawaited(_openContent(card: item.card));
                    }
                  }
                : null,
            onHide: () async {
              if (!controller.canInteract(logicalIndex, generation: viewportGeneration)) return;
              if (!online ||
                  (state.provenance is! Live<FeedPage> && !controller.isStartupItem(item)) ||
                  state.offlineMode ||
                  state.demoMode ||
                  !supportsLearningControls(ref.read(sessionProvider))) {
                ScaffoldMessenger.of(context).showMotionSnackBar(
                  SnackBar(content: LocalizedText((s) => s.controlsUnavailable)),
                  tone: MessageTone.error,
                  above: CardActionBar.dockHeight(context),
                );
                return;
              }
              final choice = await showChoiceSheet<String>(
                context,
                title: strings.hideChoice,
                selected: null,
                options: [
                  SheetOption('bury', strings.buryCard, hint: strings.buryCardHint, icon: Icons.schedule),
                  SheetOption(
                    'suspend',
                    strings.suspendCard,
                    hint: strings.suspendCardHint,
                    icon: Icons.visibility_off_outlined,
                  ),
                ],
              );
              final action = choice?.value;
              if (action == null || !mounted || !controller.canInteract(logicalIndex, generation: viewportGeneration)) {
                return;
              }
              try {
                await controller.hideCard(item.card.id, action, generation: viewportGeneration);
              } catch (_) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showMotionSnackBar(
                    SnackBar(content: LocalizedText((s) => s.controlsUnsaved)),
                    tone: MessageTone.error,
                    above: CardActionBar.dockHeight(context),
                  );
                }
              }
            },
            onToggleMute: () => ref.read(settingsProvider.notifier).setMuted(!settings.muted),
            onReplay: () {
              if (controller.canInteract(logicalIndex, generation: viewportGeneration)) controller.replay();
            },
            onPrevious: previous,
            onNext: next,
          );
        },
      ),
    };

    final canShowStudy = canRead && (!offline || state.entries.isNotEmpty);
    Widget buildUnavailableBody() {
      if (access == StudyAccess.checking) return const StudyLoadingCard();
      return DeskCard(
        title: offline ? strings.localLearningEmpty : strings.startupPolicyUnavailable,
        children: [FilledButton(onPressed: retryStartup, child: Text(strings.retry))],
      );
    }

    final study = Scaffold(
      backgroundColor: Paper.desk,
      // 解析面板自行处理键盘边距，底层卡片保持完整视口。
      resizeToAvoidBottomInset: false,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final window = MediaQuery.sizeOf(context);
            final compact = window.width > window.height && window.height < 480;
            final updateNotice = sourceUpdate?.call(compact: compact);
            final statusIcon = offline ? Icons.cloud_off : Icons.cloud_outlined;
            final statusDetails = [?statusLabel, if (cachedAt != null) strings.cachedAt(cachedAt)].join(' · ');
            final statusRetry = access != StudyAccess.checking && (offline || !state.prefetchHasMore)
                ? retryStartup
                : null;
            final debugAvailable = ref.watch(debugHudAvailableProvider);
            void openDecks() => _openDeckPicker(context, controller);
            void openStats() => showStatsAndStarredSheet(context, deckId: state.selectedDeckId);
            void toggleDebugHud() => ref.read(settingsProvider.notifier).setShowDebugHud(!settings.showDebugHud);
            final header = FeedHeader(
              deck: state.discovering
                  ? strings.communityTitle
                  : shortDeckTitle(
                      context,
                      state.selectedDeckTitle ??
                          (state.selectedDeckId == null ? strings.allDecks : strings.communityDeck),
                    ),
              left: state.studyLeft,
              selectDeck: online ? openDecks : null,
              deckFocusNode: compact ? _deckPickerFocus : null,
              compact: compact,
              practise: practise,
              stats: online ? openStats : null,
              trailing: compact && (statusLabel != null || updateNotice != null)
                  ? Row(
                      spacing: ReadingLayout.gap,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (statusLabel != null)
                          IconButton(
                            key: const ValueKey('study-status'),
                            style: ReadingLayout.buttonStyle,
                            tooltip: statusDetails,
                            onPressed: statusRetry,
                            icon: Icon(statusIcon),
                          ),
                        ?updateNotice,
                      ],
                    )
                  : null,
              menu: [
                if (debugAvailable)
                  (strings.debugHud, Icons.bug_report_outlined, toggleDebugHud, const ValueKey('debug-hud-button')),
              ],
            );
            // 静音时没有可继续的声音；打开面板时的暂停会自己恢复，不提示，免得后面的卡片跳动。
            final canResumeSound =
                current is MixedLearningItem &&
                state.lifecycle is FeedPaused &&
                !settings.muted &&
                studyRoute?.isCurrent == true;
            // 页内还没学的几张也算在内，和标题栏的剩余张数一致。
            var waiting = (reviews: state.progress?.due ?? 0, fresh: state.progress?.fresh ?? 0);
            for (final entry in state.entries.skip(state.currentIndex - state.baseOffset)) {
              if (entry is! MixedLearningItem) continue;
              final fresh = entry.learning.reason == FeedReason.new_;
              waiting = (reviews: waiting.reviews + (fresh ? 0 : 1), fresh: waiting.fresh + (fresh ? 1 : 0));
            }
            // 横屏时卡片本来就矮，提示等转回竖屏再出现。
            final tip =
                !compact &&
                    online &&
                    state.source == FeedSource.study &&
                    state.entries.isNotEmpty &&
                    session?.serverInfo.supportsReviewPortions == true
                ? chooseStudyTip(
                    waiting: waiting,
                    lastReviewAt: state.progress?.lastReviewAt,
                    settings: settings,
                    guideWanted: ref.watch(studyGuideWantedProvider),
                    now: ref.read(clockProvider).nowUtc(),
                  )
                : null;
            final feedbackWidgets = <Widget>[
              if (state.demoMode) Text(strings.demoModeBadge),
              if (canResumeSound && !state.audioInterrupted)
                TextButton.icon(
                  style: ReadingLayout.compactButtonStyle,
                  onPressed: controller.resumeAudio,
                  icon: const Icon(Icons.volume_up_outlined, size: 18),
                  label: Text(strings.resumeAudio),
                ),
              if (state.baseOffset > 0 && state.currentIndex == state.baseOffset) Text(strings.oldestHistory),
              if (state.provenance case Live<FeedPage>(persistenceFailure: Failed<void>()))
                Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(strings.snapshotSaveFailed),
                    TextButton(onPressed: controller.retry, child: Text(strings.retry)),
                  ],
                ),
              if (state.entries.isNotEmpty &&
                  errorMessage != null &&
                  (state.lifecycle is! FeedEnd || state.audioInterrupted))
                Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(errorMessage),
                    TextButton(
                      onPressed: state.audioInterrupted ? controller.resumeAudio : controller.retryMore,
                      child: Text(state.audioInterrupted ? strings.resumeAudio : strings.retry),
                    ),
                  ],
                ),
              if (tip != null)
                StudyTipNotice(
                  tip: tip,
                  waiting: waiting,
                  hold: _holdStudy,
                  onPace: () {
                    if (mounted) controller.retry();
                  },
                ),
              if (debugAvailable && settings.showDebugHud) const _DebugHudOverlay(),
            ];
            final notices = Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!compact && statusLabel != null)
                  SizedBox(
                    height: statusRetry == null ? 40 : 48,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: ReadingLayout.faceInset),
                      child: Align(
                        alignment: AlignmentDirectional.topStart,
                        child: Semantics(
                          key: const ValueKey('study-status'),
                          liveRegion: true,
                          child: Tooltip(
                            message: statusDetails,
                            excludeFromSemantics: true,
                            child: statusRetry == null
                                ? Chip(
                                    visualDensity: VisualDensity.compact,
                                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                    avatar: Icon(statusIcon),
                                    label: Text(statusDetails, maxLines: 1, overflow: TextOverflow.ellipsis),
                                  )
                                : ActionChip(
                                    avatar: Icon(statusIcon),
                                    label: Text(statusDetails, maxLines: 1, overflow: TextOverflow.ellipsis),
                                    onPressed: statusRetry,
                                  ),
                          ),
                        ),
                      ),
                    ),
                  ),
                if (!compact && updateNotice != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(Paper.deskMargin, 0, Paper.deskMargin, ReadingLayout.gap),
                    child: updateNotice,
                  ),
                if (feedbackWidgets.isNotEmpty)
                  ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: constraints.maxHeight * ReadingLayout.maxChromeFraction),
                    child: SingleChildScrollView(
                      child: FocusTraversalGroup(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: Paper.deskMargin, vertical: 4),
                          child: Column(children: feedbackWidgets),
                        ),
                      ),
                    ),
                  ),
              ],
            );
            final hasPages =
                canShowStudy &&
                state.lifecycle is! FeedIdle &&
                state.lifecycle is! FeedLoading &&
                state.lifecycle is! FeedError &&
                state.lifecycle is! FeedEmpty;
            Widget withHeader(Widget child) => compact
                ? child
                : Column(
                    children: [
                      PileFixed(child: header),
                      PileFixed(child: notices),
                      Expanded(child: PileCard(child: child)),
                    ],
                  );
            final body = canShowStudy
                ? buildStudyContent(compact: compact, header: header, notices: notices, withHeader: withHeader)
                : buildUnavailableBody();
            if (!compact && hasPages) return body;
            return Column(
              children: [
                _StudyTopBar(
                  hidden: compact && hideTopBar,
                  onFullyShown: currentReading?.restoreFrontOffsetAfterLayout,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [header, notices]),
                ),
                Expanded(child: body),
              ],
            );
          },
        ),
      ),
    );
    final profile = ProfileTab(
      active: _destination == MainDestination.profile && online,
      onLibrary: !online
          ? null
          : () => Navigator.of(context).push(
              motionPageRoute<void>(
                context,
                builder: (_) => LibraryScreen(onReaderOpened: controller.openReader, onOpenContent: _openContent),
              ),
            ),
      onContent: !online ? null : _openContent,
      onPublish: online && ref.watch(communityAccountProvider) && {'owner', 'admin'}.contains(session?.user?.role)
          ? () => _act(CommunityAction.publish)
          : null,
    );
    return PopScope<void>(
      canPop: _destination == MainDestination.study,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_destination == MainDestination.community && ref.read(catalogSelectionProvider) != null) {
          return ref.read(catalogSelectionProvider.notifier).clear();
        }
        _selectDestination(MainDestination.study);
      },
      child: Scaffold(
        backgroundColor: Paper.desk,
        resizeToAvoidBottomInset: false,
        body: IndexedStack(
          index: _destination.index,
          children: [
            ExcludeFocus(
              excluding: !studySelected,
              child: TickerMode(enabled: studySelected, child: study),
            ),
            if (_catalogVisited && visible)
              CommunityCatalogScreen(
                embedded: true,
                observedCopies: observedCopies,
                onBrowse: session?.serverInfo.supportsStudyList == true ? _browseCommunity : null,
                onPickStarter: canAddDecks ? _pickStarter : null,
                onContinue: (deckId) {
                  if (deckId != ref.read(feedControllerProvider).selectedDeckId) _studyStale = false;
                  controller.selectDeck(deckId);
                  _selectDestination(MainDestination.study);
                },
              )
            // 只在打开社区页时才查原因，学习页启动时不为它发请求。
            else if (_destination == MainDestination.community)
              const CommunityClosed()
            else
              const SizedBox.shrink(),
            profile,
          ],
        ),
        bottomNavigationBar: MainNavigation(selected: _destination, onSelected: _selectDestination),
      ),
    );
  }
}

class _StudyTopBar extends StatelessWidget {
  const _StudyTopBar({required this.hidden, required this.onFullyShown, required this.child});

  final bool hidden;
  final VoidCallback? onFullyShown;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = reduceMotionOf(context);
    final fraction = hidden ? 0.0 : 1.0;
    return TweenAnimationBuilder<double>(
      key: ValueKey(reduceMotion),
      tween: Tween(begin: fraction, end: fraction),
      duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 200),
      curve: const Cubic(0.2, 0, 0, 1),
      // 顶栏收起时立即退出触控、读屏和键盘焦点顺序。
      child: IgnorePointer(
        ignoring: hidden,
        child: ExcludeSemantics(
          excluding: hidden,
          child: ExcludeFocus(excluding: hidden, child: child),
        ),
      ),
      builder: (context, height, child) {
        if (height == 1 && !hidden) onFullyShown?.call();
        if (height == 0) return const SizedBox.shrink();
        return ClipRect(
          child: Align(alignment: Alignment.bottomCenter, heightFactor: height, child: child),
        );
      },
    );
  }
}

/// 今天的复习次数和连续天数，只在学完时读取。
final _studyTodayProvider = FutureProvider.autoDispose<StudyToday?>((ref) async {
  final activity = await ref
      .watch(apiProvider)
      ?.learningActivity(LearningActivityQuery(days: 1, utcOffsetMinutes: DateTime.now().timeZoneOffset.inMinutes));
  if (activity == null || activity.reviews.isEmpty) return null;
  return (reviews: activity.reviews.last.count, streakDays: activity.streakDays);
}, retry: (_, _) => null);

/// 几张学过的卡片，用来判断卡组里有没有外语词。
final _learnedCardsProvider = FutureProvider.autoDispose.family<List<LearnCard>, String?>((ref, deckId) async {
  final result = await ref.watch(feedRepositoryProvider).fetchPractice(deckId: deckId, limit: 10);
  return switch (result) {
    RepositoryData<FeedPage>(:final value) => [for (final item in value.items) item.card],
    _ => const [],
  };
}, retry: (_, _) => null);

final _observedCommunityCopiesProvider = Provider.autoDispose<Map<String, CommunityCopy>>((ref) {
  final entries = ref.watch(feedControllerProvider.select((state) => state.entries));
  final copies = <String, CommunityCopy>{};
  for (final entry in entries.whereType<MixedLearningItem>()) {
    final card = entry.learning.card;
    final source = cardCommunityOrigin(card);
    if (source != null && source.publicVersion > (copies[source.publicDeckId]?.version ?? 0)) {
      copies[source.publicDeckId] = (deckId: card.deckId, version: source.publicVersion);
    }
  }
  return copies;
});

class _DebugHudOverlay extends ConsumerWidget {
  const _DebugHudOverlay();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(feedControllerProvider);
    final controller = ref.read(feedControllerProvider.notifier);
    final clock = ref.watch(clockProvider);
    final uploader = ref.watch(feedbackUploaderProvider);
    final nowMs = clock.monotonicMs();
    final duckGain = controller.mixer.ducking.gainAt(nowMs);
    final bgmVol = controller.mixer.currentBgmVolume();
    final ring = controller.prefetch;

    return IgnorePointer(
      child: Container(
        key: const ValueKey('debug-hud-overlay'),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.72),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Theme.of(context).colorScheme.secondary.withValues(alpha: 0.45)),
        ),
        child: DefaultTextStyle(
          style: const TextStyle(fontSize: 11, fontFamily: 'monospace', color: Colors.white),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(stringsOf(context).hudAudio(state.lifecycle.runtimeType.toString(), duckGain, bgmVol)),
              Text(
                stringsOf(context)
                    .hudPrefetch(ring.windowBefore, ring.windowAfter, ring.residentShas.length, state.stats.hitRate),
              ),
              Text(stringsOf(context).hudFeedback(uploader.pendingCount, state.emittedFeedback)),
            ],
          ),
        ),
      ),
    );
  }
}

/// 大字号时按钮文字可能换行，居中并留出上下边距。
class _ButtonLabel extends StatelessWidget {
  const _ButtonLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Text(text, textAlign: TextAlign.center),
  );
}
