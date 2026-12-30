package com.memoswish.app

import android.Manifest
import android.app.Activity
import android.provider.Settings
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [24, 28, 35])
class VoiceRecorderTest {
    private class Answer : MethodChannel.Result {
        var value: Any? = null
        var code: String? = null
        var answers = 0

        override fun success(result: Any?) {
            answers++
            value = result
        }

        override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {
            answers++
            code = errorCode
        }

        override fun notImplemented() {
            answers++
            code = "notImplemented"
        }
    }

    private val activity: Activity = Robolectric.buildActivity(Activity::class.java).setup().get()
    private val recorder = VoiceRecorder(activity)

    private fun call(method: String, arguments: Any? = null) = Answer().also { recorder.handle(MethodCall(method, arguments), it) }

    /** 从第一段开始喂音量，返回停下来时过了多少毫秒；一直没停返回 null。 */
    private fun stop(vararg parts: Pair<Int, Double>): Int? {
        val end = SpeechEnd(frameMs = 40, quietMs = 900, waitMs = 5000)
        var elapsed = 0
        for ((ms, level) in parts) {
            repeat(ms / 40) {
                elapsed += 40
                if (end.ended(level)) return elapsed
            }
        }
        return null
    }

    @Test
    fun `stops a moment after the word`() {
        assertEquals(400 + 600 + 920, stop(400 to 0.002, 600 to 0.2, 3000 to 0.002))
        // 屋里有点吵也一样；词中间的停顿不算说完。
        assertEquals(1000 + 400 + 920, stop(1000 to 0.01, 400 to 0.15, 3000 to 0.01))
        assertEquals(1800 + 920, stop(400 to 0.002, 400 to 0.2, 600 to 0.002, 400 to 0.2, 3000 to 0.002))
        // 一点下去就开口。
        assertEquals(600 + 920, stop(600 to 0.2, 3000 to 0.002))
    }

    @Test
    fun `gives up when nothing is said and keeps going while someone speaks`() {
        assertEquals(5000, stop(9000 to 0.001))
        // 一声响不算说话。
        assertEquals(5000, stop(1000 to 0.001, 40 to 0.5, 9000 to 0.001))
        assertNull(stop(400 to 0.002, 9000 to 0.2))
    }

    @Test
    fun `asks for the microphone once and says why it cannot listen`() {
        val first = call("record")
        val request = shadowOf(activity).lastRequestedPermission
        assertEquals(listOf(Manifest.permission.RECORD_AUDIO), request.requestedPermissions.toList())
        assertEquals("busy", call("record").code)
        assertEquals(0, first.answers)

        assertFalse(recorder.onPermissionResult(request.requestCode + 1))
        shadowOf(activity.packageManager).setShouldShowRequestPermissionRationale(Manifest.permission.RECORD_AUDIO, true)
        assertTrue(recorder.onPermissionResult(request.requestCode))
        assertEquals("denied", first.code)

        val second = call("record")
        shadowOf(activity.packageManager).setShouldShowRequestPermissionRationale(Manifest.permission.RECORD_AUDIO, false)
        recorder.onPermissionResult(request.requestCode)
        assertEquals("blocked", second.code)
        // 迟到的结果没有对应的请求。
        assertTrue(recorder.onPermissionResult(request.requestCode))
        assertEquals(1, second.answers)
    }

    @Test
    fun `leaving while the permission is asked does not start listening later`() {
        val first = call("record")
        val request = shadowOf(activity).lastRequestedPermission
        call("cancel")
        assertEquals(1, first.answers)
        assertNull(first.code)
        shadowOf(activity.application).grantPermissions(Manifest.permission.RECORD_AUDIO)
        assertTrue(recorder.onPermissionResult(request.requestCode))
        assertEquals(1, first.answers)
        assertEquals(1, call("finish").answers)
    }

    @Test
    fun `opens this app in the system settings`() {
        call("settings")
        val opened = shadowOf(activity).nextStartedActivity
        assertEquals(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, opened.action)
        assertEquals("package:${activity.packageName}", opened.dataString)
        assertEquals("notImplemented", call("unknown").code)
    }

    @Test
    fun `an empty recording ends at once and stopping is always answered`() {
        assertEquals(1, call("play", ByteArray(0)).answers)
        assertEquals(1, call("stopPlaying").answers)
        assertEquals(1, call("finish").answers)
        assertEquals(1, call("cancel").answers)
    }
}
