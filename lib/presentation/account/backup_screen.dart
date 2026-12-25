import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../engine/backup/study_backup.dart';
import '../content/content_providers.dart';
import '../l10n/localization.dart';
import '../layout/reading_layout.dart';
import '../layout/screen_list.dart';
import '../providers.dart';

/// 把全部卡组和学习进度存成一个文件，或从文件恢复。
class BackupScreen extends ConsumerStatefulWidget {
  const BackupScreen({super.key});
  @override
  ConsumerState<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends ConsumerState<BackupScreen> {
  bool _busy = false;
  BackupStep? _step;
  List<String> _result = const [];

  Future<void> _run(Future<List<String>?> Function() work) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _result = const [];
    });
    List<String>? result;
    try {
      result = await work();
    } on BackupUnreadable catch (error) {
      if (mounted) result = [error.newer ? stringsOf(context).backupNewer : stringsOf(context).backupUnreadable];
    } catch (_) {
      if (mounted) result = [stringsOf(context).backupInterrupted];
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _step = null;
      _result = result ?? const [];
    });
  }

  void _onStep(BackupStep step) {
    if (mounted) setState(() => _step = step);
  }

  Future<void> _save() => _run(() async {
    final summary = BackupSummary();
    final now = ref.read(clockProvider).nowUtc();
    final lines = StudyBackup(ref.read(studyBackupRepositoryProvider)).save(now, summary, _onStep);
    final day = DateFormat('yyyy-MM-dd', 'en').format(now.toLocal());
    final delivered = await ref.read(backupFilesProvider).shareLines('Memoswish backup $day.jsonl', lines);
    if (!delivered || !mounted) return null;
    final s = stringsOf(context);
    return [
      s.backupSaved(summary.decks, summary.progressCards),
      if (summary.withoutMedia.isNotEmpty) s.backupWithoutMedia(summary.withoutMedia.join(', ')),
      if (summary.failed.isNotEmpty) s.backupFailed(summary.failed.join(', ')),
    ];
  });

  Future<void> _restore() => _run(() async {
    final lines = await ref.read(backupFilesProvider).pickLines();
    if (lines == null) return null;
    final summary = await StudyBackup(ref.read(studyBackupRepositoryProvider)).restore(lines, _onStep);
    if (!mounted) return null;
    final s = stringsOf(context);
    return [
      s.backupRestored(summary.decks, summary.progressCards),
      if (summary.alreadyHere > 0) s.backupAlreadyHere(summary.alreadyHere),
      if (summary.failed.isNotEmpty) s.backupFailed(summary.failed.join(', ')),
    ];
  });

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final step = _step;
    final progress = ref.watch(sessionProvider)?.serverInfo.supportsStudyProgress ?? false;
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: ReadingLayout.appBar(context, title: s.backupTitle),
        body: ScreenList(
          padding: const EdgeInsets.all(16),
          children: [
            Text(s.backupIntro),
            if (!progress) ...[const SizedBox(height: 12), Text(s.backupNoProgress)],
            const SizedBox(height: 16),
            FilledButton.icon(
              key: const ValueKey('backup-save'),
              onPressed: _busy ? null : _save,
              icon: const Icon(Icons.save_alt),
              label: Text(s.backupSave),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: const ValueKey('backup-restore'),
              onPressed: _busy ? null : _restore,
              icon: const Icon(Icons.settings_backup_restore),
              label: Text(s.backupRestore),
            ),
            if (_busy) ...[
              const SizedBox(height: 16),
              LinearProgressIndicator(value: step == null || step.total == 0 ? null : step.done / step.total),
              if (step != null) ...[
                const SizedBox(height: 8),
                Text(s.backupStep(step.done + 1, step.total, step.deck)),
              ],
            ],
            for (final line in _result) ...[
              const SizedBox(height: 16),
              Semantics(liveRegion: true, child: Text(line, key: const ValueKey('backup-result'))),
            ],
            const SizedBox(height: 24),
            Text(s.backupStays, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}
