/// 信息流页面：全屏刷卡主界面（含顶部卡组筛选、统计与重点库抽屉、实时调试 HUD）。
library;

/// 信息流页面。

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/domain.dart';
import '../../engine/lifecycle/feed_lifecycle.dart';
import '../accessibility/motion.dart';
import '../brand_mark.dart';
import '../content/content_screen.dart';
import '../l10n/localization.dart';
import '../layout/reading_layout.dart';
import '../library/library_screen.dart';
import '../providers.dart';
import '../settings/learning_controls_screen.dart';
import '../settings/settings_screen.dart';
import 'feed_controller.dart';
import 'widgets/card_view.dart';
import 'widgets/deep_explain_drawer.dart';
import 'widgets/stats_starred_sheet.dart';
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

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onStateChange: _onAppLifecycle);
    // 首帧之后再启动，避免在构建期间修改 Provider 状态
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(feedControllerProvider.notifier).start();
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
        controller.onAppResumed();
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        break;
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _openDeckPicker(BuildContext context, FeedController controller) async {
    await showModalBottomSheet<void>(
      context: context,
      sheetAnimationStyle: reduceMotionOf(context) ? AnimationStyle.noAnimation : null,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => Consumer(
        builder: (context, ref, child) {
          final state = ref.watch(feedControllerProvider);
          final decks = state.decks;
          return SafeArea(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                  child: Text(
                    stringsOf(context).selectDeck,
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                ),
                ListTile(
                  key: const ValueKey('deck-option-all'),
                  leading: Icon(
                    state.selectedDeckId == null ? Icons.radio_button_checked : Icons.radio_button_off,
                    color: state.selectedDeckId == null
                        ? Theme.of(context).colorScheme.primary
                        : Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                  title: Text(stringsOf(context).allDecks),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    controller.selectDeck(null);
                  },
                ),
                if (state.decksLoading) const Center(child: CircularProgressIndicator()),
                if (state.decksError != null) ...[
                  Text(localizedError(stringsOf(context), state.decksError!)),
                  TextButton(
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      controller.loadDecks();
                    },
                    child: Text(stringsOf(context).retry),
                  ),
                ] else if (!state.decksLoading && decks.isEmpty)
                  Text(stringsOf(context).emptyDecks),
                for (final deck in decks)
                  ListTile(
                    key: ValueKey('deck-option-${deck.id}'),
                    leading: Icon(
                      state.selectedDeckId == deck.id ? Icons.radio_button_checked : Icons.radio_button_off,
                      color: state.selectedDeckId == deck.id
                          ? Theme.of(context).colorScheme.primary
                          : Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    title: Text(deck.title),
                    subtitle: deck.description.isNotEmpty
                        ? Text(deck.description, maxLines: 1, overflow: TextOverflow.ellipsis)
                        : null,
                    trailing: Text(
                      localizedNumber(context, deck.cardCount),
                      style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                    ),
                    onTap: () {
                      Navigator.of(ctx).pop();
                      controller.selectDeck(deck.id);
                    },
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _openContent({LearnCard? card}) async {
    final session = ref.read(sessionProvider);
    ref.read(feedControllerProvider.notifier).stop();
    final selectedDeck = await Navigator.of(context)
        .push<String>(MaterialPageRoute<String>(builder: (_) => ContentScreen(initialCard: card)));
    if (mounted && identical(ref.read(sessionProvider), session)) {
      final controller = ref.read(feedControllerProvider.notifier);
      if (selectedDeck != null && selectedDeck != ref.read(feedControllerProvider).selectedDeckId) {
        controller.selectDeck(selectedDeck);
      } else {
        controller.start();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(feedControllerProvider);
    final controller = ref.read(feedControllerProvider.notifier);
    final settings = ref.watch(settingsProvider);
    final viewportGeneration = controller.viewportGeneration;
    final strings = stringsOf(context);
    final favoriteStates = ref.watch(favoriteStatesProvider);
    final errorMessage = state.audioInterrupted
        ? strings.audioInterrupted
        : (state.error == null ? null : localizedError(strings, state.error!));

    void navigate(int index) {
      if (!_pageController.hasClients ||
          !controller.canInteract(state.currentIndex, generation: viewportGeneration) ||
          ref.read(feedControllerProvider).lifecycle is FeedPaused) {
        return;
      }
      if (index < state.baseOffset || index >= state.baseOffset + state.items.length) return;
      controller.onSwipeStarted(generation: viewportGeneration);
      _pageController.jumpToPage(index - state.baseOffset);
    }

    final Widget body = switch (state.lifecycle) {
      FeedIdle() || FeedLoading() => _CenteredMessage(text: stringsOf(context).loading, showSpinner: true),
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
            TextButton(onPressed: _openContent, child: Text(stringsOf(context).contentTitle)),
          ],
        ),
      ),
      _ => TikTokViewport(
        controller: _pageController,
        itemCount: state.items.length,
        baseOffset: state.baseOffset,
        currentIndex: state.currentIndex,
        contextGeneration: viewportGeneration,
        enabled: state.lifecycle is! FeedPaused,
        findChildIndexCallback: (key) {
          final index = state.items.indexWhere((item) => key == ValueKey('card-$viewportGeneration-${item.slot}'));
          return index < 0 ? null : index;
        },
        onSwipeStarted: () => controller.onSwipeStarted(generation: viewportGeneration),
        onSettled: (index, velocity) => controller.onSwipeSettled(index, velocity, generation: viewportGeneration),
        itemBuilder: (context, index) {
          final item = state.items[index];
          final logicalIndex = index + state.baseOffset;
          final active = logicalIndex == state.currentIndex;
          final canNavigate = active && state.lifecycle is! FeedPaused;
          return LearnCardView(
            onReaderOpened: controller.openReader,
            key: ValueKey('card-$viewportGeneration-${item.slot}'),
            item: item,
            canInteract: () => controller.canInteract(logicalIndex, generation: viewportGeneration),
            isActive: active,
            isFavorite: favoriteStates[item.card.id]?.starred ?? state.favorites.contains(item.slot),
            muted: settings.muted,
            buffering: active && state.buffering,
            positionStream: active ? controller.ttsPositionStream : null,
            onDoubleTap: () => controller.onDoubleTap(logicalIndex, generation: viewportGeneration),
            onFlip: (toBack) => controller.onFlipped(logicalIndex, toBack: toBack, generation: viewportGeneration),
            onLongPress: () {
              if (!controller.canInteract(logicalIndex, generation: viewportGeneration)) return;
              controller.onLongPress(logicalIndex, generation: viewportGeneration);
              showDeepExplainDrawer(context, item.card);
            },
            onHide: () async {
              if (!controller.canInteract(logicalIndex, generation: viewportGeneration)) return;
              if (state.offlineMode || state.demoMode || !supportsLearningControls(ref.read(sessionProvider))) {
                ScaffoldMessenger.of(context)
                    .showSnackBar(SnackBar(content: LocalizedText((s) => s.controlsUnavailable)));
                return;
              }
              final action = await showDialog<String>(
                context: context,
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
                      .showSnackBar(SnackBar(content: LocalizedText((s) => s.controlsUnsaved)));
                }
              }
            },
            onToggleMute: () => ref.read(settingsProvider.notifier).setMuted(!settings.muted),
            onReplay: () {
              if (controller.canInteract(logicalIndex, generation: viewportGeneration)) controller.replay();
            },
            onPrevious: canNavigate && logicalIndex > state.baseOffset ? () => navigate(logicalIndex - 1) : null,
            onNext: canNavigate && logicalIndex + 1 < state.baseOffset + state.items.length
                ? () => navigate(logicalIndex + 1)
                : null,
          );
        },
      ),
    };

    return Scaffold(
      backgroundColor: Colors.transparent,
      // 解析面板自行处理键盘边距，底层卡片保持完整视口。
      resizeToAvoidBottomInset: false,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => Column(
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: constraints.maxHeight * ReadingLayout.maxChromeFraction),
                child: SingleChildScrollView(
                  child: FocusTraversalGroup(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                const BrandMark(size: 28),
                                const SizedBox(width: 8),
                                Text(
                                  strings.applicationName(ref.watch(editionProvider)),
                                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
                                ),
                                const SizedBox(width: 8),
                                ActionChip(
                                  key: const ValueKey('deck-filter-button'),
                                  avatar: const Icon(Icons.layers_outlined),
                                  label: Text(state.selectedDeckTitle ?? strings.allDecks),
                                  onPressed: () => _openDeckPicker(context, controller),
                                ),
                                IconButton(
                                  tooltip: strings.libraryTitle,
                                  icon: const Icon(Icons.local_library_outlined),
                                  onPressed: () => Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) => LibraryScreen(onReaderOpened: controller.openReader),
                                    ),
                                  ),
                                ),
                                IconButton(
                                  key: const ValueKey('stats-starred-button'),
                                  tooltip: strings.learningStatsTitle,
                                  icon: const Icon(Icons.insights_outlined),
                                  onPressed: () => showStatsAndStarredSheet(context, deckId: state.selectedDeckId),
                                ),
                                if (ref.watch(debugHudAvailableProvider))
                                  IconButton(
                                    key: const ValueKey('debug-hud-button'),
                                    tooltip: strings.debugHud,
                                    icon: Icon(
                                      Icons.bug_report_outlined,
                                      color: settings.showDebugHud
                                          ? Theme.of(context).colorScheme.secondary
                                          : Theme.of(context).colorScheme.onSurfaceVariant,
                                    ),
                                    onPressed: () =>
                                        ref.read(settingsProvider.notifier).setShowDebugHud(!settings.showDebugHud),
                                  ),
                                IconButton(
                                  tooltip: strings.settings,
                                  icon: const Icon(Icons.tune),
                                  onPressed: () =>
                                      Navigator.of(context)
                                          .push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen())),
                                ),
                                IconButton(
                                  key: const ValueKey('content-entry'),
                                  tooltip: strings.contentTitle,
                                  icon: const Icon(Icons.edit_note),
                                  onPressed: () => _openContent(
                                    card: state.items.isEmpty
                                        ? null
                                        : state
                                              .items[(state.currentIndex - state.baseOffset).clamp(
                                                0,
                                                state.items.length - 1,
                                              )]
                                              .card,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (state.demoMode) Text(strings.demoModeBadge),
                          if (state.lifecycle is FeedPaused && !state.audioInterrupted)
                            TextButton(onPressed: controller.resumeAudio, child: Text(strings.resumeAudio)),
                          if (state.baseOffset > 0 && state.currentIndex == state.baseOffset)
                            Text(strings.oldestHistory),
                          if (state.offlineMode) Text(strings.offlineModeBadge),
                          if (state.provenance case Cached<FeedPage>(:final acquiredAt))
                            Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(strings.cachedAt(acquiredAt)),
                                TextButton(onPressed: controller.retry, child: Text(strings.retry)),
                              ],
                            ),
                          if (state.provenance case Live<FeedPage>(persistenceFailure: Failed<void>()))
                            Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(strings.snapshotSaveFailed),
                                TextButton(onPressed: controller.retry, child: Text(strings.retry)),
                              ],
                            ),
                          if (state.items.isNotEmpty && errorMessage != null)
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
                          if (ref.watch(debugHudAvailableProvider) && settings.showDebugHud)
                            _DebugHudOverlay(state: state, controller: controller),
                          if (state.items.isNotEmpty &&
                              state.currentIndex >= state.baseOffset + state.items.length - 1 &&
                              !state.prefetchHasMore)
                            ActionChip(
                              key: const ValueKey('reshuffle-feed-button'),
                              avatar: const Icon(Icons.refresh),
                              label: Text(strings.reshuffleFeed),
                              onPressed: controller.retry,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(child: body),
            ],
          ),
        ),
      ),
    );
  }
}

class _DebugHudOverlay extends ConsumerWidget {
  const _DebugHudOverlay({required this.state, required this.controller});

  final FeedViewState state;
  final FeedController controller;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
  const _CenteredMessage({required this.text, this.action, this.showSpinner = false});

  final String text;
  final Widget? action;
  final bool showSpinner;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showSpinner) ...[
              CircularProgressIndicator(color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: 16),
            ],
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
