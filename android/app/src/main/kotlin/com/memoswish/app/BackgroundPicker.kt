package com.memoswish.app

import android.app.Activity
import android.content.Intent
import android.os.Handler
import android.os.Looper
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts.PickVisualMedia
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

// 系统选择器只返回 URI；应用共用的状态机负责有界复制和持久恢复。
class BackgroundPicker(private val activity: Activity) {
    companion object {
        const val PENDING = "learntok.background.pending"
        private val worker = Executors.newSingleThreadExecutor()
        private var shared: BackgroundPickerState? = null
    }
    private val main = Handler(Looper.getMainLooper())
    private val state: BackgroundPickerState = synchronized(BackgroundPicker::class.java) {
        shared ?: run {
            val context = activity.applicationContext
            val prefs = context.getSharedPreferences("learntok_background_picker", Activity.MODE_PRIVATE)
            BackgroundPickerState(
                File(context.cacheDir, "learntok-background-picker"),
                { prefs.getString("stage", null) },
                { stage ->
                    check(prefs.edit().putString("stage", stage).commit()) {
                        "Background picker state could not be saved"
                    }
                },
                worker
            ).also { shared = it }
        }
    }
    fun restore(pendingRequest: Int?) = state.restore(pendingRequest)

    fun pendingRequest(): Int? = if (state.awaitingResult()) state.request else null

    fun ownsRequest(requestCode: Int) = requestCode in BackgroundPickerState.FIRST_REQUEST..state.request

    private fun reply(result: MethodChannel.Result, outcome: BackgroundPickerState.Outcome, recovering: Boolean) {
        main.post {
            if (outcome.failed && !recovering) {
                result.error("picker_failed", "Background image could not be copied", null)
            } else {
                result.success(outcome.path)
            }
        }
    }

    fun handle(call: String, result: MethodChannel.Result) {
        try {
            when (call) {
                "pick" -> {
                    if (!state.launch { reply(result, it, false) }) {
                        result.error("picker_busy", "Background picker is already active", null)
                        return
                    }
                    try {
                        val intent = PickVisualMedia().createIntent(
                            activity, PickVisualMediaRequest(PickVisualMedia.ImageOnly)
                        )
                        activity.startActivityForResult(intent, state.request)
                    } catch (_: Exception) {
                        state.fail()
                    }
                }
                "recover" -> state.recover { reply(result, it, true) }
                // 与复制共用串行队列，确认旧所有者完成后才清理并允许下一启动。
                "cancel" -> {
                    state.stopWaiting()
                    worker.execute {
                        try {
                            state.cancel()
                            main.post { result.success(null) }
                        } catch (_: Exception) {
                            main.post { result.error("picker_failed", "Background picker could not be cancelled", null) }
                        }
                    }
                }
                "legacy" -> result.success(activity.getSharedPreferences(
                    "flutter_image_picker_shared_preference", Activity.MODE_PRIVATE
                ).getStringSet("flutter_image_picker_image_path", emptySet())?.toList())
                "clearLegacy" -> worker.execute {
                    val saved = activity.getSharedPreferences(
                        "flutter_image_picker_shared_preference", Activity.MODE_PRIVATE
                    ).edit().clear().commit()
                    activity.runOnUiThread {
                        if (saved) result.success(null)
                        else result.error("picker_failed", "Picker recovery metadata could not be cleared", null)
                    }
                }
                else -> result.notImplemented()
            }
        } catch (_: Exception) {
            result.error("picker_failed", "Background picker state could not be recovered", null)
        }
    }

    fun onResult(requestCode: Int, resultCode: Int, data: Intent?) {
        val uri = PickVisualMedia().parseResult(resultCode, data)
        val resolver = activity.applicationContext.contentResolver
        state.received(requestCode, if (uri != null) {
            { resolver.openInputStream(uri) }
        } else null)
    }
}
