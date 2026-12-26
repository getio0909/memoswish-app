import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/domain.dart';
import '../l10n/localization.dart';
import '../layout/empty_state.dart';
import '../layout/reading_layout.dart';
import '../layout/screen_list.dart';
import '../privacy/privacy_controller.dart';
import '../providers.dart';
import '../settings/sign_out.dart';
import 'community_providers.dart';

/// 社区打不开时的整页：说清是哪一种原因，并给出能走的下一步。
class CommunityClosed extends ConsumerWidget {
  const CommunityClosed({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = stringsOf(context);
    final session = ref.watch(sessionProvider);
    final access = ref.watch(studyAccessProvider);
    final preference = ref.watch(communityPreferenceProvider);
    void retry() {
      if (access != StudyAccess.confirmed && session != null) refreshStudyPolicy(ref, session);
      ref.invalidate(communityPreferenceProvider);
    }

    final Widget content;
    if (session?.mode == ConnectionMode.demo) {
      content = EmptyState(
        icon: Icons.groups_outlined,
        message: s.communityNeedsServer,
        action: s.leaveDemo,
        onAction: () => confirmSignOut(context, ref),
      );
    } else if (!ref.watch(communityAccountProvider)) {
      content = EmptyState(icon: Icons.groups_outlined, message: s.navUnavailable);
    } else if (access == StudyAccess.checking || preference.isLoading) {
      content = const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      );
    } else if (access == StudyAccess.offline) {
      content = EmptyState(icon: Icons.cloud_off_outlined, message: s.networkError, action: s.retry, onAction: retry);
    } else if (preference.error case final error?) {
      content = EmptyState(
        icon: Icons.cloud_off_outlined,
        message: localizedError(s, error),
        action: s.retry,
        onAction: retry,
      );
    } else if (access == StudyAccess.confirmed && preference.value == true) {
      content = EmptyState(
        icon: Icons.groups_outlined,
        message: s.communityTurnedOff,
        action: s.communityShow,
        onAction: () => ref.read(communityPreferenceProvider.notifier).save(false),
      );
    } else {
      content = EmptyState(icon: Icons.groups_outlined, message: s.communityUnavailable);
    }
    return Scaffold(
      appBar: ReadingLayout.appBar(context, title: s.communityTitle),
      body: ScreenList(children: [content]),
    );
  }
}
