package me.carda.awesome_notifications_airship

import android.content.Context
import androidx.test.core.app.ApplicationProvider
import com.urbanairship.push.notifications.NotificationProvider
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import me.carda.android_awn_core.CancelInterceptorRegistry
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.mockito.ArgumentMatchers.any
import org.mockito.ArgumentMatchers.anyString
import org.mockito.ArgumentMatchers.eq
import org.mockito.Mockito.mock
import org.mockito.Mockito.verify
import org.mockito.Mockito.`when`
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

/** The installation into Airship, the initializer and the Flutter plugin. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class AwesomeAirshipTest {

    private val context: Context get() = ApplicationProvider.getApplicationContext()

    private class FakeSdk(var ready: Boolean = true) : AirshipSdk {
        var provider: NotificationProvider? = null
        var fails = false
        override fun isReady(): Boolean {
            if (fails) error("not ready")
            return ready
        }
        override fun notificationProvider() = provider
        override fun setNotificationProvider(provider: NotificationProvider) { this.provider = provider }
        override fun buttons(context: Context, type: String?): List<AirshipPushParser.Button>? = null
    }

    @After
    fun tearDown() = AwesomeAirship.resetForTest()

    /** Whether the core's user actions on an Airship push reach Airship now. */
    private fun reports(): Boolean {
        val app = shadowOf(context as android.app.Application)
        app.clearBroadcastIntents()
        CancelInterceptorRegistry.onActionDismiss(
            context, mapOf("payload" to mapOf("com.urbanairship.push.PUSH_ID" to "s")))
        return app.broadcastIntents.any {
            it.action == com.urbanairship.push.PushManager.ACTION_NOTIFICATION_RESPONSE
        }
    }

    @Test
    fun installGivesAirshipTheCoresProvider() {
        val sdk = FakeSdk()
        assertFalse(AwesomeAirship.isActive(sdk))
        AwesomeAirship.install(context, sdk)
        assertTrue(sdk.provider is AwnAirshipNotificationProvider)
        assertTrue(AwesomeAirship.isActive(sdk))
        sdk.ready = false
        assertFalse(AwesomeAirship.isActive(sdk))
        assertTrue(reports())
    }

    @Test
    fun reportingStartsOnce() {
        assertFalse(reports())
        AwesomeAirship.startReporting(context, FakeSdk())
        AwesomeAirship.startReporting(context, FakeSdk())
        val app = shadowOf(context as android.app.Application)
        app.clearBroadcastIntents()
        CancelInterceptorRegistry.onActionDismiss(
            context, mapOf("payload" to mapOf("com.urbanairship.push.PUSH_ID" to "s")))
        assertEquals(1, app.broadcastIntents.size)
        AwesomeAirship.resetForTest()
        assertFalse(reports())
        AwesomeAirship.resetForTest()
    }

    @Test
    fun theInitializerStartsReportingAtTheProcessStart() {
        val initializer = Robolectric.setupContentProvider(AwnAirshipInitializer::class.java)
        val uri = android.net.Uri.parse("content://x")
        assertNull(initializer.query(uri, null, null, null, null))
        assertNull(initializer.getType(uri))
        assertNull(initializer.insert(uri, null))
        assertEquals(0, initializer.delete(uri, null, null))
        assertEquals(0, initializer.update(uri, null, null, null))
        assertTrue(reports())
        AwesomeAirship.resetForTest()
        assertTrue(initializer.onCreate())
        assertTrue(reports())
    }

    @Test
    fun theExtenderNeedsAirship() {
        // Airship didn't take off in the tests: its push manager is unavailable.
        val failed = runCatching { AwnAirshipPluginExtender().onAirshipReady(context) }
        assertTrue(failed.isFailure)
    }

    @Test
    fun theDefaultSdkAnswersNothingBeforeTakeOff() {
        assertFalse(AirshipSdk.Default.isReady())
        assertNull(AirshipSdk.Default.notificationProvider())
        assertNull(AirshipSdk.Default.buttons(context, "group"))
        assertNull(AirshipSdk.Default.buttons(context, null))
        assertFalse(AwesomeAirship.isActive())
    }

    @Test
    fun thePluginAnswersWhetherItIsActive() {
        val messenger = mock(BinaryMessenger::class.java)
        val binding = mock(FlutterPlugin.FlutterPluginBinding::class.java)
        `when`(binding.applicationContext).thenReturn(context)
        `when`(binding.binaryMessenger).thenReturn(messenger)
        val sdk = FakeSdk()
        val plugin = AwesomeNotificationsAirshipPlugin().also { it.sdk = sdk }
        plugin.onAttachedToEngine(binding)
        assertTrue(reports())
        verify(messenger).setMessageHandler(eq(AirshipDefinitions.CHANNEL), any())

        val result = mock(MethodChannel.Result::class.java)
        plugin.onMethodCall(MethodCall("isActive", null), result)
        verify(result).success(false)

        sdk.provider = AwnAirshipNotificationProvider.create(context, sdk)
        val active = mock(MethodChannel.Result::class.java)
        plugin.onMethodCall(MethodCall("isActive", null), active)
        verify(active).success(true)

        sdk.fails = true
        val failing = mock(MethodChannel.Result::class.java)
        plugin.onMethodCall(MethodCall("isActive", null), failing)
        verify(failing).success(false)

        val unknown = mock(MethodChannel.Result::class.java)
        plugin.onMethodCall(MethodCall("other", null), unknown)
        verify(unknown).notImplemented()

        plugin.onDetachedFromEngine(binding)
        verify(messenger).setMessageHandler(anyString(), eq(null))
    }
}
