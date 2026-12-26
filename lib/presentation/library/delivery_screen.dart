import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/ports/learning_store.dart';
import '../l10n/localization.dart';
import '../layout/form_page.dart';
import '../layout/notice.dart';
import '../layout/section_card.dart';
import '../layout/setting_row.dart';
import '../providers.dart';

final _deliveriesProvider = FutureProvider.autoDispose<List<DeliveryStatus>>((ref) async {
  final store = ref.watch(feedbackQueueStoreProvider);
  return store is LearningOutbox ? store.deliveryStatus() : const [];
}, retry: (_, _) => null);

/// 本机作答的上传记录，排查同步问题时才需要，放在“高级”里。
class DeliveryScreen extends ConsumerWidget {
  const DeliveryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = stringsOf(context);
    final rows = ref.watch(_deliveriesProvider);
    return FormPage(
      title: s.deliveryHistory,
      busy: rows.isLoading,
      children: [
        if (rows.hasError)
          Notice(
            message: s.librarySyncError,
            tone: NoticeTone.error,
            action: s.retry,
            onAction: () => ref.invalidate(_deliveriesProvider),
          ),
        if (rows.value case final items?)
          if (items.isEmpty)
            Text(s.deliveryEmpty, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant))
          else
            SectionCard.rows(
              children: [
                for (final item in items)
                  SettingRow(
                    title: s.deliveryState(item.state),
                    hint: item.disposition == null ? null : s.reviewDisposition(item.disposition!),
                  ),
              ],
            ),
      ],
    );
  }
}
