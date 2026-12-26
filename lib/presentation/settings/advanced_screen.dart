/// 高级设置：给自己搭服务端、接 AI 或排查问题的人用，平时不需要打开。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/domain.dart';
import '../accessibility/motion.dart';
import '../account/access_screen.dart';
import '../account/mcp_help_screen.dart';
import '../ai/ai_providers.dart';
import '../ai/ai_settings_screen.dart';
import '../connect/connect_controller.dart';
import '../diagnostics/diagnostic_control.dart';
import '../feed/feed_controller.dart';
import '../l10n/localization.dart';
import '../layout/reading_layout.dart';
import '../layout/screen_list.dart';
import '../layout/section_card.dart';
import '../layout/setting_row.dart';
import '../library/delivery_screen.dart';
import '../providers.dart';
import 'server_info_provider.dart';
import 'sign_out.dart';
import 'usage_screen.dart';

class AdvancedScreen extends ConsumerWidget {
  const AdvancedScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    if (session == null || session.isAccountOnly) return const Scaffold();
    final s = stringsOf(context);
    final demo = session.mode == ConnectionMode.demo;
    final ownAi = ref.watch(byoAiSettingsProvider).value?.enabled;

    Future<void> renew() async {
      try {
        await ref.read(sessionProvider.notifier).renewNow();
        if (context.mounted) {
          ScaffoldMessenger.of(context)
              .showMotionSnackBar(SnackBar(content: LocalizedText((s) => s.tokenRefreshed)), tone: MessageTone.success);
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(
            context,
          ).showMotionSnackBar(SnackBar(content: LocalizedText((s) => localizedError(s, e))), tone: MessageTone.error);
        }
      }
    }

    return Scaffold(
      appBar: ReadingLayout.appBar(context, title: s.settingsAdvanced),
      body: ScreenList(
        spacing: ReadingLayout.sectionGap,
        children: [
          SectionCard.rows(
            title: s.advancedAi,
            children: [
              SettingRow(
                key: const ValueKey('byo-ai-settings'),
                icon: Icons.auto_awesome_outlined,
                title: s.byoAiTitle,
                hint: s.byoAiHint,
                value: ownAi == null ? null : (ownAi ? s.settingOn : s.settingOff),
                onTap: () => openPage(context, const AiSettingsScreen()),
              ),
              if (!demo && session.user != null)
                SettingRow(
                  key: const ValueKey('mcp-help'),
                  icon: Icons.hub_outlined,
                  title: s.mcpHelpTitle,
                  hint: s.mcpHint,
                  onTap: () => openPage(context, McpHelpScreen(session: session)),
                ),
              if (session.isOpaque && session.serverInfo.supportsAccessInventory)
                SettingRow(
                  key: const ValueKey('connected-apps'),
                  icon: Icons.key_outlined,
                  title: s.accessAppsTitle,
                  hint: s.accessAppsHint,
                  onTap: () => openPage(context, AccessScreen(session: session, initialKind: AccessKind.grants)),
                ),
            ],
          ),
          SectionCard.rows(
            title: s.server,
            children: [
              const _ServerRow(),
              if (!demo)
                SettingRow(
                  key: const ValueKey('plan-usage'),
                  icon: Icons.data_usage_outlined,
                  title: s.usageTitle,
                  onTap: () => openPage(context, const UsageScreen()),
                ),
              if (ref.watch(publicServerUrlProvider) != null && !demo)
                SettingRow(
                  key: const ValueKey('switch-server'),
                  icon: Icons.swap_horiz,
                  title: s.changeServerAction,
                  hint: s.changeServerHint,
                  onTap: () => confirmSignOut(context, ref, changeServer: true),
                ),
            ],
          ),
          SectionCard.rows(
            title: s.advancedTroubleshooting,
            children: [
              const _LearningDiagnostics(),
              // 登录会自动续期；手动续期只用于排查。
              if (session.serverInfo.mode == DeploymentMode.multiTenant || session.accessToken != null)
                SettingRow(
                  key: const ValueKey('refresh-token-button'),
                  icon: Icons.refresh,
                  title: s.refreshToken,
                  trailing: const SizedBox.shrink(),
                  onTap: renew,
                ),
              const DiagnosticControl(),
              if (ref.watch(debugHudAvailableProvider))
                SettingSwitch(
                  icon: Icons.bug_report_outlined,
                  title: s.debugHud,
                  value: ref.watch(settingsProvider.select((settings) => settings.showDebugHud)),
                  onChanged: ref.read(settingsProvider.notifier).setShowDebugHud,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 服务端地址、版本和类型；连不上时说明这是上次读到的信息。
class _ServerRow extends ConsumerWidget {
  const _ServerRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = stringsOf(context);
    final session = ref.watch(sessionProvider)!;
    final liveInfo = ref.watch(liveServerInfoProvider);
    final live = liveInfo.isLoading || liveInfo.hasError ? null : liveInfo.asData?.value;
    final cached = live == null ? ref.watch(cachedServerInfoProvider) : null;
    final info = live?.info ?? cached?.info ?? session.serverInfo;
    final publicUrl = ref.watch(publicServerUrlProvider);
    final isPublic =
        publicUrl != null &&
        session.mode != ConnectionMode.demo &&
        AccountScope.canonicalServer(session.baseUrl) == publicUrl;
    return SettingRow(
      key: const ValueKey('server-info'),
      icon: Icons.dns_outlined,
      title: isPublic ? s.publicServer(s.appName) : serverLabel(info, session.baseUrl),
      hint: [
        if (session.baseUrl.isNotEmpty) session.baseUrl,
        '${s.serverVersion(info.version)} · ${s.serverProtocol(info.protocolVersion)}',
        info.mode == DeploymentMode.singleUser ? s.singleUser : s.multiTenant,
        if (cached != null) s.serverInfoLastRefreshed(localizedDateTime(context, cached.refreshedAt)),
        if (liveInfo.hasError && cached == null) s.serverInfoRefreshUnknown,
      ].join('\n'),
    );
  }
}

class _LearningDiagnostics extends ConsumerWidget {
  const _LearningDiagnostics();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = stringsOf(context);
    final stats = ref.watch(feedControllerProvider.select((feed) => feed.stats));
    final uploader = ref.watch(feedbackUploaderProvider);
    return Column(
      children: [
        SettingRow(
          icon: Icons.cloud_upload_outlined,
          title: s.pendingFeedback,
          value: localizedNumber(context, uploader.pendingCount),
          onTap: () => openPage(context, const DeliveryScreen()),
        ),
        SettingRow(
          icon: Icons.bolt_outlined,
          title: s.prefetchHitRate,
          value:
              '${s.hitRate(stats.hitRate)} '
              '(${localizedNumber(context, stats.hits)}/${localizedNumber(context, stats.hits + stats.misses)})',
        ),
      ],
    );
  }
}
