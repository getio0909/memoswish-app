/// 设置页：服务器信息、语言切换、令牌刷新、静音、BGM 音量、调试指标与登出。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/domain.dart';
import '../accessibility/motion.dart';
import '../account/account_screen.dart';
import '../appearance/appearance_settings.dart';
import '../brand_mark.dart';
import '../community/preference_tile.dart';
import '../connect/connect_controller.dart';
import '../diagnostics/diagnostic_control.dart';
import '../feed/feed_controller.dart';
import '../l10n/localization.dart';
import '../layout/reading_layout.dart';
import '../layout/screen_list.dart';
import '../privacy/privacy_screen.dart';
import '../providers.dart';
import 'learning_controls_screen.dart';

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
    final feed = ref.watch(feedControllerProvider);
    final uploader = ref.watch(feedbackUploaderProvider);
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
        children: [
          _SettingsHeading(strings.settingsAccount),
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
          ListTile(
            key: const ValueKey('privacy-settings'),
            title: Text(strings.privacyTitle),
            leading: const Icon(Icons.privacy_tip_outlined),
            onTap: () =>
                Navigator.of(context).push(motionPageRoute<void>(context, builder: (_) => const PrivacyScreen())),
          ),
          if (isMultiTenant)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: OutlinedButton.icon(
                key: const ValueKey('refresh-token-button'),
                icon: const Icon(Icons.refresh),
                label: Text(strings.refreshToken),
                onPressed: () async {
                  try {
                    await ref.read(sessionProvider.notifier).refreshSession();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context)
                          .showMotionSnackBar(SnackBar(content: LocalizedText((s) => s.tokenRefreshed)));
                    }
                  } catch (e) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context)
                          .showMotionSnackBar(SnackBar(content: LocalizedText((s) => localizedError(s, e))));
                    }
                  }
                },
              ),
            ),
          if (session.isOpaque) ...[
            ListTile(
              key: const ValueKey('choose-workspace'),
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
            padding: const EdgeInsets.all(16),
            child: OutlinedButton.icon(
              icon: const Icon(Icons.logout),
              label: Text(strings.logout),
              onPressed: disconnect,
            ),
          ),
          _SettingsHeading(strings.settingsLearning),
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
          if (ref.watch(debugHudAvailableProvider))
            SwitchListTile(
              secondary: const Icon(Icons.bug_report_outlined),
              title: Text(strings.debugHud),
              value: settings.showDebugHud,
              onChanged: (v) => ref.read(settingsProvider.notifier).setShowDebugHud(v),
            ),
          _SettingsHeading(strings.settingsAppearance),
          ListTile(
            key: const ValueKey('locale-toggle-tile'),
            leading: const Icon(Icons.language_outlined),
            title: Text(strings.languageLabel),
            subtitle: Text(
              resolveAppLocale(settings.locale).languageCode == 'en' ? strings.localeEn : strings.localeZh,
            ),
            onTap: () {
              final next = resolveAppLocale(settings.locale).languageCode == 'en' ? 'zh' : 'en';
              ref.read(settingsProvider.notifier).setLocale(next);
            },
          ),
          const AppearanceSettings(),
          _SettingsHeading(strings.settingsAbout),
          ListTile(
            leading: const BrandMark(),
            title: Text(strings.applicationName(ref.watch(editionProvider))),
            subtitle: Text(
              '${strings.brand} · ${strings.slogan}',
              // 标题已播报应用名，副标题仅播报标语，避免英文品牌名重复。
              semanticsLabel: strings.slogan,
            ),
          ),
          ListTile(
            leading: const Icon(Icons.dns_outlined),
            title: Text(isPublic ? strings.publicServer(strings.appName) : strings.server),
            subtitle: Text(
              '${session.baseUrl}\n${session.serverInfo.name} ${session.serverInfo.version} · '
              '${strings.serverProtocol(session.serverInfo.protocolVersion)}',
            ),
          ),
          ListTile(
            leading: const Icon(Icons.apartment_outlined),
            title: Text(strings.deploymentMode),
            subtitle: Text(
              session.serverInfo.mode == DeploymentMode.singleUser ? strings.singleUser : strings.multiTenant,
            ),
          ),
          const DiagnosticControl(),
          ListTile(
            leading: const Icon(Icons.speed_outlined),
            title: Text(strings.prefetchHitRate),
            subtitle: Text(
              '${strings.hitRate(feed.stats.hitRate)} '
              '(${localizedNumber(context, feed.stats.hits)}/${localizedNumber(context, feed.stats.hits + feed.stats.misses)})',
            ),
          ),
          ListTile(
            leading: const Icon(Icons.cloud_upload_outlined),
            title: Text(strings.pendingFeedback),
            subtitle: Text(localizedNumber(context, uploader.pendingCount)),
          ),
        ],
      ),
    );
  }
}

class _SettingsHeading extends StatelessWidget {
  const _SettingsHeading(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
    child: Semantics(header: true, child: Text(label, style: Theme.of(context).textTheme.titleLarge)),
  );
}
