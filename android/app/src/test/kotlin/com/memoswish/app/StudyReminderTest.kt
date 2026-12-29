package com.memoswish.app

import android.Manifest
import android.app.Activity
import android.app.AlarmManager
import android.app.Application
import android.app.NotificationManager
import android.content.Intent
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.Calendar
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [24, 28, 35])
class StudyReminderTest {
    private val app: Application = RuntimeEnvironment.getApplication()
    private val alarms = shadowOf(app.getSystemService(AlarmManager::class.java))
    private val notifications = shadowOf(app.getSystemService(NotificationManager::class.java))
    private var time = at(9, 0)
    private val reminder = StudyReminder(app) { time }

    private fun at(hour: Int, minute: Int, day: Int = 10): Long = Calendar.getInstance().run {
        clear()
        set(2026, Calendar.MARCH, day, hour, minute)
        timeInMillis
    }

    private fun scheduled(): Long = alarms.scheduledAlarms.single().triggerAtMs

    @Test
    fun remindsTodayWhenTheTimeIsStillAheadAndTomorrowOtherwise() {
        reminder.set(20 * 60 + 30, "Memoswish", "Time to study")
        assertEquals(at(20, 30), scheduled())
        time = at(20, 30)
        reminder.schedule()
        assertEquals(at(20, 30, 11), scheduled())
    }

    @Test
    fun showsOneReminderAndPlansTheNextDay() {
        reminder.set(9 * 60 + 1, "Memoswish", "Time to study")
        time = at(9, 1)
        reminder.fire()
        val shown = notifications.allNotifications.single()
        assertEquals("Time to study", shown.extras.getCharSequence("android.text").toString())
        assertEquals(at(9, 1, 11), scheduled())
    }

    @Test
    fun staysQuietOnADayThatWasAlreadyStudied() {
        reminder.set(20 * 60, "Memoswish", "Time to study")
        reminder.studied()
        time = at(20, 0)
        reminder.fire()
        assertTrue(notifications.allNotifications.isEmpty())
        time = at(20, 0, 11)
        reminder.fire()
        assertEquals(1, notifications.allNotifications.size)
        reminder.studied()
        assertTrue(notifications.allNotifications.isEmpty())
    }

    @Test
    fun studyingPastMidnightStillCountsForTheDayBefore() {
        reminder.set(20 * 60, "Memoswish", "Time to study")
        time = at(1, 0, 11)
        reminder.studied()
        time = at(20, 0, 11)
        reminder.fire()
        assertEquals(1, notifications.allNotifications.size)
    }

    @Test
    fun staysQuietUntilACardIsDue() {
        reminder.set(20 * 60, "Memoswish", "Time to study")
        reminder.quietUntil(at(4, 0, 12))
        time = at(20, 0, 11)
        reminder.fire()
        assertTrue(notifications.allNotifications.isEmpty())
        time = at(20, 0, 12)
        reminder.fire()
        assertEquals(1, notifications.allNotifications.size)
    }

    @Test
    fun remindsAgainAsSoonAsThereIsSomethingToStudy() {
        reminder.set(20 * 60, "Memoswish", "Time to study")
        reminder.quietUntil(at(4, 0, 20))
        reminder.quietUntil(null)
        time = at(20, 0)
        reminder.fire()
        assertEquals(1, notifications.allNotifications.size)
    }

    @Test
    fun turningItOffRemovesTheAlarm() {
        reminder.set(20 * 60, "Memoswish", "Time to study")
        reminder.clear()
        assertTrue(alarms.scheduledAlarms.isEmpty())
        assertNull(reminder.state()["minutes"])
        time = at(20, 0)
        reminder.fire()
        assertTrue(notifications.allNotifications.isEmpty())
    }

    @Test
    fun aRestartPlansTheReminderAgain() {
        StudyReminderReceiver().onReceive(app, Intent(Intent.ACTION_BOOT_COMPLETED))
        assertTrue(alarms.scheduledAlarms.isEmpty())
        reminder.set(20 * 60, "Memoswish", "Time to study")
        assertNotNull(alarms.nextScheduledAlarm)
        assertTrue(alarms.scheduledAlarms.isEmpty())
        StudyReminderReceiver().onReceive(app, Intent(Intent.ACTION_BOOT_COMPLETED))
        assertEquals(1, alarms.scheduledAlarms.size)
        assertTrue(notifications.allNotifications.isEmpty())
    }

    @Test
    @Config(sdk = [35])
    fun asksForPermissionOnceAndReportsTheAnswer() {
        val activity = Robolectric.buildActivity(Activity::class.java).setup().get()
        val channel = StudyReminderChannel(activity)
        val answers = mutableListOf<Any?>()
        val result = object : MethodChannel.Result {
            override fun success(result: Any?) { answers += result }
            override fun error(code: String, message: String?, details: Any?) = throw AssertionError(code)
            override fun notImplemented() = throw AssertionError("notImplemented")
        }
        channel.handle(MethodCall("allow", null), result)
        assertTrue(answers.isEmpty())
        assertNotNull(shadowOf(activity).lastRequestedPermission)
        assertFalse(channel.onPermissionResult(1))
        assertTrue(channel.onPermissionResult(StudyReminderChannel.REQUEST))
        assertEquals(1, answers.size)
        shadowOf(app).grantPermissions(Manifest.permission.POST_NOTIFICATIONS)
        channel.handle(MethodCall("allow", null), result)
        assertEquals(2, answers.size)
    }
}
