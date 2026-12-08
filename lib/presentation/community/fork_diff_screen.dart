import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors.dart';
import '../../domain/domain.dart';
import '../l10n/localization.dart';
import '../layout/reading_layout.dart';
import '../layout/screen_list.dart';
import '../providers.dart';
import 'community_providers.dart';

class CommunityForkDiffScreen extends ConsumerStatefulWidget {
  const CommunityForkDiffScreen({super.key, required this.command, required this.title, required this.session});

  final CommunityForkUpdate command;
  final String title;
  final Session session;

  @override
  ConsumerState<CommunityForkDiffScreen> createState() => _CommunityForkDiffScreenState();
}

class _CommunityForkDiffScreenState extends ConsumerState<CommunityForkDiffScreen> {
  CommunityForkDiff? _summary;
  final _entries = <CommunityDiffEntry>[];
  String? _next;
  bool _loading = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _read();
  }

  Future<void> _read({String? cursor}) async {
    try {
      final page = await ref.read(communityRepositoryProvider).forkDiff(widget.command, cursor: cursor);
      if (!mounted || !identical(widget.session, ref.read(sessionProvider))) return;
      setState(() {
        _summary = page;
        _entries.addAll(page.entries);
        _next = page.nextCursor;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  void _loadMore({bool restart = false}) {
    setState(() {
      if (restart) {
        _summary = null;
        _entries.clear();
        _next = null;
      }
      _error = null;
      _loading = true;
    });
    _read(cursor: _next);
  }

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final valid = identical(ref.watch(sessionProvider), widget.session);
    final summary = valid ? _summary : null;
    final error = _error;
    final stale = error is ApiException && error.statusCode == 409;
    return Scaffold(
      appBar: ReadingLayout.appBar(context, title: s.communityDiffTitle),
      body: ScreenList(
        padding: EdgeInsets.symmetric(
          horizontal: MediaQuery.sizeOf(context).width < 600 ? ReadingLayout.faceInset : 24,
          vertical: ReadingLayout.sectionGap,
        ),
        children: [
          if (!valid)
            Text(s.communityUnavailable)
          else ...[
            Semantics(header: true, child: Text(widget.title, style: Theme.of(context).textTheme.titleLarge)),
            if (summary != null) ...[
              Text(s.communityDiffVersions(summary.fromVersion, widget.command.publicVersion)),
              const SizedBox(height: ReadingLayout.gap),
              Wrap(
                spacing: ReadingLayout.sectionGap,
                runSpacing: ReadingLayout.gap,
                children: [
                  Text(s.communityDiffAddedCount(summary.added)),
                  Text(s.communityDiffEditedCount(summary.edited)),
                  Text(s.communityDiffArchivedCount(summary.archived)),
                  Text(s.communityDiffKeptCount(summary.keptLocal)),
                  Text(s.communityDiffUnchangedCount(summary.unchanged)),
                ],
              ),
              if (summary.legacyUntracked) ...[const SizedBox(height: ReadingLayout.gap), Text(s.communityDiffLegacy)],
              for (final entry in _entries) _DiffCard(entry: entry),
            ],
            if (_loading)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: ReadingLayout.gap),
                child: Semantics(liveRegion: true, child: Text(s.communityDiffLoading)),
              )
            else if (error != null) ...[
              Semantics(liveRegion: true, child: Text(stale ? s.communityDiffStale : localizedError(s, error))),
              OutlinedButton(
                style: ReadingLayout.buttonStyle,
                onPressed: () => _loadMore(restart: stale),
                child: Text(stale ? s.communityDiffRefresh : s.retryAction),
              ),
            ] else if (_next != null)
              OutlinedButton(style: ReadingLayout.buttonStyle, onPressed: _loadMore, child: Text(s.communityDiffMore)),
          ],
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        child: OverflowBar(
          alignment: MainAxisAlignment.end,
          spacing: ReadingLayout.gap,
          overflowSpacing: ReadingLayout.gap,
          children: [
            TextButton(
              style: ReadingLayout.buttonStyle,
              onPressed: () => Navigator.pop(context),
              child: Text(s.cancelAction),
            ),
            FilledButton(
              style: ReadingLayout.buttonStyle,
              onPressed: summary == null || _loading || error != null
                  ? null
                  : () => Navigator.pop(context, summary.previewToken),
              child: Text(s.communityUpdateAction),
            ),
          ],
        ),
      ),
    );
  }
}

class _DiffCard extends StatelessWidget {
  const _DiffCard({required this.entry});

  final CommunityDiffEntry entry;

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final theme = Theme.of(context);
    final label = switch (entry.kind) {
      CommunityDiffKind.added => s.communityDiffAdded,
      CommunityDiffKind.edited => s.communityDiffEdited,
      CommunityDiffKind.archived => s.communityDiffArchived,
      CommunityDiffKind.keptLocal => s.communityDiffKept,
      CommunityDiffKind.unknown => s.communityDiffTitle,
    };
    return Padding(
      padding: const EdgeInsets.only(top: ReadingLayout.sectionGap),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Divider(),
          if (entry.title case final title? when title.isNotEmpty)
            Semantics(header: true, child: Text(title, style: theme.textTheme.titleMedium)),
          Text(label),
          for (final change in entry.changes) ...[
            const SizedBox(height: ReadingLayout.gap),
            Text(switch (change.field) {
              CommunityDiffFieldName.front => s.communityDiffFront,
              CommunityDiffFieldName.back => s.communityDiffBack,
              CommunityDiffFieldName.language => s.communityDiffLanguage,
              CommunityDiffFieldName.tags => s.communityDiffTags,
              CommunityDiffFieldName.unknown => s.communityDiffTitle,
            }, style: theme.textTheme.titleSmall),
            _ChangeSide(label: s.communityDiffBefore, excerpts: change.before),
            _ChangeSide(label: s.communityDiffAfter, excerpts: change.after),
          ],
        ],
      ),
    );
  }
}

class _ChangeSide extends StatelessWidget {
  const _ChangeSide({required this.label, required this.excerpts});

  final String label;
  final List<CommunityDiffExcerpt> excerpts;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: ReadingLayout.gap),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(label, style: theme.textTheme.labelLarge),
          if (excerpts.isEmpty) Text(stringsOf(context).communityDiffEmptyField),
          for (final part in excerpts)
            if (part.code)
              Container(
                padding: const EdgeInsets.all(ReadingLayout.gap),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(part.text, style: ReadingLayout.stripCode, textDirection: TextDirection.ltr),
              )
            else
              Text(part.text),
        ],
      ),
    );
  }
}
