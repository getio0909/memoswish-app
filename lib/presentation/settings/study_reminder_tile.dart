import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/ports/study_reminder.dart';
import '../l10n/localization.dart';
import '../providers.dart';

/// 每日提醒开关；打开后点这一行改时间。只在支持的平台显示。
class StudyReminderTile extends ConsumerStatefulWidget {
  const StudyReminderTile({super.key});
  @override
  ConsumerState<StudyReminderTile> createState() => _StudyReminderTileState();
}

class _StudyReminderTileState extends ConsumerState<StudyReminderTile> with WidgetsBindingObserver {
  static const _defaultMinutes = 20 * 60;
  StudyReminderState? _state;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // 用户可能刚从系统设置里改了通知权限。
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  Future<void> _load() async {
    final reminder = ref.read(studyReminderProvider);
    if (reminder != null && !_busy) await _run(reminder.state);
  }

  Future<void> _run(Future<StudyReminderState?> Function() work) async {
    setState(() => _busy = true);
    try {
      final state = await work();
      if (mounted && state != null) setState(() => _state = state);
    } catch (_) {
      // 平台通道不可用时保持原状态，这一行不显示。
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<StudyReminderState> _save(StudyReminder reminder, int minutes) {
    final s = stringsOf(context);
    return reminder.set(minutes, title: s.appName, text: s.reminderNotification);
  }

  void _toggle(StudyReminder reminder, bool on) => _run(() async {
    if (!on) return reminder.clear();
    await reminder.allow();
    return mounted ? _save(reminder, _defaultMinutes) : null;
  });

  Future<void> _pickTime(StudyReminder reminder, int minutes) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60),
    );
    if (picked != null && mounted) await _run(() => _save(reminder, picked.hour * 60 + picked.minute));
  }

  @override
  Widget build(BuildContext context) {
    final reminder = ref.watch(studyReminderProvider);
    final state = _state;
    if (reminder == null || state == null) return const SizedBox.shrink();
    final s = stringsOf(context);
    final minutes = state.minutes;
    final time = minutes == null ? null : TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60).format(context);
    return Column(
      children: [
        SwitchListTile(
          key: const ValueKey('study-reminder'),
          secondary: const Icon(Icons.notifications_outlined),
          title: Text(s.reminderTitle),
          subtitle: Text(minutes != null && !state.allowed ? s.reminderBlocked : s.reminderHint),
          value: minutes != null,
          onChanged: _busy ? null : (on) => _toggle(reminder, on),
        ),
        if (minutes != null)
          ListTile(
            key: const ValueKey('study-reminder-time'),
            leading: const Icon(Icons.schedule_outlined),
            title: Text(s.reminderTime),
            trailing: Text(time!, style: Theme.of(context).textTheme.bodyLarge),
            onTap: _busy ? null : () => _pickTime(reminder, minutes),
          ),
      ],
    );
  }
}
