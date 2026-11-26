package com.memoswish.app

import java.io.File
import java.io.FileOutputStream
import java.io.InputStream
import java.util.concurrent.Executor

// 持久记录先于异步副作用；同进程的 Activity 共用实例，进程重启不继承复制所有权。
class BackgroundPickerState(
    private val root: File,
    private val read: () -> String?,
    private val write: (String) -> Unit,
    private val worker: Executor
) {
    companion object {
        const val FIRST_REQUEST = 52001
    }
    enum class Stage { NONE, LAUNCHED, RECEIVED, COPYING, COMPLETED, CANCELLED, FAILED }
    data class Outcome(val path: String? = null, val failed: Boolean = false)
    private val saved = read()
    private var stage = Stage.entries.firstOrNull { it.name == saved?.substringBefore(':') } ?: Stage.NONE
    var request = saved?.substringAfter(':', "")?.toIntOrNull() ?: FIRST_REQUEST
        private set
    private var liveCopy = false
    private var waiting = false
    private val callbacks = mutableListOf<(Outcome) -> Unit>()
    private val image get() = File(root, "original")
    private val marker get() = File(root, "completed")

    private fun record(next: Stage) {
        stage = next
        write("${next.name}:$request")
    }

    private fun discard() {
        check(!image.exists() || image.delete()) { "Partial background could not be removed" }
        check(!marker.exists() || marker.delete()) { "Background marker could not be removed" }
    }

    @Synchronized
    fun awaitingResult() = waiting

    @Synchronized
    fun stopWaiting() {
        waiting = false
        // 取消先持久落盘，复制所有者只负责排空和清理，重启后继续保留取消终态。
        record(Stage.CANCELLED)
    }

    @Synchronized
    fun restore(pendingRequest: Int? = null) {
        when (stage) {
            Stage.LAUNCHED -> {
                // 同进程所有者继续等待；重启仅接受匹配的恢复 bundle。
                if (waiting || pendingRequest == request) {
                    waiting = true
                } else {
                    cancel()
                }
            }
            Stage.RECEIVED, Stage.COPYING -> if (!liveCopy) {
                discard()
                record(Stage.FAILED)
            }
            else -> Unit
        }
    }

    @Synchronized
    fun cancel() {
        check(!liveCopy) { "Background copy must finish before cancellation" }
        discard()
        finish(Stage.CANCELLED)
    }

    @Synchronized
    fun launch(callback: (Outcome) -> Unit): Boolean {
        if (liveCopy) return false
        if (waiting) cancel()
        discard()
        check(request < Int.MAX_VALUE) { "Background picker request identifiers exhausted" }
        request++
        record(Stage.LAUNCHED)
        waiting = true
        callbacks.add(callback)
        return true
    }

    @Synchronized
    fun recover(callback: (Outcome) -> Unit) {
        if (waiting || liveCopy) {
            callbacks.add(callback)
            return
        }
        // 老版本仅有完成标记；它也不能被过期 bundle 升级为等待状态。
        val completed = stage == Stage.COMPLETED || (stage == Stage.NONE && marker.isFile)
        if (completed && image.isFile) {
            callback(Outcome(image.path))
        } else {
            discard()
            callback(Outcome())
        }
    }

    @Synchronized
    fun received(requestCode: Int = request, open: (() -> InputStream?)?) {
        // 被替换启动的晚到 URI 不复制、不触碰新启动的专属文件。
        if (!waiting || requestCode != request) return
        waiting = false
        try {
            // 在 onActivityResult 返回前提交，旧 bundle 不再代表尚未消费的结果。
            record(Stage.RECEIVED)
            if (open == null) {
                discard()
                finish(Stage.CANCELLED)
                return
            }
            liveCopy = true
            worker.execute {
                try {
                    synchronized(this) {
                        if (stage == Stage.CANCELLED) {
                            discard()
                            finish(Stage.CANCELLED)
                            return@execute
                        }
                        record(Stage.COPYING)
                    }
                    check(root.isDirectory || root.mkdirs()) { "Background directory could not be created" }
                    discard()
                    open().use { input ->
                        checkNotNull(input) { "Selected image could not be opened" }
                        FileOutputStream(image).use { output ->
                            val buffer = ByteArray(8192)
                            var total = 0
                            while (true) {
                                val size = input.read(buffer)
                                if (size < 0) break
                                total += size
                                check(total <= 20 * 1024 * 1024) { "Background image exceeds byte limit" }
                                output.write(buffer, 0, size)
                            }
                            output.fd.sync()
                        }
                    }
                    synchronized(this) {
                        if (stage == Stage.CANCELLED) {
                            discard()
                            finish(Stage.CANCELLED)
                        } else {
                            finish(Stage.COMPLETED)
                        }
                    }
                } catch (_: Exception) {
                    synchronized(this) { fail() }
                }
            }
        } catch (_: Exception) {
            fail()
        }
    }

    @Synchronized
    fun fail() {
        try {
            discard()
        } finally {
            finish(Stage.FAILED)
        }
    }

    private fun finish(terminal: Stage) {
        var resolved = terminal
        try {
            record(terminal)
        } catch (_: Exception) {
            resolved = Stage.FAILED
            stage = Stage.FAILED
            discard()
        } finally {
            waiting = false
            liveCopy = false
            val outcome = Outcome(if (resolved == Stage.COMPLETED) image.path else null, resolved == Stage.FAILED)
            val ready = callbacks.toList()
            callbacks.clear()
            ready.forEach { it(outcome) }
        }
    }
}
