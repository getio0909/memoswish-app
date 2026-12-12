import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/domain.dart';
import '../accessibility/motion.dart';
import '../accessibility/motion_dropdown.dart';
import '../account/account_screen.dart';
import '../audio/server_pronunciation.dart';
import '../l10n/localization.dart';
import '../layout/reading_layout.dart';
import '../layout/screen_list.dart';
import '../providers.dart';
import '../settings/server_info_provider.dart';
import 'privacy_controller.dart';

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
    var success = false;
    try {
      final uri = policyDestination(raw);
      if (uri != null) success = await ref.read(policyLauncherProvider)(uri);
    } catch (_) {}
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
          TextButton(
            key: const ValueKey('privacy-policy-link'),
            style: widget.style,
            onPressed: () => open(widget.policy.privacyUrl),
            child: Text(stringsOf(context).privacyPolicy),
          ),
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
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(stringsOf(context).privacyAge),
      MotionDropdown<String>(
        itemHeight: null,
        key: const ValueKey('privacy-region'),
        hint: Text(stringsOf(context).privacyRegion),
        isExpanded: true,
        value: widget.policy.allowedRegions.contains(region) ? region : '',
        items: [
          DropdownMenuItem(value: '', child: Text(stringsOf(context).privacyOtherRegion)),
          for (final r in widget.policy.allowedRegions) DropdownMenuItem(value: r, child: Text(r)),
        ],
        onChanged: (v) => setState(() => region = v ?? ''),
      ),
      MotionDropdown<String>(
        itemHeight: null,
        key: const ValueKey('privacy-age'),
        hint: Text(stringsOf(context).privacyAge),
        isExpanded: true,
        value: age,
        items: [
          DropdownMenuItem(value: 'unknown', child: Text(stringsOf(context).privacyUnknownAge)),
          DropdownMenuItem(value: 'underage', child: Text(stringsOf(context).privacyUnderage)),
          DropdownMenuItem(value: 'adult', child: Text(stringsOf(context).privacyAdult)),
        ],
        onChanged: (v) => setState(() => age = v ?? 'unknown'),
      ),
      Text(stringsOf(context).privacyAgeHint),
      if (age != 'adult' || !widget.policy.allowedRegions.contains(region))
        Text(stringsOf(context).privacyRouteBlocked),
      if (widget.onSave != null)
        OutlinedButton(
          key: const ValueKey('privacy-age-save'),
          onPressed: () {
            final adult = age == 'adult' && widget.policy.allowedRegions.contains(region);
            // 服务端用保留值区分未知与未成年，不能发送空地区代替这两种证据。
            final value = age == 'underage' ? 'underage' : (adult ? region : 'unknown');
            widget.onSave!(adult, value);
          },
          child: Text(stringsOf(context).privacyAgeSave),
        ),
    ],
  );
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
        if (_decisionRequired) const PrivacyScreen(),
      ],
    );
  }
}

class PrivacyScreen extends ConsumerWidget {
  const PrivacyScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    if (session == null || session.isAccountOnly) return const SizedBox.shrink();
    final supported = supportsPrivacy(session.serverInfo) && session.mode != ConnectionMode.demo;
    final policy = supported ? ref.watch(publicPrivacyPolicyProvider(session.baseUrl)).asData?.value : null;
    final state = supported ? ref.watch(privacyControllerProvider) : null;
    final view = state?.asData?.value;
    return Scaffold(
      appBar: ReadingLayout.appBar(context, title: stringsOf(context).privacyTitle),
      body: ScreenList(
        padding: const EdgeInsets.all(16),
        children: [
          if (policy != null) PolicyLinks(key: ValueKey(session.baseUrl), policy: policy),
          if (!supported)
            Text(stringsOf(context).privacyUnsupported)
          else if (state!.isLoading)
            const Center(child: CircularProgressIndicator())
          else if (view == null)
            Text(stringsOf(context).privacySaveFailed, key: const ValueKey('privacy-state-error')),
          if (view != null) ...[
            Text(
              '${stringsOf(context).privacyPolicy}: ${view.policy.noticeVersion}\n${stringsOf(context).privacyTerms}: ${view.policy.termsVersion}',
            ),
            SwitchListTile(
              key: const ValueKey('privacy-notice'),
              title: Text(stringsOf(context).privacyNoticeChoice),
              value: view.granted('notice', view.policy.noticeVersion),
              onChanged: view.policy.noticeVersion.isEmpty
                  ? null
                  : (v) => ref.read(privacyControllerProvider.notifier).submit('notice', view.policy.noticeVersion, v),
            ),
            SwitchListTile(
              key: const ValueKey('privacy-terms'),
              title: Text(stringsOf(context).privacyTermsChoice),
              value: view.granted('terms', view.policy.termsVersion),
              onChanged: view.policy.termsVersion.isEmpty
                  ? null
                  : (v) => ref.read(privacyControllerProvider.notifier).submit('terms', view.policy.termsVersion, v),
            ),
            AgeRoutingChoice(
              key: ValueKey(view.records.revision),
              policy: view.policy,
              record: view.record('age'),
              onSave: view.policy.noticeVersion.isEmpty
                  ? null
                  : (adult, value) => ref
                        .read(privacyControllerProvider.notifier)
                        .submit('age', view.policy.noticeVersion, adult, value: value),
            ),
            const SizedBox(height: 16),
            Text(stringsOf(context).privacyTransfer),
            Text(stringsOf(context).privacyWithdrawal),
            for (final kind in {
              ...view.policy.purposeVersions.keys,
              ...view.records.purposeRecords.where((r) => r.decision).map((r) => r.kind),
            })
              Builder(
                builder: (context) {
                  final record = view.record(kind);
                  final version = view.policy.purposeVersions[kind] ?? '';
                  // 旧版本授权也必须可见并可撤回，不能被新政策或未知用途隐藏。
                  final active = record?.decision == true;
                  final known = {'external_ai', 'external_tts', 'diagnostics', 'research'}.contains(kind);
                  return SwitchListTile(
                    key: ValueKey('privacy-purpose-$kind'),
                    title: Text(stringsOf(context).privacyPurpose(kind)),
                    subtitle: Text(
                      [
                        if (kind == 'external_tts' &&
                            (ref.watch(liveServerInfoProvider).value?.info ?? ref.watch(sessionProvider)?.serverInfo)
                                    ?.features
                                    .contains(serverPronunciationCapability) ==
                                true)
                          stringsOf(context).pronunciationRecipient,
                        if (active && record!.version != version)
                          '${record.version} · ${stringsOf(context).privacyOldPurpose}'
                        else
                          version,
                      ].join('\n'),
                    ),
                    value: active,
                    onChanged: active || (known && version.isNotEmpty && view.eligible)
                        ? (v) => ref
                              .read(privacyControllerProvider.notifier)
                              .submit(kind, v ? version : record!.version, v)
                        : null,
                  );
                },
              ),
          ],
          if (supported)
            TextButton(
              key: const ValueKey('privacy-reload'),
              onPressed: () {
                ref.invalidate(publicPrivacyPolicyProvider(session.baseUrl));
                ref.invalidate(privacyControllerProvider);
              },
              child: Text(stringsOf(context).privacyRefresh),
            ),
          TextButton(
            key: const ValueKey('privacy-account-rights'),
            onPressed: () =>
                Navigator.of(context).push(motionPageRoute<void>(context, builder: (_) => const AccountScreen())),
            child: Text(stringsOf(context).privacyRights),
          ),
          TextButton(
            key: const ValueKey('privacy-logout'),
            onPressed: () async {
              try {
                await ref.read(sessionProvider.notifier).logout();
              } catch (_) {}
            },
            child: Text(stringsOf(context).privacyDisconnect),
          ),
        ],
      ),
    );
  }
}
