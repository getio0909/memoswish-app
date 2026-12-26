import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../engine/backup/study_backup.dart';
import '../content/content_providers.dart';
import '../l10n/localization.dart';
import '../layout/notice.dart';
import '../layout/reading_layout.dart';
import '../layout/screen_list.dart';
import '../layout/section_card.dart';
import '../layout/setting_row.dart';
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
          spacing: ReadingLayout.sectionGap,
          children: [
            Text(s.backupIntro, style: Theme.of(context).textTheme.bodyMedium),
            if (!progress) Notice(message: s.backupNoProgress, tone: NoticeTone.warning),
            SectionCard.rows(
              footnote: s.backupStays,
              children: [
                SettingRow(
                  key: const ValueKey('backup-save'),
                  icon: Icons.save_alt,
                  title: s.backupSave,
                  hint: s.backupSaveHint,
                  enabled: !_busy,
                  trailing: const SizedBox.shrink(),
                  onTap: _save,
                ),
                SettingRow(
                  key: const ValueKey('backup-restore'),
                  icon: Icons.settings_backup_restore,
                  title: s.backupRestore,
                  hint: s.backupRestoreHint,
                  enabled: !_busy,
                  trailing: const SizedBox.shrink(),
                  onTap: _restore,
                ),
              ],
            ),
            if (_busy)
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: ReadingLayout.gap,
                children: [
                  LinearProgressIndicator(value: step == null || step.total == 0 ? null : step.done / step.total),
                  if (step != null) Text(s.backupStep(step.done + 1, step.total, step.deck)),
                ],
              ),
            if (_result.isNotEmpty)
              Semantics(
                liveRegion: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: ReadingLayout.gap,
                  children: [
                    for (final line in _result) Notice(message: line, messageKey: const ValueKey('backup-result')),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
