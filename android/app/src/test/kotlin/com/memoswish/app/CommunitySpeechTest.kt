package com.memoswish.app

import android.app.Activity
import android.content.Intent
import android.content.pm.ResolveInfo
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.os.Looper
import android.speech.tts.TextToSpeech
import android.speech.tts.Voice
import android.view.accessibility.AccessibilityManager
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.Locale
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
import org.robolectric.annotation.Implementation
import org.robolectric.annotation.Implements
import org.robolectric.shadows.ShadowTextToSpeech

@RunWith(RobolectricTestRunner::class)
class CommunitySpeechTest {
    private fun voice(tag: String, name: String = tag, online: Boolean = false, installed: Boolean = true) =
        Voice(name, Locale.forLanguageTag(tag), Voice.QUALITY_NORMAL, Voice.LATENCY_NORMAL, online,
            if (installed) emptySet() else setOf(TextToSpeech.Engine.KEY_FEATURE_NOT_INSTALLED))

    private fun installTtsService(activity: Activity) {
        val service = ServiceInfo().apply {
            packageName = "org.example.tts"
            name = "SpeechService"
            exported = true
        }
        shadowOf(activity.packageManager).addResolveInfoForIntent(
            Intent(TextToSpeech.Engine.INTENT_ACTION_TTS_SERVICE),
            ResolveInfo().apply { serviceInfo = service },
        )
    }

    @Test
    @Config(sdk = [28, 35])
    fun queriesRegisteredTtsServicesBeforeInitialization() {
        val activity = Robolectric.buildActivity(Activity::class.java).setup().get()
        val speech = CommunitySpeech(activity)
        assertFalse(speech.hasLocalService())
        speech.resume()
        try {
            assertEquals("noService", speak(speech, "1", automatic = false).errorCode)
            installTtsService(activity)
            assertTrue(speech.hasLocalService())
        } finally {
            speech.close()
        }
    }

    @Test
    fun exactVoiceWinsAndEnglishFallbackUsesInstalledVoice() {
        val us = voice("en-US")
        val gb = voice("en-GB")
        assertEquals(gb, selectPronunciationVoice(Locale.UK, setOf(us, gb)))
        assertEquals(us, selectPronunciationVoice(Locale.forLanguageTag("en-AU"), setOf(gb, us)))
        assertEquals(gb, selectPronunciationVoice(Locale.US, setOf(voice("en-US", online = true), gb)))
        assertEquals(gb, selectPronunciationVoice(Locale.US, setOf(voice("en-US", installed = false), gb)))
    }

    @Test
    fun mandarinNeverFallsBackToHongKongOrCantonese() {
        val cantonese = voice("yue-HK")
        val hongKong = voice("zh-HK")
        val mandarin = voice("zh-Hans-CN")
        val china = Locale.SIMPLIFIED_CHINESE
        assertNull(selectPronunciationVoice(china, setOf(cantonese, hongKong)))
        assertEquals(mandarin, selectPronunciationVoice(china, setOf(cantonese, hongKong, mandarin)))
        assertEquals(cantonese, selectPronunciationVoice(Locale.forLanguageTag("yue-HK"), setOf(mandarin, cantonese)))
        assertNull(selectPronunciationVoice(Locale.JAPAN, setOf(mandarin)))
    }

    @Test
    @Config(sdk = [35], shadows = [SpeechEngineShadow::class])
    fun touchExplorationStopsAnActiveAutomaticUtteranceButKeepsExplicitSpeech() {
        val activity = Robolectric.buildActivity(Activity::class.java).setup().get()
        installTtsService(activity)
        val accessibility = shadowOf(activity.getSystemService(AccessibilityManager::class.java)!!)
        val main = shadowOf(Looper.getMainLooper())
        val speech = CommunitySpeech(activity)
        ShadowTextToSpeech.addVoice(voice("en-US"))
        speech.resume()
        try {
            val automatic = speak(speech, "1", automatic = true)
            val engine = shadowOf(ShadowTextToSpeech.getLastTextToSpeechInstance())
            engine.onInitListener.onInit(TextToSpeech.SUCCESS)
            main.runOneTask()
            assertEquals("represent", engine.lastSpokenText)
            assertFalse(engine.isStopped)
            assertEquals(0, automatic.completions)

            accessibility.setTouchExplorationEnabled(true)
            assertTrue(engine.isStopped)
            assertEquals(1, automatic.completions)
            main.idle()
            assertEquals(1, automatic.completions)

            val explicit = speak(speech, "2", automatic = false)
            assertFalse(engine.isStopped)
            accessibility.setTouchExplorationEnabled(false)
            accessibility.setTouchExplorationEnabled(true)
            assertFalse(engine.isStopped)
            assertEquals(0, explicit.completions)
            main.idle()
            assertEquals(1, explicit.completions)
        } finally {
            speech.close()
        }
    }

    private fun speak(speech: CommunitySpeech, id: String, automatic: Boolean): SpeechResult {
        val result = SpeechResult()
        val args = mapOf("id" to id, "text" to "represent", "language" to "en-US",
            "automatic" to automatic, "managedFocus" to true)
        speech.handle(MethodCall("speak", args), result)
        return result
    }

    private class SpeechResult : MethodChannel.Result {
        var completions = 0
        var errorCode: String? = null
        override fun success(result: Any?) { completions++ }
        override fun error(code: String, message: String?, details: Any?) { errorCode = code }
        override fun notImplemented() = error("Speech method not implemented")
    }

    @Implements(TextToSpeech::class)
    class SpeechEngineShadow : ShadowTextToSpeech() {
        @Implementation
        protected fun setAudioAttributes(attributes: AudioAttributes) = TextToSpeech.SUCCESS

        @Implementation
        protected fun setSpeechRate(rate: Float) = TextToSpeech.SUCCESS
    }
}
