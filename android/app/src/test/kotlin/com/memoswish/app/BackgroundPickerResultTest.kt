package com.memoswish.app

import android.app.Activity
import android.content.ClipData
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import androidx.activity.result.contract.ActivityResultContracts.PickVisualMedia
import io.flutter.plugin.common.MethodChannel
import io.flutter.embedding.android.FlutterActivity
import java.io.File
import java.nio.file.Files
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import org.junit.After
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Robolectric
import org.robolectric.annotation.Config
import org.robolectric.annotation.Implementation
import org.robolectric.annotation.Implements
import org.robolectric.annotation.RealObject
import org.robolectric.shadow.api.Shadow
import org.robolectric.shadows.ShadowActivity
import org.robolectric.util.ReflectionHelpers
import org.robolectric.util.ReflectionHelpers.ClassParameter

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], manifest = Config.NONE, shadows = [BackgroundPickerResultTest.FlutterHostShadow::class])
class BackgroundPickerResultTest {
    private val uri = Uri.parse("content://background-test/selected")
    private val contract = PickVisualMedia()

    @After
    fun cleanup() {
        ReflectionHelpers.setStaticField(BackgroundPicker::class.java, "shared", null)
    }

    @Test
    fun recreatedMainActivityAcceptsSelectionAfterRepeatedIntermediateResumes() {
        val first = Robolectric.buildActivity(MainActivity::class.java).create().start().resume().pause()
        val picker = ReflectionHelpers.callInstanceMethod<BackgroundPicker>(first.get(), "getBackgroundPicker")
        picker.handle("pick", object : MethodChannel.Result {
            override fun success(result: Any?) = Unit
            override fun error(code: String, message: String?, details: Any?) {
                fail("Picker launch failed: $code")
            }
            override fun notImplemented() { fail("Picker launch not implemented") }
        })
        val pending = requireNotNull(picker.pendingRequest())
        val bundle = Bundle()
        first.saveInstanceState(bundle).stop().destroy()
        assertTrue(bundle.containsKey(BackgroundPicker.PENDING))
        assertEquals(pending, bundle.getInt(BackgroundPicker.PENDING))
        // 模拟进程重启，恢复必须经过 MainActivity 的真实 bundle 接线。
        ReflectionHelpers.setStaticField(BackgroundPicker::class.java, "shared", null)
        val next = Robolectric.buildActivity(MainActivity::class.java).create(bundle).start()
        val restored = ReflectionHelpers.callInstanceMethod<BackgroundPicker>(next.get(), "getBackgroundPicker")
        assertEquals(pending, restored.pendingRequest())
        repeat(3) {
            next.resume().pause()
            assertEquals(pending, restored.pendingRequest())
        }
        val directory = Files.createTempDirectory(
            File(requireNotNull(System.getenv("TMPDIR"))).toPath(), "background-result-"
        ).toFile()
        try {
            val selected = File(directory, "selected").apply { writeText("legitimate selection") }
            val state = ReflectionHelpers.getField<BackgroundPickerState>(restored, "state")
            val completed = CountDownLatch(1)
            var outcome: BackgroundPickerState.Outcome? = null
            state.recover {
                outcome = it
                completed.countDown()
            }
            ReflectionHelpers.callInstanceMethod<Void>(
                next.get(), "onActivityResult",
                ClassParameter.from(Int::class.javaPrimitiveType, pending),
                ClassParameter.from(Int::class.javaPrimitiveType, Activity.RESULT_OK),
                ClassParameter.from(Intent::class.java, Intent().setData(Uri.fromFile(selected)))
            )
            next.resume()
            assertTrue("Copy must complete", completed.await(10, TimeUnit.SECONDS))
            assertEquals("legitimate selection", File(requireNotNull(outcome?.path)).readText())
            assertNull(restored.pendingRequest())
            state.cancel()
        } finally {
            directory.deleteRecursively()
            next.pause().stop().destroy()
        }
    }

    // 仅替换依赖原生引擎的 Flutter 父类，MainActivity 回调与 Android 生命周期继续真实执行。
    @Implements(FlutterActivity::class)
    class FlutterHostShadow : ShadowActivity() {
        @RealObject
        private lateinit var activity: FlutterActivity

        private fun forward(method: String, vararg parameters: ClassParameter<*>) {
            Shadow.directlyOn<Void, Activity>(activity, Activity::class.java, method, *parameters)
        }

        @Implementation
        fun onCreate(saved: Bundle?) = forward("onCreate", ClassParameter.from(Bundle::class.java, saved))
        @Implementation
        fun onStart() = forward("onStart")
        @Implementation
        fun onResume() = forward("onResume")
        @Implementation
        fun onPause() = forward("onPause")
        @Implementation
        fun onStop() = forward("onStop")
        @Implementation
        override fun onDestroy() = forward("onDestroy")
        @Implementation
        fun onSaveInstanceState(saved: Bundle) = forward("onSaveInstanceState", ClassParameter.from(Bundle::class.java, saved))
    }

    @Test
    fun dataUriIsAccepted() {
        assertEquals(uri, contract.parseResult(Activity.RESULT_OK, Intent().setData(uri)))
    }

    @Test
    fun clipDataOnlyIsAccepted() {
        val intent = Intent().apply { clipData = ClipData.newRawUri("selected", uri) }
        assertEquals(uri, contract.parseResult(Activity.RESULT_OK, intent))
    }

    @Test
    fun emptyResultIsCancelled() {
        assertNull(contract.parseResult(Activity.RESULT_OK, Intent()))
        assertNull(contract.parseResult(Activity.RESULT_OK, null))
    }

    @Test
    fun cancelledResultIgnoresUris() {
        val intent = Intent().setData(uri).apply { clipData = ClipData.newRawUri("selected", uri) }
        assertNull(contract.parseResult(Activity.RESULT_CANCELED, intent))
    }
}
