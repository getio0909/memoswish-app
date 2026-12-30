package com.memoswish.app

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioRecord
import android.media.AudioTrack
import android.media.MediaRecorder
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sqrt

/** 判断一句话有没有说完：开口以后安静了一会儿，或者一直没有开口。 */
internal class SpeechEnd(private val frameMs: Int, private val quietMs: Int, private val waitMs: Int) {
    private var elapsed = 0
    // 一点下去就开口时还没有听到环境声，先按安静的房间算。
    private var noise = 0.02
    private var peak = 0.0
    private var spoken = 0
    private var quiet = 0

    /** [level] 是这一小段的均方根，0 到 1；返回 true 时可以停止录音。 */
    fun ended(level: Double): Boolean {
        elapsed += frameMs
        noise = min(noise, max(level, 0.0005))
        peak = max(peak, level)
        // 比环境声大得多才算说话；说话时的音量也作参考，尾音轻下去就是说完了。
        val talking = level > max(max(noise * 3, 0.006), peak * 0.1)
        if (talking) {
            spoken += frameMs
            quiet = 0
        } else {
            quiet += frameMs
        }
        return if (spoken >= 120) quiet >= quietMs else elapsed >= waitMs
    }
}

/** 录一小段话交给 Dart；声音只在内存里，不写文件。也能把它放给学习者自己听。 */
internal class VoiceRecorder(private val activity: Activity) {
    private val main = Handler(Looper.getMainLooper())
    private val audio = activity.getSystemService(AudioManager::class.java)
    private var levels: EventChannel.EventSink? = null
    private var permission: Pair<MethodCall, MethodChannel.Result>? = null

    private class Recording(val result: MethodChannel.Result) {
        @Volatile var running = true
        @Volatile var discard = false
    }

    private var recording: Recording? = null
    private var playing: Pair<AudioTrack, MethodChannel.Result>? = null
    private var focus: AudioFocusRequest? = null

    fun listenForLevels(events: EventChannel.EventSink?) {
        levels = events
    }

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "record" -> record(call, result)
            "finish" -> {
                recording?.running = false
                result.success(null)
            }
            "cancel" -> {
                cancel()
                result.success(null)
            }
            "play" -> play(call.arguments as ByteArray, result)
            "stopPlaying" -> {
                stopPlaying()
                result.success(null)
            }
            "settings" -> openSettings(result)
            else -> result.notImplemented()
        }
    }

    /** 离开页面或切到后台时停下，录到一半的不要。 */
    fun cancel() {
        // 还在等权限时也算取消；之后才来的允许不会自己开始录音。
        permission?.second?.success(null)
        permission = null
        recording?.let {
            it.discard = true
            it.running = false
        }
        stopPlaying()
    }

    private fun allowed() =
        activity.checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED

    private fun record(call: MethodCall, result: MethodChannel.Result) {
        if (recording != null || permission != null) {
            result.error("busy", "Already recording", null)
            return
        }
        if (!allowed()) {
            permission = call to result
            activity.requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), REQUEST)
            return
        }
        stopPlaying()
        start(call, result)
    }

    fun onPermissionResult(requestCode: Int): Boolean {
        if (requestCode != REQUEST) return false
        val (call, result) = permission ?: return true
        permission = null
        if (allowed()) {
            start(call, result)
        } else {
            // 选过「不再询问」以后系统不会再弹窗，只能去设置里打开。
            val again = activity.shouldShowRequestPermissionRationale(Manifest.permission.RECORD_AUDIO)
            result.error(if (again) "denied" else "blocked", "Microphone permission denied", null)
        }
        return true
    }

    // 权限在 record 里已经确认。
    @SuppressLint("MissingPermission")
    private fun start(call: MethodCall, result: MethodChannel.Result) {
        val maxMs = (call.argument<Int>("maxMs") ?: 10000).coerceIn(1000, 30000)
        val end = SpeechEnd(FRAME_MS, call.argument<Int>("quietMs") ?: 900, call.argument<Int>("waitMs") ?: 5000)
        val frame = RATE * FRAME_MS / 1000
        val smallest = AudioRecord.getMinBufferSize(RATE, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT)
        val source = if (smallest <= 0) null else try {
            AudioRecord(
                MediaRecorder.AudioSource.VOICE_RECOGNITION,
                RATE,
                AudioFormat.CHANNEL_IN_MONO,
                AudioFormat.ENCODING_PCM_16BIT,
                max(smallest, frame * 2 * 8),
            )
        } catch (_: IllegalArgumentException) {
            null
        }
        if (source == null || source.state != AudioRecord.STATE_INITIALIZED) {
            source?.release()
            result.error("unavailable", "Microphone unavailable", null)
            return
        }
        val own = Recording(result)
        recording = own
        requestFocus()
        Thread({
            val samples = ShortArray(RATE / 1000 * maxMs)
            var length = 0
            var failed = false
            try {
                source.startRecording()
                failed = source.recordingState != AudioRecord.RECORDSTATE_RECORDING
                while (own.running && !failed && length + frame <= samples.size) {
                    var got = 0
                    while (got < frame) {
                        val read = source.read(samples, length + got, frame - got)
                        if (read <= 0) {
                            failed = true
                            break
                        }
                        got += read
                    }
                    if (failed) break
                    var sum = 0.0
                    for (i in length until length + frame) sum += samples[i].toDouble() * samples[i]
                    length += frame
                    val level = sqrt(sum / frame) / 32768
                    main.post { if (recording === own) levels?.success(level) }
                    if (end.ended(level)) break
                }
                source.stop()
            } catch (_: IllegalStateException) {
                failed = true
            } finally {
                source.release()
            }
            val bytes = ByteArray(length * 2)
            for (i in 0 until length) {
                bytes[i * 2] = samples[i].toByte()
                bytes[i * 2 + 1] = (samples[i].toInt() shr 8).toByte()
            }
            main.post {
                if (recording === own) recording = null
                releaseFocus()
                when {
                    own.discard -> own.result.success(null)
                    failed && length == 0 -> own.result.error("unavailable", "Microphone unavailable", null)
                    else -> own.result.success(bytes)
                }
            }
        }, "voice-recorder").start()
    }

    private fun play(bytes: ByteArray, result: MethodChannel.Result) {
        stopPlaying()
        if (bytes.size < 2) {
            result.success(null)
            return
        }
        val track = try {
            AudioTrack.Builder()
                .setAudioAttributes(SPEECH)
                .setAudioFormat(
                    AudioFormat.Builder()
                        .setSampleRate(RATE)
                        .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                        .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                        .build()
                )
                .setTransferMode(AudioTrack.MODE_STATIC)
                .setBufferSizeInBytes(bytes.size)
                .build()
        } catch (_: UnsupportedOperationException) {
            result.error("unavailable", "Playback unavailable", null)
            return
        }
        val frames = track.write(bytes, 0, bytes.size) / 2
        if (frames <= 0) {
            track.release()
            result.error("unavailable", "Playback unavailable", null)
            return
        }
        playing = track to result
        track.notificationMarkerPosition = frames
        track.setPlaybackPositionUpdateListener(object : AudioTrack.OnPlaybackPositionUpdateListener {
            override fun onMarkerReached(done: AudioTrack) {
                if (playing?.first === done) stopPlaying()
            }

            override fun onPeriodicNotification(track: AudioTrack) = Unit
        }, main)
        requestFocus()
        track.play()
    }

    private fun stopPlaying() {
        val (track, result) = playing ?: return
        playing = null
        track.setPlaybackPositionUpdateListener(null)
        track.release()
        releaseFocus()
        result.success(null)
    }

    private fun requestFocus() {
        if (Build.VERSION.SDK_INT < 26) return
        releaseFocus()
        val request = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_EXCLUSIVE)
            .setAudioAttributes(SPEECH)
            .build()
        focus = request
        audio?.requestAudioFocus(request)
    }

    private fun releaseFocus() {
        if (Build.VERSION.SDK_INT >= 26) focus?.let { audio?.abandonAudioFocusRequest(it) }
        focus = null
    }

    private fun openSettings(result: MethodChannel.Result) {
        val details = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", activity.packageName, null))
        try {
            activity.startActivity(details)
            result.success(null)
        } catch (_: ActivityNotFoundException) {
            result.error("unavailable", "App settings unavailable", null)
        }
    }

    private companion object {
        const val RATE = 16000
        const val FRAME_MS = 40
        const val REQUEST = 0x4d56
        val SPEECH: AudioAttributes = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_MEDIA)
            .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
            .build()
    }
}
