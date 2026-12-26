import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../accessibility/motion.dart';
import '../l10n/localization.dart';
import '../layout/setting_row.dart';
import '../privacy/privacy_controller.dart';
import 'diagnostic_controller.dart';

class DiagnosticControl extends ConsumerWidget {
  const DiagnosticControl({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = stringsOf(context);
    final status = ref.watch(diagnosticControllerProvider);
    final version = status.policy?.purposeVersions['diagnostics'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingSwitch(
          key: const ValueKey('diagnostic-consent'),
          icon: Icons.monitor_heart_outlined,
          title: strings.diagnosticTitle,
          hint: [
            strings.diagnosticDescription,
            if (status.failed)
              strings.diagnosticFailed
            else if (!status.allowed)
              strings.diagnosticUnavailable
            else if (version != null)
              strings.diagnosticPolicy(version),
          ].join('\n'),
          value: status.granted && !status.failed,
          onChanged: status.loading || status.failed || (!status.allowed && !status.granted) || version == null
              ? null
              : (value) => ref.read(diagnosticControllerProvider.notifier).setGranted(value),
        ),
        if (status.policy?.privacyUrl.isNotEmpty ?? false)
          SettingRow(
            title: strings.diagnosticNotice,
            external: true,
            onTap: () async {
              var opened = false;
              try {
                final uri = policyDestination(status.policy!.privacyUrl);
                if (uri != null) opened = await ref.read(policyLauncherProvider)(uri);
              } catch (_) {}
              if (!opened && context.mounted) {
                ScaffoldMessenger.of(context).showMotionSnackBar(
                  SnackBar(content: LocalizedText((s) => s.privacyLinkFailed)),
                  tone: MessageTone.error,
                );
              }
            },
          ),
        if (!status.granted &&
            (status.authority?.purposeRecords.any((r) => r.kind == 'diagnostics' && r.decision) ?? false))
          SettingRow(
            title: strings.diagnosticWithdraw,
            trailing: const SizedBox.shrink(),
            onTap: status.loading ? null : () => ref.read(diagnosticControllerProvider.notifier).setGranted(false),
          ),
        if (status.failed)
          SettingRow(
            title: strings.diagnosticRetry,
            trailing: const SizedBox.shrink(),
            onTap: () => ref.read(diagnosticControllerProvider.notifier).retry(),
          ),
      ],
    );
  }
}
