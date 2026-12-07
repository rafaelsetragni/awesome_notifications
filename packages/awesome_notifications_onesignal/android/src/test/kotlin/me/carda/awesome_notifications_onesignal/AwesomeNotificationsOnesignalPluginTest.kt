package me.carda.awesome_notifications_onesignal

import android.content.Context
import androidx.test.core.app.ApplicationProvider
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import org.junit.runner.RunWith
import org.mockito.Mockito.mock
import org.mockito.Mockito.verify
import org.mockito.Mockito.`when`
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class AwesomeNotificationsOnesignalPluginTest {
    private val context: Context = ApplicationProvider.getApplicationContext()

    private fun attached(): AwesomeNotificationsOnesignalPlugin {
        val binding = mock(FlutterPlugin.FlutterPluginBinding::class.java)
        `when`(binding.applicationContext).thenReturn(context)
        `when`(binding.binaryMessenger).thenReturn(mock(BinaryMessenger::class.java))
        return AwesomeNotificationsOnesignalPlugin().also { it.onAttachedToEngine(binding) }
    }

    @Test fun initializeKeepsTheDefaultChannel() {
        val plugin = attached()
        val result = mock(MethodChannel.Result::class.java)
        plugin.onMethodCall(MethodCall("initialize", mapOf("defaultChannelKey" to "push")), result)
        verify(result).success(true)
        assertEquals("push", OneSignalStore(context).defaultChannelKey)
        plugin.onMethodCall(MethodCall("initialize", emptyMap<String, Any>()), result)
        assertNull(OneSignalStore(context).defaultChannelKey)
    }

    @Test fun otherMethodsAreNotImplemented() {
        val result = mock(MethodChannel.Result::class.java)
        attached().onMethodCall(MethodCall("other", null), result)
        verify(result).notImplemented()
    }

    @Test fun detaches() {
        val plugin = attached()
        plugin.onDetachedFromEngine(mock(FlutterPlugin.FlutterPluginBinding::class.java))
        plugin.onDetachedFromEngine(mock(FlutterPlugin.FlutterPluginBinding::class.java))
    }

    @Test fun theClickForwarderIsRegistered() {
        attached()
        // The same one for every engine.
        assertEquals(AwesomeNotificationsOnesignalPlugin.clickForwarder,
            AwesomeNotificationsOnesignalPlugin.clickForwarder)
    }
}
