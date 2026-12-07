package com.memoswish.app

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.speech.tts.TextToSpeech
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.Locale

// 只选本机已安装且无需联网的语音；页面或活动离开后立即撤销待播请求。
class CommunitySpeech(private val context: Context) {
    private var engine: TextToSpeech? = null
    private var generation = 0

    fun stop() {
        generation++
        engine?.stop()
        engine?.shutdown()
        engine = null
    }

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        if (call.method == "stop") {
            stop()
            result.success(null)
            return
        }
        if (call.method != "speak") {
            result.notImplemented()
            return
        }
        stop()
        val request = generation
        val text = call.argument<String>("text").orEmpty()
        val language = Locale.forLanguageTag(call.argument<String>("language").orEmpty())
        engine = TextToSpeech(context.applicationContext) { status ->
            Handler(Looper.getMainLooper()).post {
                val speaker = engine
                if (request != generation) {
                    result.success(null)
                    return@post
                }
                val voice = if (status == TextToSpeech.SUCCESS) speaker?.voices?.firstOrNull {
                    it.locale.language == language.language && !it.isNetworkConnectionRequired &&
                        TextToSpeech.Engine.KEY_FEATURE_NOT_INSTALLED !in it.features.orEmpty()
                } else null
                if (speaker == null || voice == null || speaker.setVoice(voice) != TextToSpeech.SUCCESS ||
                    speaker.speak(text, TextToSpeech.QUEUE_FLUSH, null, "community") != TextToSpeech.SUCCESS) {
                    stop()
                    result.error("unavailable", "Offline speech unavailable", null)
                } else {
                    result.success(null)
                }
            }
        }
    }
}
