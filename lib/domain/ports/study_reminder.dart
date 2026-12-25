/// 每天一次的学习提醒，由系统保存和触发，不经过服务端。
library;

class StudyReminderState {
  const StudyReminderState({this.minutes, this.allowed = true});

  /// 当地时间从零点起的分钟数；为空表示没有打开。
  final int? minutes;

  /// 系统是否允许本应用显示通知。
  final bool allowed;
}

abstract interface class StudyReminder {
  Future<StudyReminderState> state();

  /// 请求显示通知的权限，返回请求后的状态。
  Future<StudyReminderState> allow();
  Future<StudyReminderState> set(int minutes, {required String title, required String text});
  Future<StudyReminderState> clear();

  /// 今天已经学过，今天不再提醒。
  Future<void> studied();
}
