import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/localization.dart';
import '../layout/notice.dart';
import '../layout/setting_row.dart';
import 'community_common.dart';
import 'community_providers.dart';

class CommunityPreferenceTile extends ConsumerWidget {
  const CommunityPreferenceTile({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(communityAccountProvider)) return const SizedBox.shrink();
    final state = ref.watch(communityPreferenceProvider);
    final s = stringsOf(context);
    return Column(
      children: [
        // 协议记录的是“只看自己的内容”，界面上反过来说成“显示社区”。
        SettingSwitch(
          icon: Icons.public,
          title: s.communityShow,
          hint: s.communityShowHint,
          value: !(state.asData?.value ?? true),
          onChanged: state.asData == null ? null : (show) => ref.read(communityPreferenceProvider.notifier).save(!show),
        ),
        if (state.hasError)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Notice(
              message: communityError(context, state.error!),
              tone: NoticeTone.error,
              action: s.retry,
              onAction: () => ref.invalidate(communityPreferenceProvider),
            ),
          ),
      ],
    );
  }
}
