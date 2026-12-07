import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config.dart';
import '../../domain/domain.dart';
import '../accessibility/motion.dart';
import '../accessibility/motion_dropdown.dart';
import '../feed/reader_screen.dart';
import '../l10n/localization.dart';
import '../layout/screen_list.dart';
import '../providers.dart';
import 'local_recovery_access.dart';
import 'privacy_controller.dart';
import 'privacy_screen.dart';

// 仅恢复已提交待办的状态，不构造 uploader、远程仓储或播放器。
final localPendingFeedbackProvider = FutureProvider.autoDispose<int>((ref) async {
  return (await ref.watch(feedbackQueueStoreProvider).load()).length;
}, retry: (count, error) => null);

/// 政策发现等待或传输失败期间，提供精确范围的本机阅读入口。
class LocalLearningScreen extends ConsumerStatefulWidget {
  const LocalLearningScreen({super.key});

  @override
  ConsumerState<LocalLearningScreen> createState() => _LocalLearningScreenState();
}

class _LocalLearningScreenState extends ConsumerState<LocalLearningScreen> {
  int _index = 0;

  // 用户操作主动重算准入，避免截止任务尚未执行时使用旧会话。
  bool _revalidate(Session session) {
    ref.invalidate(localRecoverySessionProvider);
    return identical(ref.read(localRecoverySessionProvider), session);
  }

  void _navigate(Session session, int delta) {
    if (!_revalidate(session)) return;
    setState(() => _index += delta);
  }

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final session = ref.watch(localRecoverySessionProvider);
    if (session == null || !localRecoveryCredentialsValid(session, ref.watch(clockProvider).nowUtc())) {
      return const PrivacyScreen();
    }
    final snapshot = ref.watch(feedSnapshotStoreProvider).loadCachedFeedPage(limit: AppConfig.feedPageLimit);
    final items = snapshot?.page.items ?? [];
    final pending = ref.watch(localPendingFeedbackProvider);
    final settings = ref.watch(settingsProvider);
    final item = items.elementAtOrNull(_index);
    return Scaffold(
      key: const ValueKey('local-learning-screen'),
      appBar: AppBar(title: Text(s.offlineModeBadge)),
      body: ScreenList(
        padding: const EdgeInsets.all(16),
        children: [
          Text(s.localLearningPolicyPending),
          Text(session.baseUrl),
          if (snapshot != null) Text(s.cachedAt(snapshot.acquiredAt)),
          Text('${s.pendingFeedback}: ${pending.hasError ? s.genericError : pending.asData?.value ?? s.loading}'),
          if (item == null)
            Text(s.localLearningEmpty)
          else ...[
            Text(item.card.front.title, style: Theme.of(context).textTheme.headlineMedium),
            FilledButton(
              key: const ValueKey('local-read-card'),
              onPressed: () {
                // 点击时再次核对截止，不能依赖定时回调已经执行。
                if (!_revalidate(session)) return;
                Navigator.of(context).push(
                  motionPageRoute<void>(
                    context,
                    builder: (_) => _LocalReaderRoute(session: session, card: item.card),
                  ),
                );
              },
              child: Text(s.readFullContent),
            ),
            Wrap(
              spacing: 12,
              children: [
                OutlinedButton(
                  key: const ValueKey('local-previous-card'),
                  onPressed: _index > 0 ? () => _navigate(session, -1) : null,
                  child: Text(s.previousCard),
                ),
                OutlinedButton(
                  key: const ValueKey('local-next-card'),
                  onPressed: _index + 1 < items.length ? () => _navigate(session, 1) : null,
                  child: Text(s.nextCard),
                ),
              ],
            ),
          ],
          FilledButton(
            key: const ValueKey('privacy-reload'),
            onPressed: () {
              ref.invalidate(publicPrivacyPolicyProvider(session.baseUrl));
              ref.invalidate(localPendingFeedbackProvider);
            },
            child: Text(s.privacyRefresh),
          ),
          MotionDropdown<String>(
            value: resolveAppLocale(settings.locale).languageCode,
            decoration: InputDecoration(labelText: s.languageLabel),
            items: [
              DropdownMenuItem(value: 'zh', child: Text(s.localeZh)),
              DropdownMenuItem(value: 'en', child: Text(s.localeEn)),
            ],
            onChanged: (value) {
              if (value != null) ref.read(settingsProvider.notifier).setLocale(value);
            },
          ),
          TextButton(
            key: const ValueKey('privacy-account-rights'),
            onPressed: () =>
                Navigator.of(context).push(motionPageRoute<void>(context, builder: (_) => const PrivacyScreen())),
            child: Text(s.privacyRights),
          ),
          TextButton(
            key: const ValueKey('privacy-logout'),
            onPressed: () async {
              try {
                await ref.read(sessionProvider.notifier).logout();
              } catch (_) {}
            },
            child: Text(s.privacyDisconnect),
          ),
        ],
      ),
    );
  }
}

// 仅恢复入口创建的阅读路由受本地准入约束，不影响正常在线阅读。
class _LocalReaderRoute extends ConsumerStatefulWidget {
  const _LocalReaderRoute({required this.session, required this.card});
  final Session session;
  final LearnCard card;

  @override
  ConsumerState<_LocalReaderRoute> createState() => _LocalReaderRouteState();
}

class _LocalReaderRouteState extends ConsumerState<_LocalReaderRoute> {
  bool _retired = false;

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(localRecoverySessionProvider);
    if (_retired ||
        !identical(session, widget.session) ||
        !localRecoveryCredentialsValid(widget.session, ref.watch(clockProvider).nowUtc())) {
      if (!_retired) {
        _retired = true;
        final route = ModalRoute.of(context)!;
        final navigator = Navigator.of(context);
        // 本帧先移除私有内容，帧末只移除本路由，保留权利及其他导航。
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && route.isActive) navigator.removeRoute(route);
        });
      }
      return const Scaffold();
    }
    return ReaderScreen(card: widget.card);
  }
}
