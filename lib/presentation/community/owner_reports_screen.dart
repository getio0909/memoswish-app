/// 作者读取本人发布作品的开放逐卡报告；只展示服务端分组与计数。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/api/memoswish_api.dart';
import '../../domain/domain.dart';
import '../accessibility/motion.dart';
import '../l10n/localization.dart';
import '../layout/reading_layout.dart';
import '../layout/screen_list.dart';
import '../providers.dart';
import 'card_report_sheet.dart';
import 'community_common.dart';
import 'community_providers.dart';
import 'preview_card.dart';

Future<void> openOwnerCardReports(BuildContext context) =>
    Navigator.of(context).push(motionPageRoute<void>(context, builder: (_) => const OwnerCardReportsScreen()));

class OwnerCardReportsScreen extends ConsumerStatefulWidget {
  const OwnerCardReportsScreen({super.key});

  @override
  ConsumerState<OwnerCardReportsScreen> createState() => _OwnerCardReportsScreenState();
}

class _OwnerCardReportsScreenState extends ConsumerState<OwnerCardReportsScreen> {
  late final Session? original;

  @override
  void initState() {
    super.initState();
    original = ref.read(sessionProvider);
  }

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final session = ref.watch(sessionProvider);
    if (!identical(session, original) || !ref.watch(communityAccountProvider)) {
      return Scaffold(
        appBar: ReadingLayout.appBar(context, title: s.communityOwnerReports),
        body: Padding(padding: const EdgeInsets.all(24), child: Text(s.communityUnavailable)),
      );
    }
    return Scaffold(
      appBar: ReadingLayout.appBar(context, title: s.communityOwnerReports),
      body: OwnerCardReportsPanel(key: ObjectKey(session), repository: ref.watch(communityRepositoryProvider)),
    );
  }
}

class OwnerCardReportsPanel extends StatefulWidget {
  const OwnerCardReportsPanel({super.key, required this.repository});

  final CommunityRepository repository;

  @override
  State<OwnerCardReportsPanel> createState() => _OwnerCardReportsPanelState();
}

class _OwnerCardReportsPanelState extends State<OwnerCardReportsPanel> {
  List<CommunityCardReportGroup> groups = [];
  String? cursor;
  bool busy = false, loaded = false;
  Object? error;
  int generation = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    generation++;
    super.dispose();
  }

  Future<void> _load({bool more = false}) async {
    final own = ++generation;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final page = await widget.repository.ownerCardReports(cursor: more ? cursor : null);
      if (!mounted || own != generation) return;
      setState(() {
        groups = more ? [...groups, ...page.groups] : page.groups;
        cursor = page.nextCursor;
        loaded = true;
      });
    } catch (e) {
      if (mounted && own == generation) setState(() => error = e);
    } finally {
      if (mounted && own == generation) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final theme = Theme.of(context);
    final reasons = cardReportReasonLabels(s);
    return ScreenList(
      padding: const EdgeInsets.all(16),
      children: [
        if (busy) LinearProgressIndicator(semanticsLabel: s.loading),
        if (error != null) ...[
          Semantics(liveRegion: true, child: Text(communityError(context, error!))),
          OutlinedButton(style: ReadingLayout.buttonStyle, onPressed: busy ? null : _load, child: Text(s.retry)),
        ],
        if (loaded && groups.isEmpty && error == null) Text(s.communityOwnerReportsEmpty),
        for (final group in groups)
          Card(
            key: ValueKey(
              'owner-report-${group.target.publicDeckId}-${group.target.publicVersion}-${group.target.cardId}',
            ),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: ReadingLayout.gap / 2,
                children: [
                  Text(
                    s.communityReportedCard(_position(group.target.cardId), group.target.publicVersion),
                    style: theme.textTheme.titleSmall,
                  ),
                  SelectableText(group.target.publicDeckId, style: theme.textTheme.bodySmall),
                  Text(publicFaceText(group.snapshot.front), maxLines: 3, overflow: TextOverflow.ellipsis),
                  Text(
                    publicFaceText(group.snapshot.back),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final entry in group.categories.entries)
                        Chip(
                          label: Text('${reasons[entry.key] ?? entry.key} · ${localizedNumber(context, entry.value)}'),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        if (cursor != null)
          TextButton(
            key: const ValueKey('owner-reports-more'),
            style: ReadingLayout.buttonStyle,
            onPressed: busy ? null : () => _load(more: true),
            child: Text(s.communityLoadMore),
          ),
      ],
    );
  }
}

/// 公开卡片 ID 形如 `card-N`（从 1 开始）；无法解析时按 0 显示，不猜测其他格式。
int _position(String cardId) => cardId.startsWith('card-') ? int.tryParse(cardId.substring('card-'.length)) ?? 0 : 0;
