/// 信息流页面：全屏刷卡主界面（含顶部卡组筛选、统计与重点库抽屉、实时调试 HUD）。
library;

/// 信息流页面。

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors.dart';
import '../../domain/domain.dart';
import '../../engine/lifecycle/feed_lifecycle.dart';
import '../accessibility/motion.dart';
import '../account/profile_tab.dart';
import '../community/catalog_screen.dart';
import '../community/community_common.dart';
import '../community/community_navigation.dart';
import '../community/community_providers.dart';
import '../community/preference_tile.dart';
import '../community/preview_card.dart';
import '../content/content_screen.dart';
import '../l10n/localization.dart';
import '../layout/deck_labels.dart';
import '../layout/main_navigation.dart';
import '../layout/reading_layout.dart';
import '../layout/screen_list.dart';
import '../library/library_screen.dart';
import '../privacy/local_recovery_access.dart';
import '../privacy/privacy_controller.dart';
import '../providers.dart';
import '../settings/learning_controls_screen.dart';
import 'feed_controller.dart';
import 'widgets/card_view.dart';
import 'widgets/community_update_banner.dart';
import 'widgets/deck_picker.dart';
import 'widgets/deep_explain_drawer.dart';
import 'widgets/feed_end_card.dart';
import 'widgets/feed_header.dart';
import 'widgets/stats_starred_sheet.dart';
import 'widgets/study_loading_card.dart';
import 'widgets/tiktok_viewport.dart';

class FeedScreen extends ConsumerStatefulWidget {
  /// 构造。
  const FeedScreen({super.key});

  @override
  ConsumerState<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends ConsumerState<FeedScreen> {
  final PageController _pageController = PageController();
  late final AppLifecycleListener _lifecycle;
  bool _started = false;
  bool _openingLive = false;
  bool _onlineStarted = false;
  bool _mixed = false;
  bool _acting = false;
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
      _mixed = ref.read(communityVisibleProvider);
      _onlineStarted = true;
      ref.read(feedControllerProvider.notifier).loadStartupPage();
      final intent = ref.read(pendingCommunityIntentProvider.notifier).take();
      if (intent != null && session?.baseUrl == intent.server && ref.read(communityAccountProvider)) {
        await _act(intent.action, id: intent.deckId, version: intent.version);
      }
    } finally {
      _openingLive = false;
    }
  }

  Future<void> _act(CommunityAction action, {String? id, int? version}) =>
      _holdStudy(() => communityAction(context, ref, action, id: id, version: version));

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
    super.dispose();
  }

  Future<void> _openDeckPicker(BuildContext context, FeedController controller) async {
    final release = controller.openReader();
    try {
      await showModalBottomSheet<void>(
        context: context,
        sheetAnimationStyle: motionStyleOf(context),
        backgroundColor: Theme.of(context).colorScheme.surface,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => DeckPicker(controller: controller),
      );
    } finally {
      release();
    }
  }

  Future<void> _openContent({LearnCard? card}) async {
    final session = ref.read(sessionProvider);
    ref.read(feedControllerProvider.notifier).stop();
    final selectedDeck = await Navigator.of(context)
        .push<String>(motionPageRoute<String>(context, builder: (_) => ContentScreen(initialCard: card)));
    if (mounted && identical(ref.read(sessionProvider), session)) {
      final controller = ref.read(feedControllerProvider.notifier);
      if (selectedDeck != null) _selectDestination(MainDestination.study);
      if (selectedDeck != null && selectedDeck != ref.read(feedControllerProvider).selectedDeckId) {
        controller.selectDeck(selectedDeck);
      } else {
        controller.start();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = stringsOf(context);
    // 朗读循环和预加载统计分别由字幕和调试面板订阅。
    ref.watch(
      feedControllerProvider.select(
        (s) => (
          s.entries,
          s.decks,
          s.selectedDeckId,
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
          s.isSettlingFromEnd,
          s.buffering,
        ),
      ),
    );
    final state = ref.read(feedControllerProvider);
    final controller = ref.read(feedControllerProvider.notifier);
    final settings = ref.watch(settingsProvider);
    final session = ref.watch(sessionProvider);
    final access = ref.watch(studyAccessProvider);
    final online = access == StudyAccess.confirmed;
    final canRead = ref.watch(studyReadingAllowedProvider);
    final snapshotDate = controller.currentSnapshotDate;
    final cachedAt = snapshotDate ?? (state.provenance is Cached<FeedPage> ? state.provenance?.acquiredAt : null);
    final offline =
        access == StudyAccess.offline ||
        state.offlineMode ||
        (state.provenance == null && state.error is NetworkException);
    final statusLabel = offline
        ? strings.offlineModeBadge
        : cachedAt == null || !canRead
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
    final origin = visible && studySelected && current is MixedLearningItem
        ? cardCommunityOrigin(current.learning.card)
        : null;
    final subscriptionState = visible && (origin != null || current is MixedCommunityPreview)
        ? ref.watch(subscriptionsProvider)
        : null;
    final subscriptions = subscriptionState?.asData?.value;
    final observedCopies = visible && (_catalogVisited || origin != null)
        ? ref.watch(_observedCommunityCopiesProvider)
        : const <String, CommunityCopy>{};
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
      if (!_openingLive && canRefresh() && _mixed != next) {
        _mixed = next;
        controller.retry();
      }
    });
    ref.listen(communityRevisionProvider, (_, _) {
      if (canRefresh()) {
        controller.retry();
        controller.loadDecks();
      }
    });
    final viewportGeneration = controller.viewportGeneration;
    final favoriteStates = ref.watch(favoriteStatesProvider);
    final errorMessage = state.audioInterrupted
        ? strings.audioInterrupted
        : (state.error == null ? null : localizedError(strings, state.error!));

    void navigate(int index) {
      if (!_pageController.hasClients || controller.viewportGeneration != viewportGeneration) return;
      if (index < state.baseOffset || index >= state.endIndex + (state.hasEndCard ? 1 : 0)) return;
      controller.onSwipeStarted(generation: viewportGeneration);
      _pageController.jumpToPage(index - state.baseOffset);
    }

    final endKey = ValueKey('end-$viewportGeneration');
    Key entryKey(MixedFeedItem entry, int logicalIndex) => switch (entry) {
      MixedLearningItem(:final learning) => ValueKey(('card', viewportGeneration, controller.favoriteSlot(learning))),
      MixedCommunityPreview() => ValueKey(('preview', viewportGeneration, logicalIndex)),
    };

    Widget buildStudyContent({required bool compact}) => switch (state.lifecycle) {
      FeedIdle() || FeedLoading() => const StudyLoadingCard(),
      FeedError() => _CenteredMessage(
        text: errorMessage ?? strings.genericError,
        action: FilledButton(onPressed: controller.retry, child: Text(stringsOf(context).retry)),
      ),
      FeedEmpty() => _CenteredMessage(
        text: stringsOf(context).contentEmpty,
        action: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FilledButton(onPressed: controller.retry, child: Text(stringsOf(context).controlsReload)),
            if (session?.accessToken != null)
              TextButton(onPressed: () => _act(CommunityAction.agent), child: Text(strings.communityAgent)),
            TextButton(onPressed: _openContent, child: Text(stringsOf(context).contentTitle)),
          ],
        ),
      ),
      _ => TikTokViewport(
        controller: _pageController,
        itemCount: state.entries.length + (state.hasEndCard ? 1 : 0),
        baseOffset: state.baseOffset,
        currentIndex: state.currentIndex,
        contextGeneration: viewportGeneration,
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
            return FeedEndCard(
              key: endKey,
              loading: state.loadingMore,
              hasMore: state.prefetchHasMore,
              error: state.audioInterrupted ? null : errorMessage,
              onRefresh: active && online && !state.loadingMore ? controller.retryMore : null,
              onPrevious: active ? () => navigate(logicalIndex - 1) : null,
            );
          }
          final entry = state.entries[index];
          final previous = active && index > 0 ? () => navigate(logicalIndex - 1) : null;
          final next = active && (logicalIndex + 1 < state.endIndex || state.hasEndCard)
              ? () => navigate(logicalIndex + 1)
              : null;
          if (entry case MixedCommunityPreview(:final preview)) {
            if (!visible) return const SizedBox.shrink();
            return CommunityPreviewCard(
              key: entryKey(entry, logicalIndex),
              compact: compact,
              preview: preview,
              followed: subscriptions?.containsKey(preview.publicDeckId) ?? false,
              newVersion: subscriptions?[preview.publicDeckId]?.hasNewVersion ?? false,
              active: settled,
              tabSelected: studySelected,
              onPrevious: previous,
              onNext: next,
              onReaderOpened: controller.openReader,
              canInteract: () => controller.canInteract(logicalIndex, generation: viewportGeneration),
              onAction: (a) {
                if (_destination == MainDestination.study) {
                  _act(a, id: preview.publicDeckId, version: preview.publicVersion);
                }
              },
            );
          }
          final item = (entry as MixedLearningItem).learning;
          return LearnCardView(
            onReaderOpened: controller.openReader,
            studySession: session,
            key: entryKey(entry, logicalIndex),
            item: item,
            compact: compact,
            canInteract: () =>
                _destination == MainDestination.study &&
                controller.canInteract(logicalIndex, generation: viewportGeneration),
            isActive: settled,
            isFavorite:
                favoriteStates[item.card.id]?.starred ?? state.favorites.contains(controller.favoriteSlot(item)),
            muted: settings.muted,
            buffering: active && state.buffering,
            positionStream: active ? controller.ttsPositionStream : null,
            onDoubleTap: () => controller.onDoubleTap(logicalIndex, generation: viewportGeneration),
            onFlip: (toBack) => controller.onFlipped(logicalIndex, toBack: toBack, generation: viewportGeneration),
            onLongPress: online
                ? () {
                    if (!controller.canInteract(logicalIndex, generation: viewportGeneration)) return;
                    controller.onLongPress(logicalIndex, generation: viewportGeneration);
                    showDeepExplainDrawer(context, item.card);
                  }
                : null,
            onHide: () async {
              if (!controller.canInteract(logicalIndex, generation: viewportGeneration)) return;
              if (!online ||
                  (state.provenance is! Live<FeedPage> && !controller.isStartupItem(item)) ||
                  state.offlineMode ||
                  state.demoMode ||
                  !supportsLearningControls(ref.read(sessionProvider))) {
                ScaffoldMessenger.of(context)
                    .showMotionSnackBar(SnackBar(content: LocalizedText((s) => s.controlsUnavailable)));
                return;
              }
              final action = await showDialog<String>(
                context: context,
                animationStyle: motionStyleOf(context),
                builder: (context) => AlertDialog(
                  scrollable: true,
                  title: LocalizedText((s) => s.hideChoice),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(context, 'suspend'),
                        child: LocalizedText((s) => s.suspendCard),
                      ),
                      TextButton(
                        onPressed: () => Navigator.pop(context, 'bury'),
                        child: LocalizedText((s) => s.buryCard),
                      ),
                    ],
                  ),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(context), child: LocalizedText((s) => s.controlsCancel)),
                  ],
                ),
              );
              if (action == null || !mounted || !controller.canInteract(logicalIndex, generation: viewportGeneration)) {
                return;
              }
              try {
                await controller.hideCard(item.card.id, action, generation: viewportGeneration);
              } catch (_) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context)
                      .showMotionSnackBar(SnackBar(content: LocalizedText((s) => s.controlsUnsaved)));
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

    Widget buildBody({required bool compact}) {
      if (canRead && (!offline || state.entries.isNotEmpty)) return buildStudyContent(compact: compact);
      if (access == StudyAccess.checking) return const StudyLoadingCard();
      return _CenteredMessage(
        text: offline ? strings.localLearningEmpty : strings.startupPolicyUnavailable,
        action: FilledButton(onPressed: retryStartup, child: Text(strings.retry)),
      );
    }

    final study = Scaffold(
      backgroundColor: Colors.transparent,
      // 解析面板自行处理键盘边距，底层卡片保持完整视口。
      resizeToAvoidBottomInset: false,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            // 短窗口把更新入口和卡片操作移到横向空间。
            final compact = constraints.maxHeight <= 300;
            final updateNotice = sourceUpdate?.call(compact: compact);
            final reserveUpdate = ref.watch(communityAccountProvider) || visible;
            final reserveStatus = session?.mode != ConnectionMode.demo;
            final headerNotices = compact || !reserveUpdate;
            final statusIcon = offline ? Icons.cloud_off : Icons.cloud_outlined;
            final statusDetails = [?statusLabel, if (cachedAt != null) strings.cachedAt(cachedAt)].join(' · ');
            final statusRetry = access != StudyAccess.checking && (offline || !state.prefetchHasMore)
                ? retryStartup
                : null;
            final statusButton = statusLabel == null
                ? null
                : IconButton(
                    key: const ValueKey('study-status'),
                    style: ReadingLayout.buttonStyle,
                    tooltip: statusDetails,
                    onPressed: statusRetry,
                    icon: Icon(statusIcon),
                  );
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: FeedHeader(
                    brand: strings.appName,
                    deck: shortDeckTitle(context, state.selectedDeckTitle ?? strings.allDecks),
                    selectDeck: online ? () => _openDeckPicker(context, controller) : null,
                    stats: online ? () => showStatsAndStarredSheet(context, deckId: state.selectedDeckId) : null,
                    trailing: headerNotices && (reserveStatus || reserveUpdate)
                        ? Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (reserveStatus) SizedBox(width: 48, child: statusButton),
                              if (reserveUpdate) SizedBox(width: 48, child: updateNotice),
                            ],
                          )
                        : null,
                    menu: [
                      if (ref.watch(debugHudAvailableProvider))
                        (
                          strings.debugHud,
                          Icons.bug_report_outlined,
                          () => ref.read(settingsProvider.notifier).setShowDebugHud(!settings.showDebugHud),
                          const ValueKey('debug-hud-button'),
                        ),
                    ],
                  ),
                ),
                if (!headerNotices)
                  SizedBox(
                    height: 56,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: updateNotice == null
                          ? Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: statusLabel == null
                                  ? null
                                  : Semantics(
                                      liveRegion: true,
                                      child: Tooltip(
                                        message: statusDetails,
                                        excludeFromSemantics: true,
                                        child: ActionChip(
                                          key: const ValueKey('study-status'),
                                          avatar: Icon(statusIcon),
                                          label: Text(statusDetails, maxLines: 1, overflow: TextOverflow.ellipsis),
                                          onPressed: statusRetry,
                                        ),
                                      ),
                                    ),
                            )
                          : Row(
                              spacing: ReadingLayout.gap,
                              children: [
                                ?statusButton,
                                Expanded(child: updateNotice),
                              ],
                            ),
                    ),
                  ),
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: constraints.maxHeight * ReadingLayout.maxChromeFraction),
                  child: SingleChildScrollView(
                    child: FocusTraversalGroup(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (state.demoMode) Text(strings.demoModeBadge),
                            if (current is MixedLearningItem &&
                                state.lifecycle is FeedPaused &&
                                !state.audioInterrupted)
                              TextButton(onPressed: controller.resumeAudio, child: Text(strings.resumeAudio)),
                            if (state.baseOffset > 0 && state.currentIndex == state.baseOffset)
                              Text(strings.oldestHistory),
                            if (state.provenance case Live<FeedPage>(persistenceFailure: Failed<void>()))
                              Wrap(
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
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(errorMessage),
                                  TextButton(
                                    onPressed: state.audioInterrupted ? controller.resumeAudio : controller.retryMore,
                                    child: Text(state.audioInterrupted ? strings.resumeAudio : strings.retry),
                                  ),
                                ],
                              ),
                            if (ref.watch(debugHudAvailableProvider) && settings.showDebugHud) const _DebugHudOverlay(),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Expanded(child: buildBody(compact: compact)),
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
              motionPageRoute<void>(context, builder: (_) => LibraryScreen(onReaderOpened: controller.openReader)),
            ),
      onContent: !online
          ? null
          : () => _openContent(
              card: switch (state.entries.elementAtOrNull(state.currentIndex - state.baseOffset)) {
                MixedLearningItem(:final learning) => learning.card,
                _ => null,
              },
            ),
      onPublish: online && ref.watch(communityAccountProvider) && {'owner', 'admin'}.contains(session?.user?.role)
          ? () => _act(CommunityAction.publish)
          : null,
    );
    return PopScope<void>(
      canPop: _destination == MainDestination.study,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _selectDestination(MainDestination.study);
      },
      child: Scaffold(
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
                onContinue: (deckId) {
                  controller.selectDeck(deckId);
                  _selectDestination(MainDestination.study);
                },
              )
            else
              Scaffold(
                appBar: ReadingLayout.appBar(context, title: strings.communityTitle),
                body: ScreenList(
                  children: [
                    Text(ref.watch(communityAccountProvider) ? strings.communityOwnHint : strings.navUnavailable),
                    if (online && ref.watch(communityAccountProvider)) const CommunityPreferenceTile(),
                  ],
                ),
              ),
            profile,
          ],
        ),
        bottomNavigationBar: MainNavigation(selected: _destination, onSelected: _selectDestination),
      ),
    );
  }
}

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

class _CenteredMessage extends StatelessWidget {
  const _CenteredMessage({required this.text, this.action});

  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
            if (action != null) ...[const SizedBox(height: 16), action!],
          ],
        ),
      ),
    );
  }
}
