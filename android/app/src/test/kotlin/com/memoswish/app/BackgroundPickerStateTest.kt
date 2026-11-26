package com.memoswish.app

import java.io.File
import java.io.IOException
import java.io.InputStream
import java.nio.file.Files
import java.util.concurrent.Executor
import org.junit.After
import org.junit.Assert.*
import org.junit.Test

class BackgroundPickerStateTest {
    private val directory = Files.createTempDirectory(
        File(System.getenv("TMPDIR") ?: System.getProperty("java.io.tmpdir")).toPath(),
        "background-picker-state-"
    ).toFile()
    private val root = File(directory, "cache")
    private val journal = File(directory, "private-state")
    private val tasks = ArrayDeque<Runnable>()
    private val executor = Executor { tasks.add(it) }
    private val image get() = File(root, "original")
    private fun state() = BackgroundPickerState(
        root, { if (journal.isFile) journal.readText() else null }, { journal.writeText(it) }, executor
    )
    private fun recovered(state: BackgroundPickerState): BackgroundPickerState.Outcome {
        var outcome: BackgroundPickerState.Outcome? = null
        state.recover { outcome = it }
        return requireNotNull(outcome) { "Recovery must reach a terminal outcome" }
    }
    private fun partial() {
        root.mkdirs()
        image.writeText("partial")
    }

    @After
    fun cleanup() { directory.deleteRecursively() }

    @Test
    fun coldStartWithoutPendingBundleCancelsOrphanAndCleans() {
        state().launch {}
        partial()
        File(root, "completed").writeText("stale marker")
        val restarted = state()
        restarted.restore()
        assertEquals("CANCELLED", journal.readText().substringBefore(':'))
        assertEquals(BackgroundPickerState.Outcome(), recovered(restarted))
        assertFalse(image.exists())
        assertFalse(File(root, "completed").exists())
        assertFalse(restarted.awaitingResult())
        restarted.received { throw AssertionError("Cancelled result must not open a stream") }
        assertTrue(tasks.isEmpty())
        assertTrue(restarted.launch {})
    }

    @Test
    fun lostResultBeforeReceivedCommitWaitsNonBlockingUntilSuperseded() {
        val interrupted = BackgroundPickerState(
            root, { if (journal.isFile) journal.readText() else null },
            { next ->
                if (next.startsWith("RECEIVED:")) throw AssertionError("Simulated process death before checkpoint")
                journal.writeText(next)
            }, executor
        )
        interrupted.launch {}
        val oldRequest = interrupted.request
        assertThrows(AssertionError::class.java) { interrupted.received { "selected".byteInputStream() } }
        assertEquals("LAUNCHED", journal.readText().substringBefore(':'))
        partial()
        val restarted = state()
        restarted.restore(oldRequest)
        var recovery: BackgroundPickerState.Outcome? = null
        restarted.recover { recovery = it }
        assertNull(recovery)
        assertTrue(restarted.awaitingResult())
        assertTrue(restarted.launch {})
        assertEquals(BackgroundPickerState.Outcome(), recovery)
        assertFalse(image.exists())
        restarted.received(oldRequest) { throw AssertionError("Superseded URI must not be copied") }
        assertTrue(tasks.isEmpty())
        restarted.received { "new selection".byteInputStream() }
        tasks.removeFirst().run()
        assertEquals("new selection", image.readText())
    }

    @Test
    fun restoredLaunchAcceptsResultAfterIntermediateAndRepeatedResumes() {
        val before = state()
        before.launch {}
        val restarted = state()
        restarted.restore(before.request)
        var recovery: BackgroundPickerState.Outcome? = null
        restarted.recover { recovery = it }
        // Activity 的中间 resume/pause 没有终结转移，重复重建仍保留同一请求。
        repeat(4) {
            restarted.restore(before.request)
            assertTrue(restarted.awaitingResult())
            assertNull(recovery)
        }
        restarted.received { "delivered".byteInputStream() }
        restarted.restore(before.request)
        assertEquals("RECEIVED", journal.readText().substringBefore(':'))
        assertNull(recovery)
        tasks.removeFirst().run()
        assertEquals(image.path, recovery?.path)
        assertEquals("delivered", image.readText())
        assertEquals("COMPLETED", journal.readText().substringBefore(':'))
    }

    @Test
    fun sameProcessRecreationPreservesLaunchWithoutBundleAndSupersedesCleanly() {
        val shared = state()
        var first: BackgroundPickerState.Outcome? = null
        shared.launch { first = it }
        val oldRequest = shared.request
        partial()
        repeat(4) {
            shared.restore()
            assertTrue(shared.awaitingResult())
            assertNull(first)
        }
        var second: BackgroundPickerState.Outcome? = null
        assertTrue(shared.launch { second = it })
        assertEquals(BackgroundPickerState.Outcome(), first)
        assertFalse(image.exists())
        shared.received(oldRequest) { throw AssertionError("Superseded result must not be opened") }
        assertTrue(shared.awaitingResult())
        assertTrue(tasks.isEmpty())
        shared.received { "replacement".byteInputStream() }
        tasks.removeFirst().run()
        shared.received(oldRequest) { throw AssertionError("Late result must preserve completed replacement") }
        assertEquals(image.path, second?.path)
        assertEquals("replacement", image.readText())
    }

    @Test
    fun consumedResultBeforeWorkerSurvivesStalePendingBundle() {
        val before = state()
        assertTrue(before.launch {})
        before.received { "selected".byteInputStream() }
        assertEquals("RECEIVED", journal.readText().substringBefore(':'))
        partial()
        val restarted = state()
        restarted.restore()
        assertNull(recovered(restarted).path)
        assertFalse(restarted.awaitingResult())
        assertEquals("FAILED", journal.readText().substringBefore(':'))
        assertFalse(image.exists())
    }

    @Test
    fun processDeathDuringCopyDeletesPartialAndTerminates() {
        val before = state()
        before.launch {}
        before.received {
            object : InputStream() {
                override fun read(): Int = throw AssertionError("Simulated process death")
                override fun read(buffer: ByteArray): Int {
                    image.appendText("partial")
                    throw AssertionError("Simulated process death")
                }
            }
        }
        assertThrows(AssertionError::class.java) { tasks.removeFirst().run() }
        assertEquals("COPYING", journal.readText().substringBefore(':'))
        assertTrue(image.isFile)
        val restarted = state()
        restarted.restore()
        assertNull(recovered(restarted).path)
        assertFalse(image.exists())
    }

    @Test
    fun activityRecreationDuringLiveCopyWaitsForItsOwner() {
        val shared = state()
        var pick: BackgroundPickerState.Outcome? = null
        var recovery: BackgroundPickerState.Outcome? = null
        shared.launch { pick = it }
        shared.received {
            assertEquals("COPYING", journal.readText().substringBefore(':'))
            shared.restore()
            shared.recover { recovery = it }
            assertNull(recovery)
            assertFalse(shared.launch {})
            "complete".byteInputStream()
        }
        tasks.removeFirst().run()
        assertEquals(image.path, pick?.path)
        assertEquals(pick, recovery)
        assertEquals("complete", image.readText())
    }

    @Test
    fun activityRecreationAfterDeliveryWaitsForQueuedCopy() {
        val shared = state()
        shared.launch {}
        shared.received { "complete".byteInputStream() }
        shared.restore()
        var recovery: BackgroundPickerState.Outcome? = null
        shared.recover { recovery = it }
        assertNull(recovery)
        tasks.removeFirst().run()
        assertEquals(image.path, recovery?.path)
    }

    @Test
    fun cancelledResultIsTerminalDespiteStalePendingBundle() {
        val before = state()
        before.launch {}
        before.received(open = null)
        assertEquals("CANCELLED", journal.readText().substringBefore(':'))
        val restarted = state()
        restarted.restore()
        assertNull(recovered(restarted).path)
        assertFalse(restarted.awaitingResult())
    }

    @Test
    fun unreadableSelectionFailsPickButRecoveryKeepsPreviousBackground() {
        val before = state()
        var failure: BackgroundPickerState.Outcome? = null
        before.launch { failure = it }
        before.received { throw IOException("Injected stream failure") }
        tasks.removeFirst().run()
        assertTrue(requireNotNull(failure).failed)
        assertEquals("FAILED", journal.readText().substringBefore(':'))
        val restarted = state()
        restarted.restore()
        assertEquals(BackgroundPickerState.Outcome(), recovered(restarted))
        assertFalse(image.exists())
    }

    @Test
    fun streamFailureDeletesAlreadyWrittenPartialCopy() {
        val shared = state()
        shared.launch {}
        shared.received {
            object : InputStream() {
                var first = true
                override fun read(): Int = throw IOException("Injected read failure")
                override fun read(buffer: ByteArray): Int {
                    if (!first) throw IOException("Injected read failure")
                    first = false
                    buffer[0] = 42
                    return 1
                }
            }
        }
        tasks.removeFirst().run()
        assertEquals("FAILED", journal.readText().substringBefore(':'))
        assertFalse(image.exists())
        assertNull(recovered(shared).path)
    }

    @Test
    fun oversizedSelectionRemainsBoundedAndTerminal() {
        val shared = state()
        shared.launch {}
        shared.received { ByteArray(20 * 1024 * 1024 + 1).inputStream() }
        tasks.removeFirst().run()
        assertEquals("FAILED", journal.readText().substringBefore(':'))
        assertFalse(image.exists())
        assertNull(recovered(shared).path)
    }

    @Test
    fun outstandingPickerWaitsAcrossProcessRecreationAndCanCancel() {
        state().launch {}
        val restarted = state()
        restarted.restore(restarted.request)
        var recovery: BackgroundPickerState.Outcome? = null
        restarted.recover { recovery = it }
        assertNull(recovery)
        assertTrue(restarted.awaitingResult())
        restarted.received(open = null)
        assertEquals(BackgroundPickerState.Outcome(), recovery)
    }

    @Test
    fun outstandingPickerWaitsAcrossActivityRecreationAndCanComplete() {
        val shared = state()
        shared.launch {}
        shared.restore()
        var recovery: BackgroundPickerState.Outcome? = null
        shared.recover { recovery = it }
        shared.received { "complete".byteInputStream() }
        assertNull(recovery)
        tasks.removeFirst().run()
        assertEquals(image.path, recovery?.path)
    }

    @Test
    fun completedCopyOverridesStalePendingBundle() {
        val before = state()
        before.launch {}
        before.received { "complete".byteInputStream() }
        tasks.removeFirst().run()
        assertEquals("COMPLETED", journal.readText().substringBefore(':'))
        val restarted = state()
        restarted.restore()
        assertEquals(image.path, recovered(restarted).path)
        assertEquals("complete", image.readText())
    }

    @Test
    fun mismatchedPendingBundleCannotReviveOrphan() {
        val before = state()
        before.launch {}
        partial()
        val restarted = state()
        restarted.restore(before.request - 1)
        assertNull(recovered(restarted).path)
        assertEquals("CANCELLED", journal.readText().substringBefore(':'))
        assertFalse(image.exists())
    }

    @Test
    fun explicitCancellationStopsLateDeliveryAndCleans() {
        val shared = state()
        var outcome: BackgroundPickerState.Outcome? = null
        shared.launch { outcome = it }
        partial()
        shared.stopWaiting()
        shared.restore(shared.request)
        assertFalse(shared.awaitingResult())
        shared.received { throw AssertionError("Cancelled result must not be copied") }
        shared.cancel()
        assertEquals(BackgroundPickerState.Outcome(), outcome)
        assertFalse(image.exists())
        assertTrue(tasks.isEmpty())
        assertTrue(shared.launch {})
    }

    @Test
    fun staleBundleAloneCannotCreateOutstandingResult() {
        val restarted = state()
        partial()
        restarted.restore()
        assertNull(recovered(restarted).path)
        assertFalse(image.exists())
        assertFalse(restarted.awaitingResult())
    }

    @Test
    fun previousVersionCompletedMarkerOverridesStaleBundle() {
        partial()
        File(root, "completed").writeText("ready")
        val restarted = state()
        restarted.restore()
        assertEquals(image.path, recovered(restarted).path)
    }

    @Test
    fun missingCompletedCacheIsTerminal() {
        journal.writeText("COMPLETED")
        val restarted = state()
        restarted.restore()
        assertNull(recovered(restarted).path)
    }

    @Test
    fun launchFailureReleasesRecoveryAndAllowsAnotherPick() {
        val shared = state()
        shared.launch {}
        var recovery: BackgroundPickerState.Outcome? = null
        shared.recover { recovery = it }
        shared.fail()
        assertTrue(requireNotNull(recovery).failed)
        assertTrue(shared.launch {})
    }

    @Test
    fun cancellationDrainsLiveCopyBeforeCleaningAndNextLaunch() {
        val shared = state()
        shared.launch {}
        shared.received { throw AssertionError("Cancelled queued copy must not open a stream") }
        shared.stopWaiting()
        tasks.add(Runnable { shared.cancel() })
        shared.received { throw AssertionError("Closed admission must ignore delivery") }
        tasks.removeFirst().run()
        assertEquals("CANCELLED", journal.readText().substringBefore(':'))
        tasks.removeFirst().run()
        assertFalse(image.exists())
        assertEquals("CANCELLED", journal.readText().substringBefore(':'))
        assertTrue(shared.launch {})
    }

    @Test
    fun cancellationDuringCopyCannotPublishCompletedResult() {
        val shared = state()
        var outcome: BackgroundPickerState.Outcome? = null
        shared.launch { outcome = it }
        shared.received {
            shared.stopWaiting()
            "cancelled image".byteInputStream()
        }
        tasks.removeFirst().run()
        assertEquals(BackgroundPickerState.Outcome(), outcome)
        assertEquals("CANCELLED", journal.readText().substringBefore(':'))
        assertFalse(image.exists())
        val restarted = state()
        restarted.restore(shared.request)
        assertEquals(BackgroundPickerState.Outcome(), recovered(restarted))
    }

    @Test
    fun processDeathDuringCancelledCopyPreservesCancellationAndCleansPartial() {
        val shared = state()
        shared.launch {}
        shared.received {
            object : InputStream() {
                override fun read(): Int = throw AssertionError("Unexpected single-byte read")
                override fun read(buffer: ByteArray): Int {
                    image.appendText("partial")
                    shared.stopWaiting()
                    throw AssertionError("Simulated process death after cancellation checkpoint")
                }
            }
        }
        assertThrows(AssertionError::class.java) { tasks.removeFirst().run() }
        assertEquals("CANCELLED", journal.readText().substringBefore(':'))
        assertTrue(image.exists())
        val restarted = state()
        restarted.restore(shared.request)
        assertEquals(BackgroundPickerState.Outcome(), recovered(restarted))
        assertFalse(image.exists())
        assertFalse(restarted.awaitingResult())
    }
}
