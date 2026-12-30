package com.memoswish.app

import android.app.UiModeManager
import android.content.Intent
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val backgroundPicker by lazy { BackgroundPicker(this) }
    private val communitySpeech by lazy { CommunitySpeech(this) }
    private val studyReminder by lazy { StudyReminderChannel(this) }
    private val voiceRecorder by lazy { VoiceRecorder(this) }

    override fun onResume() {
        super.onResume()
        communitySpeech.resume()
    }

    override fun onDestroy() {
        communitySpeech.close()
        voiceRecorder.cancel()
        super.onDestroy()
    }

    override fun onPause() {
        communitySpeech.pause()
        super.onPause()
    }

    // 权限弹窗只会让页面暂停；真正离开时才丢掉录到一半的声音。
    override fun onStop() {
        voiceRecorder.cancel()
        super.onStop()
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        val pending = savedInstanceState?.takeIf { it.containsKey(BackgroundPicker.PENDING) }
            ?.getInt(BackgroundPicker.PENDING)
        backgroundPicker.restore(pending)
        super.onCreate(savedInstanceState)
    }

    override fun onSaveInstanceState(outState: Bundle) {
        backgroundPicker.pendingRequest()?.let { outState.putInt(BackgroundPicker.PENDING, it) }
        super.onSaveInstanceState(outState)
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (backgroundPicker.ownsRequest(requestCode)) {
            backgroundPicker.onResult(requestCode, resultCode, data)
        } else {
            super.onActivityResult(requestCode, resultCode, data)
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<String>, grantResults: IntArray) {
        if (!studyReminder.onPermissionResult(requestCode) && !voiceRecorder.onPermissionResult(requestCode)) {
            super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.memoswish.app/community-speech")
            .setMethodCallHandler(communitySpeech::handle)
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "com.memoswish.app/pronunciation-accessibility")
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    communitySpeech.listenForAccessibility(events)
                }

                override fun onCancel(arguments: Any?) {
                    communitySpeech.listenForAccessibility(null)
                }
            })
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.memoswish.app/voice")
            .setMethodCallHandler(voiceRecorder::handle)
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "com.memoswish.app/voice-level")
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    voiceRecorder.listenForLevels(events)
                }

                override fun onCancel(arguments: Any?) {
                    voiceRecorder.listenForLevels(null)
                }
            })
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.memoswish.app/study-reminder")
            .setMethodCallHandler(studyReminder::handle)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.memoswish.app/background-picker")
            .setMethodCallHandler { call, result -> backgroundPicker.handle(call.method, result) }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.memoswish.app/appearance")
            .setMethodCallHandler { call, result ->
                if (call.method != "themeMode") {
                    result.notImplemented()
                } else {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                        // 系统保存应用夜间配置，供下一次创建启动窗口使用。
                        val mode = when (call.arguments) {
                            "light" -> UiModeManager.MODE_NIGHT_NO
                            "dark" -> UiModeManager.MODE_NIGHT_YES
                            else -> UiModeManager.MODE_NIGHT_AUTO
                        }
                        getSystemService(UiModeManager::class.java).setApplicationNightMode(mode)
                    }
                    result.success(null)
                }
            }
        // 使用安装包身份与实际回调资源，先于 Dart 凭据恢复完成核验。
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.memoswish.app/edition")
            .setMethodCallHandler { call, result ->
                if (call.method == "identity") {
                    result.success(mapOf(
                        "edition" to getString(R.string.memoswish_edition),
                        "applicationId" to applicationContext.packageName,
                        "callbackScheme" to getString(R.string.memoswish_callback_scheme),
                        "namespace" to getString(R.string.memoswish_namespace)
                    ))
                } else if (call.method == "appVersion") {
                    // 设置页与未登录页展示的安装包版本，便于用户和维护者确认装的是哪一版。
                    val info = packageManager.getPackageInfo(packageName, 0)
                    val code = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                        info.longVersionCode
                    } else {
                        @Suppress("DEPRECATION")
                        info.versionCode.toLong()
                    }
                    result.success(mapOf("versionName" to (info.versionName ?: ""), "versionCode" to code.toString()))
                } else {
                    result.notImplemented()
                }
            }
    }
}
