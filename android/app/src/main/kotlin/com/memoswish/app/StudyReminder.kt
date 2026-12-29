package com.memoswish.app

import android.Manifest
import android.app.Activity
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.Calendar

/** 每天在所选时间提醒一次学习，当天已经学过或没有卡片可学就跳过。时间大致准确即可，因此不申请精确闹钟权限。 */
internal class StudyReminder(
    private val context: Context,
    private val now: () -> Long = System::currentTimeMillis,
) {
    private val store = context.getSharedPreferences("study_reminder", Context.MODE_PRIVATE)
    private val alarms = context.getSystemService(AlarmManager::class.java)
    private val notifications = context.getSystemService(NotificationManager::class.java)

    fun state(): Map<String, Any?> = mapOf(
        "minutes" to if (store.contains(MINUTES)) store.getInt(MINUTES, 0) else null,
        "allowed" to notifications.areNotificationsEnabled(),
    )

    fun set(minutes: Int, title: String, text: String) {
        store.edit().putInt(MINUTES, minutes.coerceIn(0, 24 * 60 - 1)).putString(TITLE, title).putString(TEXT, text)
            .apply()
        schedule()
    }

    fun clear() {
        store.edit().remove(MINUTES).apply()
        alarms.cancel(alarm())
        notifications.cancel(NOTIFICATION)
    }

    fun studied() {
        store.edit().putInt(STUDIED, day(now())).apply()
        notifications.cancel(NOTIFICATION)
    }

    /** 这个时刻之前没有卡片可学；为空表示现在就有。 */
    fun quietUntil(until: Long?) {
        store.edit().apply { if (until == null) remove(QUIET) else putLong(QUIET, until) }.apply()
    }

    fun schedule() {
        if (!store.contains(MINUTES)) return
        alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next(), alarm())
    }

    /** 闹钟到点：需要时提醒，并安排下一天。 */
    fun fire() {
        if (!store.contains(MINUTES)) return
        if (store.getInt(STUDIED, -1) != day(now()) && now() >= store.getLong(QUIET, 0)) show()
        schedule()
    }

    private fun next(): Long {
        val minutes = store.getInt(MINUTES, 0)
        val time = Calendar.getInstance().apply {
            timeInMillis = now()
            set(Calendar.HOUR_OF_DAY, minutes / 60)
            set(Calendar.MINUTE, minutes % 60)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }
        // 按日历加一天，夏令时切换前后仍是同一个钟点。
        if (time.timeInMillis <= now()) time.add(Calendar.DAY_OF_YEAR, 1)
        return time.timeInMillis
    }

    /** 学习日从凌晨 4 点开始，与服务端一致：零点以后还在学，不算学过了第二天。 */
    private fun day(time: Long): Int = Calendar.getInstance().run {
        timeInMillis = time
        add(Calendar.HOUR_OF_DAY, -4)
        get(Calendar.YEAR) * 1000 + get(Calendar.DAY_OF_YEAR)
    }

    private fun show() {
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            notifications.createNotificationChannel(
                NotificationChannel(CHANNEL, store.getString(TITLE, null), NotificationManager.IMPORTANCE_DEFAULT),
            )
            Notification.Builder(context, CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
        }
        val open = context.packageManager.getLaunchIntentForPackage(context.packageName)
        builder.setSmallIcon(R.drawable.brand_monochrome)
            .setContentTitle(store.getString(TITLE, null))
            .setContentText(store.getString(TEXT, null))
            .setAutoCancel(true)
        if (open != null) builder.setContentIntent(PendingIntent.getActivity(context, 0, open, FLAGS))
        notifications.notify(NOTIFICATION, builder.build())
    }

    private fun alarm(): PendingIntent = PendingIntent.getBroadcast(
        context,
        0,
        Intent(context, StudyReminderReceiver::class.java).setAction(StudyReminderReceiver.REMIND),
        FLAGS,
    )

    private companion object {
        const val MINUTES = "minutes"
        const val TITLE = "title"
        const val TEXT = "text"
        const val STUDIED = "studied"
        const val QUIET = "quiet_until"
        const val CHANNEL = "study_reminder"
        const val NOTIFICATION = 1
        const val FLAGS = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
    }
}

/** 闹钟在重启、升级或改动系统时间后会丢失或错位，收到这些广播时重新安排。 */
class StudyReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val reminder = StudyReminder(context)
        if (intent.action == REMIND) reminder.fire() else reminder.schedule()
    }

    companion object {
        const val REMIND = "com.memoswish.app.STUDY_REMINDER"
    }
}

/** Dart 端的提醒设置；Android 13 起需要先取得通知权限。 */
internal class StudyReminderChannel(private val activity: Activity) {
    private val reminder by lazy { StudyReminder(activity.applicationContext) }
    private var permission: MethodChannel.Result? = null

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "state" -> result.success(reminder.state())
            "allow" -> allow(result)
            "set" -> {
                reminder.set(call.argument<Int>("minutes")!!, call.argument<String>("title")!!, call.argument<String>("text")!!)
                result.success(reminder.state())
            }
            "clear" -> {
                reminder.clear()
                result.success(reminder.state())
            }
            "studied" -> {
                reminder.studied()
                result.success(null)
            }
            "quietUntil" -> {
                reminder.quietUntil((call.arguments as Number?)?.toLong())
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun allow(result: MethodChannel.Result) {
        val granted = Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU ||
            activity.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
        if (granted || permission != null) {
            result.success(reminder.state())
            return
        }
        permission = result
        activity.requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQUEST)
    }

    fun onPermissionResult(requestCode: Int): Boolean {
        if (requestCode != REQUEST) return false
        permission?.success(reminder.state())
        permission = null
        return true
    }

    companion object {
        const val REQUEST = 0x4d53
    }
}
