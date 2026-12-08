package com.memoswish.app

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import android.speech.tts.Voice
import android.view.accessibility.AccessibilityManager
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.IllformedLocaleException
import java.util.Locale

// 使用确切语言标签排序。普通话的兜底不接受香港或粤语语音。
internal fun pronunciationVoiceTags(locale: Locale): List<String> {
    val exact = locale.toLanguageTag()
    return when (locale.language) {
        "en" -> listOf(exact, "en-US", "en-GB")
        "zh", "cmn" -> {
            val mandarin = listOf("zh-CN", "zh-Hans-CN", "cmn-CN", "cmn-Hans-CN")
            if (locale.country in setOf("CN", "SG", "TW")) listOf(exact) + mandarin else mandarin
        }
        else -> listOf(exact)
    }.distinct()
}

internal fun selectPronunciationVoice(locale: Locale, voices: Set<Voice>): Voice? {
    val available = voices.filter {
        !it.isNetworkConnectionRequired && TextToSpeech.Engine.KEY_FEATURE_NOT_INSTALLED !in it.features.orEmpty()
    }
    return pronunciationVoiceTags(locale).firstNotNullOfOrNull { tag ->
        available.filter { it.locale.toLanguageTag().equals(tag, ignoreCase = true) }
            .sortedWith(compareByDescending<Voice> { it.quality }.thenBy { it.name })
            .firstOrNull()
    }
}

class CommunitySpeech(private val activity: Activity) {
    private data class Request(
        val id: String,
        val text: String,
        val locale: Locale,
        val rate: Float,
        val automatic: Boolean,
        val managedFocus: Boolean,
        val result: MethodChannel.Result
    )

    private val main = Handler(Looper.getMainLooper())
    private val audio = activity.getSystemService(AudioManager::class.java)
    private val accessibility = activity.getSystemService(AccessibilityManager::class.java)
    private val attributes = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_MEDIA)
        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
        .build()
    private val noisy = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) = stop()
    }

    // Flutter 的无障碍状态可能滞后，系统通知到达时只停止自动发音。
    private var accessibilityEvents: EventChannel.EventSink? = null
    private val touchExplorationListener = AccessibilityManager.TouchExplorationStateChangeListener { enabled ->
        publishTouchExploration(enabled)
    }
    private val accessibilityListener = AccessibilityManager.AccessibilityStateChangeListener { enabled ->
        publishTouchExploration(enabled && touchExploration())
    }

    private var engine: TextToSpeech? = null
    private var ready = false
    private var resumed = false
    private var request: Request? = null
    private var focus: AudioFocusRequest? = null
    private var focusListener: AudioManager.OnAudioFocusChangeListener? = null

    fun listenForAccessibility(events: EventChannel.EventSink?) {
        accessibilityEvents = events
        events?.success(touchExploration())
    }

    private fun publishTouchExploration(enabled: Boolean) {
        cancelAutomaticSpeech(enabled)
        accessibilityEvents?.success(enabled)
    }

    fun resume() {
        resumed = true
        publishTouchExploration(touchExploration())
        accessibility?.addTouchExplorationStateChangeListener(touchExplorationListener)
        accessibility?.addAccessibilityStateChangeListener(accessibilityListener)
        val filter = IntentFilter(AudioManager.ACTION_AUDIO_BECOMING_NOISY)
        if (Build.VERSION.SDK_INT >= 33) activity.registerReceiver(noisy, filter, Context.RECEIVER_NOT_EXPORTED)
        else activity.registerReceiver(noisy, filter)
    }

    fun pause() {
        resumed = false
        accessibility?.removeTouchExplorationStateChangeListener(touchExplorationListener)
        accessibility?.removeAccessibilityStateChangeListener(accessibilityListener)
        stop()
        activity.unregisterReceiver(noisy)
    }

    fun close() {
        if (resumed) pause()
        engine?.shutdown()
        engine = null
        ready = false
        accessibilityEvents = null
    }

    fun stop() {
        val previous = request
        request = null
        if (previous != null) {
            if (ready) engine?.stop()
            previous.result.success(null)
        }
        releaseFocus()
    }

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "stop" -> {
                if (request?.id == call.argument<String>("id")) stop()
                result.success(null)
            }
            "touchExploration" -> result.success(touchExploration())
            "settings" -> openSettings(result)
            "speak" -> speak(call, result)
            else -> result.notImplemented()
        }
    }

    // 查询系统注册的服务，将缺少服务与缺少特定音色分开处理。
    @Suppress("DEPRECATION")
    internal fun hasLocalService(): Boolean {
        val intent = Intent(TextToSpeech.Engine.INTENT_ACTION_TTS_SERVICE)
        val packages = activity.packageManager
        return if (Build.VERSION.SDK_INT >= 33) {
            packages.queryIntentServices(intent, PackageManager.ResolveInfoFlags.of(0)).isNotEmpty()
        } else {
            packages.queryIntentServices(intent, 0).isNotEmpty()
        }
    }

    private fun openSettings(result: MethodChannel.Result) {
        try {
            activity.startActivity(Intent("com.android.settings.TTS_SETTINGS"))
        } catch (_: ActivityNotFoundException) {
            try {
                activity.startActivity(Intent(Settings.ACTION_SETTINGS))
            } catch (_: ActivityNotFoundException) {
                result.error("unavailable", "Text-to-speech settings unavailable", null)
                return
            }
        }
        result.success(null)
    }

    private fun speak(call: MethodCall, result: MethodChannel.Result) {
        val id = call.argument<String>("id").orEmpty()
        val text = call.argument<String>("text").orEmpty()
        val tag = call.argument<String>("language").orEmpty()
        val locale = try {
            Locale.Builder().setLanguageTag(tag).build()
        } catch (_: IllformedLocaleException) {
            Locale.ROOT
        }
        if (id.isEmpty() || text.isBlank() || text.length > 16000 || tag.length > 64 ||
            locale.language in setOf("", "und", "mul", "zxx", "mis")) {
            result.error("invalid", "Invalid pronunciation request", null)
            return
        }
        val automatic = call.argument<Boolean>("automatic") == true
        if (!resumed || (automatic && touchExploration())) {
            result.success(null)
            return
        }
        stop()
        if (!hasLocalService()) {
            result.error("noService", "No text-to-speech service installed", null)
            return
        }
        val rate = call.argument<Number>("rate")?.toFloat()?.takeIf { it.isFinite() } ?: 1.0f
        request = Request(id, text, locale, rate.coerceIn(0.5f, 2.0f), automatic,
            call.argument<Boolean>("managedFocus") == true, result)
        if (ready) {
            play()
        } else if (engine == null) {
            initialize()
        }
    }

    private fun cancelAutomaticSpeech(touchExplorationEnabled: Boolean) {
        if (touchExplorationEnabled && request?.automatic == true) stop()
    }

    private fun touchExploration() = accessibility?.isTouchExplorationEnabled == true

    private fun initialize() {
        // 初始化和进度回调可能在后台线程到达，统一回到活动线程后检查请求所有权。
        engine = TextToSpeech(activity.applicationContext) { status ->
            main.post {
                val speaker = engine ?: return@post
                if (status != TextToSpeech.SUCCESS ||
                    speaker.setAudioAttributes(attributes) != TextToSpeech.SUCCESS ||
                    speaker.setOnUtteranceProgressListener(listener) != TextToSpeech.SUCCESS) {
                    finish(request?.id, "unavailable")
                    speaker.shutdown()
                    engine = null
                    return@post
                }
                ready = true
                play()
            }
        }
    }

    private fun play() {
        val pending = request ?: return
        val speaker = engine ?: return
        if (!resumed || (pending.automatic && touchExploration())) {
            stop()
            return
        }
        val voice = selectPronunciationVoice(pending.locale, speaker.voices.orEmpty())
        if (voice == null || speaker.setVoice(voice) != TextToSpeech.SUCCESS) {
            finish(pending.id, "missingVoice")
            return
        }
        if (!pending.managedFocus && !acquireFocus(pending.id)) {
            finish(pending.id, "unavailable")
            return
        }
        if (speaker.setSpeechRate(pending.rate) != TextToSpeech.SUCCESS) {
            finish(pending.id, "unavailable")
            return
        }

        // 系统按 UTF-16 限制单次输入；按词或码点拆段，同一次请求只报告一次结束。
        val limit = TextToSpeech.getMaxSpeechInputLength()
        var start = 0
        while (start < pending.text.length) {
            var end = minOf(start + limit, pending.text.length)
            if (end < pending.text.length) {
                val boundary = pending.text.lastIndexOf(' ', end - 1)
                if (boundary > start) end = boundary + 1
                if (Character.isHighSurrogate(pending.text[end - 1])) end--
            }
            val id = "${pending.id}:$end"
            val mode = if (start == 0) TextToSpeech.QUEUE_FLUSH else TextToSpeech.QUEUE_ADD
            if (speaker.speak(pending.text.substring(start, end), mode, null, id) != TextToSpeech.SUCCESS) {
                finish(pending.id, "unavailable")
                return
            }
            start = end
        }
    }

    private val listener = object : UtteranceProgressListener() {
        override fun onStart(id: String) = Unit
        override fun onDone(id: String) {
            main.post {
                val pending = request ?: return@post
                if (id == "${pending.id}:${pending.text.length}") finish(pending.id)
            }
        }
        @Deprecated("Required by Android's utterance listener")
        override fun onError(id: String) = reportError(id, TextToSpeech.ERROR)
        override fun onError(id: String, code: Int) = reportError(id, code)
        override fun onStop(id: String, interrupted: Boolean) {
            main.post { finish(id.substringBefore(':')) }
        }
    }

    private fun reportError(id: String, code: Int) {
        main.post {
            finish(id.substringBefore(':'), if (code == TextToSpeech.ERROR_NOT_INSTALLED_YET) "missingVoice" else "unavailable")
        }
    }

    private fun finish(id: String?, error: String? = null) {
        val current = request ?: return
        if (id != current.id) return
        request = null
        if (error != null) engine?.stop()
        releaseFocus()
        if (error == null) current.result.success(null)
        else current.result.error(error, "On-device pronunciation unavailable", null)
    }

    @Suppress("DEPRECATION")
    private fun acquireFocus(id: String): Boolean {
        val manager = audio ?: return false
        val listener = AudioManager.OnAudioFocusChangeListener { change ->
            if (change < 0) main.post { if (request?.id == id) stop() }
        }
        val gain = AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK
        val status = if (Build.VERSION.SDK_INT >= 26) {
            val next = AudioFocusRequest.Builder(gain)
                .setAudioAttributes(attributes)
                .setWillPauseWhenDucked(true)
                .setOnAudioFocusChangeListener(listener, main)
                .build()
            focus = next
            manager.requestAudioFocus(next)
        } else manager.requestAudioFocus(listener, AudioManager.STREAM_MUSIC, gain)
        if (status != AudioManager.AUDIOFOCUS_REQUEST_GRANTED) {
            focus = null
            return false
        }
        focusListener = listener
        return true
    }

    @Suppress("DEPRECATION")
    private fun releaseFocus() {
        val listener = focusListener ?: return
        focusListener = null
        if (Build.VERSION.SDK_INT >= 26) focus?.let { audio?.abandonAudioFocusRequest(it) }
        else audio?.abandonAudioFocus(listener)
        focus = null
    }
}
