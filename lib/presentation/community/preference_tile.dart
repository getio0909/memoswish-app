import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/localization.dart';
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
        SwitchListTile(
          secondary: const Icon(Icons.public),
          title: Text(s.communityOwn),
          subtitle: Text(s.communityOwnHint),
          value: state.asData?.value ?? true,
          onChanged: state.asData == null ? null : ref.read(communityPreferenceProvider.notifier).save,
        ),
        if (state.hasError)
          ListTile(
            title: Text(communityError(context, state.error!)),
            trailing: TextButton(onPressed: () => ref.invalidate(communityPreferenceProvider), child: Text(s.retry)),
          ),
      ],
    );
  }
}
