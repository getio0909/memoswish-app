import 'package:flutter/services.dart';

import '../../core/clock.dart';
import '../../domain/ports/study_reminder.dart';

class AndroidStudyReminder implements StudyReminder {
  AndroidStudyReminder(this._clock);
  static const channel = MethodChannel('com.memoswish.app/study-reminder');
  final Clock _clock;
  DateTime? _studied;
  (DateTime?,)? _quiet;

  Future<StudyReminderState> _call(String method, [Map<String, Object>? arguments]) async {
    final state = await channel.invokeMapMethod<String, Object?>(method, arguments);
    return StudyReminderState(minutes: state?['minutes'] as int?, allowed: state?['allowed'] as bool? ?? true);
  }

  /// 失败时只影响今天是否多提醒一次。
  Future<void> _tell(String method, [Object? argument]) async {
    try {
      await channel.invokeMethod<void>(method, argument);
    } on PlatformException {
      // 同上。
    } on MissingPluginException {
      // 同上。
    }
  }

  @override
  Future<StudyReminderState> state() => _call('state');
  @override
  Future<StudyReminderState> allow() => _call('allow');
  @override
  Future<StudyReminderState> set(int minutes, {required String title, required String text}) =>
      _call('set', {'minutes': minutes, 'title': title, 'text': text});
  @override
  Future<StudyReminderState> clear() => _call('clear');

  @override
  Future<void> studied() async {
    final now = _clock.nowUtc().toLocal();
    final today = DateTime(now.year, now.month, now.day);
    if (_studied == today) return;
    _studied = today;
    await _tell('studied');
  }

  @override
  Future<void> quietUntil(DateTime? until) async {
    if (_quiet == (until,)) return;
    _quiet = (until,);
    await _tell('quietUntil', until?.millisecondsSinceEpoch);
  }
}
