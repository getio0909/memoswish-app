/// 设置首页：按“想做什么”分组，每行直接显示当前的值；技术性的内容放在“高级”。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/domain.dart';
import '../account/account_screen.dart';
import '../account/backup_screen.dart';
import '../appearance/appearance_settings.dart';
import '../audio/pronunciation.dart';
import '../brand_mark.dart';
import '../community/community_controls_screen.dart';
import '../community/community_providers.dart';
import '../community/preference_tile.dart';
import '../l10n/interface_language_tile.dart';
import '../l10n/localization.dart';
import '../layout/reading_layout.dart';
import '../layout/screen_list.dart';
import '../layout/section_card.dart';
import '../layout/setting_row.dart';
import '../privacy/privacy_screen.dart';
import '../providers.dart';
import 'advanced_screen.dart';
import 'app_update.dart';
import 'app_version.dart';
import 'card_text_size_tile.dart';
import 'learning_controls_screen.dart';
import 'sign_out.dart';
import 'study_reminder_tile.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    // 退役后本页可能仍处于退出动画，账户根与未连接状态均不访问工作区资源。
    if (session == null || session.isAccountOnly) return const Scaffold();
    final settings = ref.watch(settingsProvider);
    final controller = ref.read(settingsProvider.notifier);
    final s = stringsOf(context);
    final demo = session.mode == ConnectionMode.demo;
    final studyPlan = supportsLearningControls(session);

    return Scaffold(
      appBar: ReadingLayout.appBar(context, title: s.settings),
      body: ScreenList(
        spacing: ReadingLayout.sectionGap,
        children: [
          if (ref.watch(appUpdateProvider) != null) const SectionCard.rows(children: [AppUpdateTile()]),
          if (studyPlan || ref.watch(studyReminderProvider) != null)
            SectionCard.rows(
              title: s.settingsStudy,
              children: [if (studyPlan) const _StudyPlanRow(), const StudyReminderTile()],
            ),
          SectionCard.rows(
            title: s.settingsSound,
            children: [
              if (supportsPronunciation) ...[
                SettingSwitch(
                  title: s.listenMode,
                  hint: s.listenModeDescription,
                  value: settings.listenMode,
                  onChanged: controller.setListenMode,
                ),
                SettingSlider(
                  title: s.pronunciationRate,
                  value: settings.speechRate,
                  min: 0.5,
                  max: 2,
                  divisions: 15,
                  format: (rate) => '${localizedNumber(context, rate)}×',
                  onChanged: controller.setSpeechRate,
                ),
              ],
              SettingSlider(
                title: s.bgmVolume,
                value: settings.bgmVolume,
                format: s.hitRate,
                onChanged: controller.setBgmVolume,
              ),
              SettingSwitch(
                title: s.muteAll,
                hint: s.muteAllHint,
                value: settings.muted,
                onChanged: controller.setMuted,
              ),
            ],
          ),
          SectionCard.rows(
            title: s.settingsAppearance,
            children: [
              InterfaceLanguageTile(
                key: const ValueKey('interface-language'),
                value: settings.locale,
                onChanged: controller.setLocale,
              ),
              const ThemeModeTile(),
              const CardTextSizeTile(),
              const BackgroundTile(),
            ],
          ),
          if (ref.watch(communityAccountProvider))
            SectionCard.rows(
              title: s.settingsCommunity,
              children: [
                const CommunityPreferenceTile(),
                SettingRow(
                  key: const ValueKey('community-controls'),
                  title: s.communityHiddenBlocked,
                  onTap: () => openPage(context, const CommunityControlsScreen()),
                ),
              ],
            ),
          SectionCard.rows(
            title: s.settingsAccount,
            children: [
              if (!demo) ...[
                SettingRow(
                  key: const ValueKey('manage-account'),
                  title: s.accountTitle,
                  hint: session.serverInfo.requiresLogin ? s.accountHint : null,
                  onTap: () => openPage(context, const AccountScreen()),
                ),
                SettingRow(
                  key: const ValueKey('backup-entry'),
                  title: s.backupTitle,
                  hint: s.backupHint,
                  onTap: () => openPage(context, const BackupScreen()),
                ),
              ],
              SettingRow(
                key: const ValueKey('privacy-settings'),
                title: s.privacyTitle,
                hint: s.privacyHint,
                onTap: () => openPage(context, const PrivacyScreen()),
              ),
            ],
          ),
          SectionCard.rows(
            title: s.settingsMore,
            children: [
              SettingRow(
                key: const ValueKey('advanced-settings'),
                title: s.settingsAdvanced,
                hint: s.settingsAdvancedHint,
                onTap: () => openPage(context, const AdvancedScreen()),
              ),
              SettingRow(
                leading: const BrandMark(size: ReadingLayout.actionIcon),
                title: s.appName,
                hint: s.slogan,
                value: ref.watch(appVersionProvider).value,
              ),
              SettingRow(
                key: const ValueKey('open-source-licences'),
                title: s.settingsLicences,
                onTap: () => openPage(context, LicensePage(applicationName: s.appName)),
              ),
            ],
          ),
          SectionCard.rows(
            children: [
              SettingRow(
                key: const ValueKey('sign-out'),
                title: signOutLabel(s, session),
                trailing: const SizedBox.shrink(),
                onTap: () => confirmSignOut(context, ref),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StudyPlanRow extends ConsumerWidget {
  const _StudyPlanRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = stringsOf(context);
    final plan = ref.watch(learnerPreferencesProvider).value;
    return SettingRow(
      key: const ValueKey('study-plan'),
      title: s.learningControls,
      hint: s.learningControlsHint,
      // 旧服务端不返回今日新卡数，也就没有每日上限可显示。
      value: plan?.newCardsToday == null
          ? null
          : plan!.newCardsPerDay == null
          ? s.studyPlanNoLimit
          : s.studyPlanLimit(plan.newCardsPerDay!),
      onTap: () async {
        await openPage(context, const LearningControlsScreen());
        if (context.mounted) ref.invalidate(learnerPreferencesProvider);
      },
    );
  }
}
