import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../accessibility/motion.dart';
import '../l10n/localization.dart';
import '../privacy/privacy_controller.dart';
import 'diagnostic_controller.dart';

class DiagnosticControl extends ConsumerWidget {
  const DiagnosticControl({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = stringsOf(context);
    final status = ref.watch(diagnosticControllerProvider);
    return Column(
      children: [
        SwitchListTile(
          key: const ValueKey('diagnostic-consent'),
          title: Text(strings.diagnosticTitle),
          subtitle: Text(
            '${strings.diagnosticDescription}\n${status.failed
                ? strings.diagnosticFailed
                : status.allowed
                ? '${strings.diagnosticPolicy}: ${status.policy?.purposeVersions['diagnostics'] ?? ''}'
                : strings.diagnosticUnavailable}',
          ),
          value: status.granted && !status.failed,
          onChanged:
              status.loading ||
                  status.failed ||
                  (!status.allowed && !status.granted) ||
                  status.policy?.purposeVersions['diagnostics'] == null
              ? null
              : (value) => ref.read(diagnosticControllerProvider.notifier).setGranted(value),
        ),
        if (status.policy?.privacyUrl.isNotEmpty ?? false)
          TextButton(
            onPressed: () async {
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
            child: Text(strings.diagnosticNotice),
          ),
        if (!status.granted &&
            (status.authority?.purposeRecords.any((r) => r.kind == 'diagnostics' && r.decision) ?? false))
          TextButton(
            onPressed: status.loading ? null : () => ref.read(diagnosticControllerProvider.notifier).setGranted(false),
            child: Text(strings.diagnosticWithdraw),
          ),
        if (status.failed)
          TextButton(
            onPressed: () => ref.read(diagnosticControllerProvider.notifier).retry(),
            child: Text(strings.diagnosticRetry),
          ),
      ],
    );
  }
}
