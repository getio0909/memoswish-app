/// 设置页：服务器信息、语言切换、令牌刷新、静音、BGM 音量、调试指标与登出。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/domain.dart';
import '../accessibility/motion.dart';
import '../account/account_screen.dart';
import '../account/backup_screen.dart';
import '../ai/ai_settings_screen.dart';
import '../appearance/appearance_settings.dart';
import '../audio/pronunciation.dart';
import '../brand_mark.dart';
import '../community/preference_tile.dart';
import '../connect/connect_controller.dart';
import '../diagnostics/diagnostic_control.dart';
import '../feed/feed_controller.dart';
import '../l10n/interface_language_tile.dart';
import '../l10n/localization.dart';
import '../layout/reading_layout.dart';
import '../layout/screen_list.dart';
import '../layout/section_card.dart';
import '../privacy/privacy_screen.dart';
import '../providers.dart';
import 'app_update.dart';
import 'app_version.dart';
import 'card_text_size_tile.dart';
import 'learning_controls_screen.dart';
import 'server_info_provider.dart';
import 'study_reminder_tile.dart';

/// 设置页。
class SettingsScreen extends ConsumerWidget {
  /// 构造。
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    // 退役后本页可能仍处于退出动画，账户根与未连接状态均不访问工作区资源。
    if (session == null || session.isAccountOnly) {
      return const Scaffold();
    }
    final settings = ref.watch(settingsProvider);
    final strings = stringsOf(context);
    final uploader = ref.watch(feedbackUploaderProvider);
    final liveInfo = ref.watch(liveServerInfoProvider);
    final live = liveInfo.isLoading || liveInfo.hasError ? null : liveInfo.asData?.value;
    final cached = live == null ? ref.watch(cachedServerInfoProvider) : null;
    final info = live?.info ?? cached?.info ?? session.serverInfo;
    final isMultiTenant = session.serverInfo.mode == DeploymentMode.multiTenant || session.accessToken != null;

    final publicUrl = ref.watch(publicServerUrlProvider);
    final isPublic =
        publicUrl != null &&
        session.mode != ConnectionMode.demo &&
        AccountScope.canonicalServer(session.baseUrl) == publicUrl;

    Future<void> disconnect() async {
      final sessions = ref.read(sessionProvider.notifier);
      ref.read(feedControllerProvider.notifier).stop();
      await uploader.flush(force: true);
      if (!context.mounted || !identical(ref.read(sessionProvider), session)) return;
      ref.invalidate(connectControllerProvider);
      final navigator = Navigator.of(context);
      try {
        await sessions.logout();
      } catch (_) {}
      if (navigator.mounted) navigator.popUntil((route) => route.isFirst);
    }

    return Scaffold(
      appBar: ReadingLayout.appBar(context, title: strings.settings),
      body: ScreenList(
        compactTiles: true,
        spacing: ReadingLayout.gap,
        children: [
          SectionCard(
            title: strings.settingsAccount,
            children: [
              if (session.user != null)
                ListTile(
                  leading: const Icon(Icons.person_outline),
                  title: Text(strings.account),
                  subtitle: Text('${session.user!.displayName} (${strings.accountRole(session.user!.role)})'),
                ),
              if (session.mode != ConnectionMode.demo)
                ListTile(
                  key: const ValueKey('manage-account'),
                  title: Text(strings.accountTitle),
                  leading: const Icon(Icons.manage_accounts_outlined),
                  onTap: () =>
                      Navigator.of(context).push(motionPageRoute<void>(context, builder: (_) => const AccountScreen())),
                ),
              if (session.mode != ConnectionMode.demo)
                ListTile(
                  key: const ValueKey('backup-entry'),
                  title: Text(strings.backupTitle),
                  subtitle: Text(strings.backupHint),
                  leading: const Icon(Icons.drive_file_move_outlined),
                  onTap: () =>
                      Navigator.of(context).push(motionPageRoute<void>(context, builder: (_) => const BackupScreen())),
                ),
              ListTile(
                key: const ValueKey('privacy-settings'),
                title: Text(strings.privacyTitle),
                leading: const Icon(Icons.privacy_tip_outlined),
                onTap: () =>
                    Navigator.of(context).push(motionPageRoute<void>(context, builder: (_) => const PrivacyScreen())),
              ),
              if (session.isOpaque) ...[
                ListTile(
                  key: const ValueKey('choose-workspace'),
                  leading: const Icon(Icons.workspaces_outline),
                  title: Text(strings.workspaceTitle),
                  onTap: () async {
                    final sessions = ref.read(sessionProvider.notifier);
                    Navigator.of(context).popUntil((route) => route.isFirst);
                    try {
                      await sessions.chooseWorkspace();
                    } catch (_) {}
                  },
                ),
                ListTile(
                  key: const ValueKey('logout-everywhere'),
                  leading: const Icon(Icons.devices_other_outlined),
                  title: Text(strings.logoutEverywhere),
                  subtitle: Text(strings.logoutScope),
                  onTap: () async {
                    final sessions = ref.read(sessionProvider.notifier);
                    Navigator.of(context).popUntil((route) => route.isFirst);
                    try {
                      await sessions.logout(everywhere: true);
                    } catch (_) {}
                  },
                ),
              ],
              if (publicUrl != null)
                ListTile(
                  key: const ValueKey('switch-server'),
                  leading: const Icon(Icons.swap_horiz),
                  title: Text(strings.disconnectToSwitch),
                  onTap: disconnect,
                ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.logout),
                  label: Text(strings.logout),
                  onPressed: disconnect,
                ),
              ),
            ],
          ),
          SectionCard(
            title: strings.settingsLearning,
            children: [
              ListTile(
                key: const ValueKey('byo-ai-settings'),
                leading: const Icon(Icons.auto_awesome_outlined),
                title: Text(strings.byoAiTitle),
                minTileHeight: ReadingLayout.touchTarget,
                onTap: () =>
                    Navigator.of(context)
                        .push(motionPageRoute<void>(context, builder: (_) => const AiSettingsScreen())),
              ),
              const StudyReminderTile(),
              const CardTextSizeTile(),
              if (supportsPronunciation) ...[
                SwitchListTile(
                  secondary: const Icon(Icons.hearing_outlined),
                  title: Text(strings.listenMode),
                  subtitle: Text(strings.listenModeDescription),
                  value: settings.listenMode,
                  onChanged: ref.read(settingsProvider.notifier).setListenMode,
                ),
                ListTile(
                  leading: const Icon(Icons.speed_outlined),
                  title: Text(strings.pronunciationRate),
                  subtitle: Semantics(
                    label: strings.pronunciationRate,
                    child: Slider(
                      value: settings.speechRate,
                      min: 0.5,
                      max: 2,
                      divisions: 15,
                      label: '${localizedNumber(context, settings.speechRate)}×',
                      semanticFormatterCallback: (rate) => '${localizedNumber(context, rate)}×',
                      onChanged: ref.read(settingsProvider.notifier).setSpeechRate,
                    ),
                  ),
                ),
              ],
              const CommunityPreferenceTile(),
              if (supportsLearningControls(session))
                ListTile(
                  leading: const Icon(Icons.school_outlined),
                  title: Text(strings.learningControls),
                  onTap: () =>
                      Navigator.of(context)
                          .push(motionPageRoute<void>(context, builder: (_) => const LearningControlsScreen())),
                ),
              SwitchListTile(
                secondary: const Icon(Icons.volume_off_outlined),
                title: Text(strings.muteAll),
                value: settings.muted,
                onChanged: (v) => ref.read(settingsProvider.notifier).setMuted(v),
              ),
              ListTile(
                leading: const Icon(Icons.music_note_outlined),
                title: Text(strings.bgmVolume),
                subtitle: Semantics(
                  label: strings.bgmVolume,
                  child: Slider(
                    value: settings.bgmVolume,
                    label: strings.hitRate(settings.bgmVolume),
                    semanticFormatterCallback: strings.hitRate,
                    onChanged: (v) => ref.read(settingsProvider.notifier).setBgmVolume(v),
                  ),
                ),
              ),
            ],
          ),
          SectionCard(
            title: strings.settingsAppearance,
            children: [
              InterfaceLanguageTile(
                key: const ValueKey('interface-language'),
                value: settings.locale,
                onChanged: ref.read(settingsProvider.notifier).setLocale,
              ),
              const AppearanceSettings(),
            ],
          ),
          SectionCard(
            title: strings.settingsAbout,
            children: [
              ListTile(
                leading: const BrandMark(),
                title: Text(strings.appName),
                subtitle: Text(
                  '${strings.brand} · ${strings.slogan}',
                  // 标题已播报应用名，副标题仅播报标语，避免英文品牌名重复。
                  semanticsLabel: strings.slogan,
                ),
              ),
              const AppUpdateTile(),
              const AppVersionTile(),
              ListTile(
                leading: const Icon(Icons.dns_outlined),
                title: Text(isPublic ? strings.publicServer(strings.appName) : strings.server),
                subtitle: Text(
                  [
                    if (session.baseUrl.isNotEmpty) session.baseUrl,
                    '${info.name} ${info.version} · ${strings.serverProtocol(info.protocolVersion)}',
                    if (cached != null) strings.serverInfoLastRefreshed(localizedDateTime(context, cached.refreshedAt)),
                    if (liveInfo.hasError && cached == null) strings.serverInfoRefreshUnknown,
                  ].join('\n'),
                ),
              ),
              ExpansionTile(
                title: Text(strings.settingsAdvanced),
                leading: const Icon(Icons.build_outlined),
                shape: const Border(),
                minTileHeight: ReadingLayout.touchTarget,
                expansionAnimationStyle: motionStyleOf(context),
                childrenPadding: const EdgeInsets.only(top: ReadingLayout.gap),
                children: [
                  if (ref.watch(debugHudAvailableProvider))
                    SwitchListTile(
                      secondary: const Icon(Icons.bug_report_outlined),
                      title: Text(strings.debugHud),
                      value: settings.showDebugHud,
                      onChanged: (v) => ref.read(settingsProvider.notifier).setShowDebugHud(v),
                    ),
                  // 访问令牌会自动续期；手动刷新只用于排查，放在“高级”中。
                  if (isMultiTenant)
                    ListTile(
                      key: const ValueKey('refresh-token-button'),
                      leading: const Icon(Icons.refresh),
                      title: Text(strings.refreshToken),
                      onTap: () async {
                        try {
                          await ref.read(sessionProvider.notifier).refreshSession();
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showMotionSnackBar(
                              SnackBar(content: LocalizedText((s) => s.tokenRefreshed)),
                              tone: MessageTone.success,
                            );
                          }
                        } catch (e) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showMotionSnackBar(
                              SnackBar(content: LocalizedText((s) => localizedError(s, e))),
                              tone: MessageTone.error,
                            );
                          }
                        }
                      },
                    ),
                  ListTile(
                    leading: const Icon(Icons.apartment_outlined),
                    title: Text(strings.deploymentMode),
                    subtitle: Text(info.mode == DeploymentMode.singleUser ? strings.singleUser : strings.multiTenant),
                  ),
                  const DiagnosticControl(),
                  const _LearningDiagnostics(),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LearningDiagnostics extends ConsumerWidget {
  const _LearningDiagnostics();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = stringsOf(context);
    final stats = ref.watch(feedControllerProvider.select((feed) => feed.stats));
    final uploader = ref.watch(feedbackUploaderProvider);
    return Column(
      children: [
        ListTile(
          leading: const Icon(Icons.speed_outlined),
          title: Text(strings.prefetchHitRate),
          subtitle: Text(
            '${strings.hitRate(stats.hitRate)} '
            '(${localizedNumber(context, stats.hits)}/${localizedNumber(context, stats.hits + stats.misses)})',
          ),
        ),
        ListTile(
          leading: const Icon(Icons.cloud_upload_outlined),
          title: Text(strings.pendingFeedback),
          subtitle: Text(localizedNumber(context, uploader.pendingCount)),
        ),
      ],
    );
  }
}
