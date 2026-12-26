import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/domain.dart';
import '../accessibility/motion.dart';
import '../account/account_screen.dart';
import '../audio/server_pronunciation.dart';
import '../l10n/app_localizations.dart';
import '../l10n/localization.dart';
import '../layout/app_sheet.dart';
import '../layout/notice.dart';
import '../layout/reading_layout.dart';
import '../layout/screen_list.dart';
import '../layout/section_card.dart';
import '../layout/setting_row.dart';
import '../providers.dart';
import '../settings/server_info_provider.dart';
import 'privacy_controller.dart';

/// 打开政策页面；地址不安全或浏览器打不开时返回 false。
Future<bool> openPolicyLink(WidgetRef ref, String raw) async {
  try {
    final uri = policyDestination(raw);
    return uri != null && await ref.read(policyLauncherProvider)(uri);
  } catch (_) {
    return false;
  }
}

class PolicyLinks extends ConsumerStatefulWidget {
  const PolicyLinks({super.key, required this.policy, this.style, this.alignment = WrapAlignment.start});
  final PrivacyPolicy policy;

  /// 表单中可传入无内边距样式，让链接文字与输入框左缘对齐。
  final ButtonStyle? style;
  final WrapAlignment alignment;
  @override
  ConsumerState<PolicyLinks> createState() => _PolicyLinksState();
}

class _PolicyLinksState extends ConsumerState<PolicyLinks> {
  bool failed = false;
  Future<void> open(String raw) async {
    final success = await openPolicyLink(ref, raw);
    if (mounted) setState(() => failed = !success);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: widget.alignment == WrapAlignment.center ? CrossAxisAlignment.center : CrossAxisAlignment.start,
    children: [
      Wrap(
        spacing: 24,
        alignment: widget.alignment,
        children: [
          // 自托管服务器可以不提供这些页面。
          if (widget.policy.privacyUrl.isNotEmpty)
            TextButton(
              key: const ValueKey('privacy-policy-link'),
              style: widget.style,
              onPressed: () => open(widget.policy.privacyUrl),
              child: Text(stringsOf(context).privacyPolicy),
            ),
          if (widget.policy.termsUrl.isNotEmpty)
            TextButton(
              key: const ValueKey('privacy-terms-link'),
              style: widget.style,
              onPressed: () => open(widget.policy.termsUrl),
              child: Text(stringsOf(context).privacyTerms),
            ),
        ],
      ),
      if (failed) Text(stringsOf(context).privacyLinkFailed, key: const ValueKey('privacy-link-error')),
    ],
  );
}

// 登录前的选择只保存在组件内，不伪造服务器证据，也不收集出生日期。
class AgeRoutingChoice extends StatefulWidget {
  const AgeRoutingChoice({super.key, required this.policy, this.record, this.onSave});
  final PrivacyPolicy policy;
  final PrivacyRecord? record;
  final void Function(bool adult, String region)? onSave;
  @override
  State<AgeRoutingChoice> createState() => _AgeRoutingChoiceState();
}

class _AgeRoutingChoiceState extends State<AgeRoutingChoice> {
  String region = '';
  String age = 'unknown';
  @override
  void initState() {
    super.initState();
    region = widget.record?.value ?? '';
    age = widget.record?.decision == true ? 'adult' : (widget.record?.value == 'underage' ? 'underage' : 'unknown');
  }

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final qualified = age == 'adult' && widget.policy.allowedRegions.contains(region);
    return SectionCard.rows(
      title: s.privacyAge,
      footnote: [s.privacyAgeHint, if (!qualified) s.privacyRouteBlocked].join('\n'),
      children: [
        SettingChoice<String>(
          key: const ValueKey('privacy-age'),
          title: s.privacyAgeQuestion,
          value: age,
          options: [
            SheetOption('adult', s.privacyAdult),
            SheetOption('underage', s.privacyUnderage),
            SheetOption('unknown', s.privacyUnknownAge),
          ],
          onChanged: (value) => setState(() => age = value),
        ),
        SettingChoice<String>(
          key: const ValueKey('privacy-region'),
          title: s.privacyRegion,
          value: widget.policy.allowedRegions.contains(region) ? region : '',
          options: [
            for (final r in widget.policy.allowedRegions) SheetOption(r, r),
            SheetOption('', s.privacyOtherRegion),
          ],
          onChanged: (value) => setState(() => region = value),
        ),
        if (widget.onSave != null)
          Padding(
            padding: const EdgeInsets.all(16),
            child: FilledButton(
              key: const ValueKey('privacy-age-save'),
              onPressed: () {
                // 服务端用保留值区分未知与未成年，不能发送空地区代替这两种证据。
                final value = age == 'underage' ? 'underage' : (qualified ? region : 'unknown');
                widget.onSave!(qualified, value);
              },
              child: Text(s.privacyAgeSave),
            ),
          ),
      ],
    );
  }
}

// 资格门仅控制托管业务入口，账户权利和退出始终可达。
class PrivacyGate extends ConsumerStatefulWidget {
  const PrivacyGate({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<PrivacyGate> createState() => _PrivacyGateState();
}

class _PrivacyGateState extends ConsumerState<PrivacyGate> {
  bool _decisionRequired = false;

  @override
  Widget build(BuildContext context) {
    final access = ref.watch(studyAccessProvider);
    if (access == StudyAccess.confirmed) _decisionRequired = false;
    if (access == StudyAccess.decision && !_decisionRequired) {
      _decisionRequired = true;
      // 当前政策要求决定时关闭此前打开的私有阅读页。
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _decisionRequired) Navigator.of(context).popUntil((route) => route.isFirst);
      });
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        Visibility(visible: !_decisionRequired, maintainState: true, child: widget.child),
        if (_decisionRequired) const PrivacyScreen(gate: true),
      ],
    );
  }
}

class PrivacyScreen extends ConsumerWidget {
  const PrivacyScreen({super.key, this.gate = false});

  /// 必须先做选择时，这一页是唯一的出口，请求失败也要留着账号与退出；平时从设置进来，这两项在上一页。
  final bool gate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    if (session == null || session.isAccountOnly) return const SizedBox.shrink();
    final supported = supportsPrivacy(session.serverInfo) && session.mode != ConnectionMode.demo;
    final policy = supported ? ref.watch(publicPrivacyPolicyProvider(session.baseUrl)).asData?.value : null;
    final state = supported ? ref.watch(privacyControllerProvider) : null;
    final view = state?.asData?.value;
    final s = stringsOf(context);
    final notifier = ref.read(privacyControllerProvider.notifier);

    final kinds = {
      ...?view?.policy.purposeVersions.keys,
      ...?view?.records.purposeRecords.where((r) => r.decision).map((r) => r.kind),
    };

    Future<void> open(String url) async {
      if (!await openPolicyLink(ref, url) && context.mounted) {
        ScaffoldMessenger.of(context)
            .showMotionSnackBar(SnackBar(content: LocalizedText((s) => s.privacyLinkFailed)), tone: MessageTone.error);
      }
    }

    return Scaffold(
      appBar: ReadingLayout.appBar(context, title: s.privacyTitle),
      body: ScreenList(
        spacing: ReadingLayout.sectionGap,
        children: [
          if (gate) Notice(message: s.privacyGateHint),
          if (!supported)
            Notice(message: s.privacyUnsupported)
          else if (state!.isLoading)
            const Center(child: CircularProgressIndicator())
          else if (view == null)
            Notice(
              messageKey: const ValueKey('privacy-state-error'),
              message: s.privacySaveFailed,
              tone: NoticeTone.error,
              actionKey: const ValueKey('privacy-reload'),
              action: s.privacyRefresh,
              onAction: () {
                ref.invalidate(publicPrivacyPolicyProvider(session.baseUrl));
                ref.invalidate(privacyControllerProvider);
              },
            ),
          if (view != null && view.policy.noticeVersion.isEmpty && view.policy.termsVersion.isEmpty)
            Notice(message: s.privacyNoPolicy)
          else if (policy != null)
            SectionCard.rows(
              title: s.privacyAgreements,
              children: [
                SettingRow(
                  key: const ValueKey('privacy-policy-link'),
                  icon: Icons.shield_outlined,
                  title: s.privacyPolicy,
                  external: true,
                  onTap: () => open(policy.privacyUrl),
                ),
                SettingRow(
                  key: const ValueKey('privacy-terms-link'),
                  icon: Icons.description_outlined,
                  title: s.privacyTerms,
                  external: true,
                  onTap: () => open(policy.termsUrl),
                ),
                if (view != null) ...[
                  SettingSwitch(
                    key: const ValueKey('privacy-notice'),
                    title: s.privacyNoticeChoice,
                    hint: s.privacyVersion(view.policy.noticeVersion),
                    value: view.granted('notice', view.policy.noticeVersion),
                    onChanged: view.policy.noticeVersion.isEmpty
                        ? null
                        : (v) => notifier.submit('notice', view.policy.noticeVersion, v),
                  ),
                  SettingSwitch(
                    key: const ValueKey('privacy-terms'),
                    title: s.privacyTermsChoice,
                    hint: s.privacyVersion(view.policy.termsVersion),
                    value: view.granted('terms', view.policy.termsVersion),
                    onChanged: view.policy.termsVersion.isEmpty
                        ? null
                        : (v) => notifier.submit('terms', view.policy.termsVersion, v),
                  ),
                ],
              ],
            ),
          if (view != null) ...[
            if (view.policy.noticeVersion.isNotEmpty)
              AgeRoutingChoice(
                key: ValueKey(view.records.revision),
                policy: view.policy,
                record: view.record('age'),
                onSave: view.policy.noticeVersion.isEmpty
                    ? null
                    : (adult, value) => notifier.submit('age', view.policy.noticeVersion, adult, value: value),
              ),
            if (kinds.isNotEmpty)
              SectionCard.rows(
                title: s.privacyPurposes,
                footnote: s.privacyTransfer,
                children: [for (final kind in kinds) _purpose(ref, s, view, kind)],
              ),
          ],
          if (gate)
            SectionCard.rows(
              children: [
                SettingRow(
                  key: const ValueKey('privacy-account-rights'),
                  icon: Icons.person_outline,
                  title: s.privacyRights,
                  onTap: () => openPage(context, const AccountScreen()),
                ),
                SettingRow(
                  key: const ValueKey('privacy-logout'),
                  icon: Icons.logout,
                  title: s.signOut,
                  trailing: const SizedBox.shrink(),
                  onTap: () async {
                    try {
                      await ref.read(sessionProvider.notifier).logout();
                    } catch (_) {}
                  },
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _purpose(WidgetRef ref, AppLocalizations s, PrivacyView view, String kind) {
    final record = view.record(kind);
    final version = view.policy.purposeVersions[kind] ?? '';
    // 旧版本授权也必须可见并可撤回，不能被新政策或未知用途隐藏。
    final active = record?.decision == true;
    final known = {'external_ai', 'external_tts', 'diagnostics', 'research'}.contains(kind);
    final features =
        (ref.watch(liveServerInfoProvider).value?.info ?? ref.watch(sessionProvider)?.serverInfo)?.features;
    return SettingSwitch(
      key: ValueKey('privacy-purpose-$kind'),
      title: s.privacyPurpose(kind),
      hint: [
        s.privacyPurposeHint(kind),
        if (kind == 'external_tts' && features?.contains(serverPronunciationCapability) == true)
          s.pronunciationRecipient,
        if (active && record!.version != version) s.privacyOldPurpose,
      ].join('\n'),
      value: active,
      onChanged: active || (known && version.isNotEmpty && view.eligible)
          ? (v) => ref.read(privacyControllerProvider.notifier).submit(kind, v ? version : record!.version, v)
          : null,
    );
  }
}
