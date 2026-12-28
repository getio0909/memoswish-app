import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/domain.dart';
import '../l10n/localization.dart';
import '../layout/paper.dart';
import '../layout/reading_layout.dart';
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

    DeskCard page(String title, {String? action, VoidCallback? onAction}) => DeskCard(
      title: title,
      children: [if (action != null) FilledButton(onPressed: onAction, child: Text(action))],
    );
    final Widget content;
    if (session?.mode == ConnectionMode.demo) {
      content = page(s.communityNeedsServer, action: s.leaveDemo, onAction: () => confirmSignOut(context, ref));
    } else if (!ref.watch(communityAccountProvider)) {
      content = page(s.navUnavailable);
    } else if (access == StudyAccess.checking || preference.isLoading) {
      content = page(s.loading);
    } else if (access == StudyAccess.offline) {
      content = page(s.networkError, action: s.retry, onAction: retry);
    } else if (preference.error case final error?) {
      content = page(localizedError(s, error), action: s.retry, onAction: retry);
    } else if (access == StudyAccess.confirmed && preference.value == true) {
      content = page(
        s.communityTurnedOff,
        action: s.communityShow,
        onAction: () => ref.read(communityPreferenceProvider.notifier).save(false),
      );
    } else {
      content = page(s.communityUnavailable);
    }
    return Scaffold(
      backgroundColor: Paper.desk(context),
      appBar: ReadingLayout.appBar(context, title: s.communityTitle),
      body: content,
    );
  }
}
