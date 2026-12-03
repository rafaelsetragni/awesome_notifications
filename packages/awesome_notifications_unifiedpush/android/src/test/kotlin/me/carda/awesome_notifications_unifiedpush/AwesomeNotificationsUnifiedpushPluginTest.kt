package me.carda.awesome_notifications_unifiedpush

import android.content.Context
import android.os.Looper
import androidx.test.core.app.ApplicationProvider
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec
import java.nio.ByteBuffer
import java.util.concurrent.TimeUnit
import me.carda.awesome_notifications_unifiedpush.UnifiedPushDefinitions as Defs
import org.junit.After
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.mockito.ArgumentCaptor
import org.mockito.ArgumentMatchers.any
import org.mockito.ArgumentMatchers.eq
import org.mockito.ArgumentMatchers.isNull
import org.mockito.Mockito.atLeast
import org.mockito.Mockito.mock
import org.mockito.Mockito.verify
import org.mockito.Mockito.`when`
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.unifiedpush.android.connector.UnifiedPush
import org.unifiedpush.android.connector.data.ResolvedDistributor

/** The `awesome_notifications_unifiedpush` channel on Android. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class AwesomeNotificationsUnifiedpushPluginTest {

    private val context: Context get() = ApplicationProvider.getApplicationContext()
    private val ntfy = "io.heckel.ntfy"

    private class FakeConnector : UnifiedPushConnector {
        var installed = listOf("io.heckel.ntfy")
        var current: String? = null
        var resolved: ResolvedDistributor = ResolvedDistributor.ToSelect
        val saved = mutableListOf<String>()
        val registrations = mutableListOf<Pair<String?, String?>>()
        var unregistrations = 0
        var failure: Exception? = null
        override fun distributors() = installed
        override fun currentDistributor() = current
        override fun resolveDefaultDistributor() = resolved
        override fun saveDistributor(distributor: String) { saved.add(distributor) }
        override fun register(description: String?, vapid: String?) {
            failure?.let { throw it }
            registrations.add(description to vapid)
        }
        override fun unregister() {
            failure?.let { throw it }
            unregistrations++
        }
    }

    private lateinit var messenger: BinaryMessenger
    private lateinit var binding: FlutterPlugin.FlutterPluginBinding
    private val connector = FakeConnector()
    private val plugin = AwesomeNotificationsUnifiedpushPlugin().also { it.connector = connector }
    private val store get() = UnifiedPushStore(context)

    @Before fun setUp() {
        messenger = mock(BinaryMessenger::class.java)
        binding = mock(FlutterPlugin.FlutterPluginBinding::class.java)
        `when`(binding.applicationContext).thenReturn(context)
        `when`(binding.binaryMessenger).thenReturn(messenger)
        plugin.onAttachedToEngine(binding)
    }

    @After fun tearDown() {
        plugin.onDetachedFromEngine(binding)
        UnifiedPushEvents.answerRegistration(false)
    }

    private fun idle() = shadowOf(Looper.getMainLooper()).idle()

    private class Answer : MethodChannel.Result {
        val values = mutableListOf<Any?>()
        var notImplemented = false
        override fun success(result: Any?) { values.add(result) }
        override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) { values.add("error:$errorCode") }
        override fun notImplemented() { notImplemented = true }
    }

    private fun call(method: String, arguments: Any? = null): Answer {
        val answer = Answer()
        plugin.onMethodCall(MethodCall(method, arguments), answer)
        idle()
        return answer
    }

    private fun sentToDart(): List<MethodCall> {
        val captor = ArgumentCaptor.forClass(ByteBuffer::class.java)
        return try {
            verify(messenger, atLeast(1)).send(eq(Defs.CHANNEL), captor.capture(), isNull())
            captor.allValues.map { StandardMethodCodec.INSTANCE.decodeMethodCall(it.apply { rewind() }) }
        } catch (e: AssertionError) {
            emptyList()
        }
    }

    @Test fun attachingListensAndDetachingStops() {
        verify(messenger).setMessageHandler(eq(Defs.CHANNEL), any())
        call(Defs.METHOD_START)
        assertSame(plugin, UnifiedPushEvents.listener)
        plugin.onDetachedFromEngine(binding)
        verify(messenger).setMessageHandler(eq(Defs.CHANNEL), isNull())
        assertNull(UnifiedPushEvents.listener)
    }

    @Test fun theDefaultConnectorIsTheOfficialOne() {
        val fresh = AwesomeNotificationsUnifiedpushPlugin()
        fresh.onAttachedToEngine(binding)
        assertTrue(fresh.connector is UnifiedPushConnector.Default)
        assertEquals(emptyList<String>(), fresh.connector.distributors())
        fresh.onDetachedFromEngine(binding)
    }

    @Test fun startKeepsTheOptionsAndAnswersTheState() {
        store.saveEndpoint("https://e", "pub", "auth")
        connector.current = ntfy
        val answer = call(Defs.METHOD_START, mapOf("vapid" to "V", "description" to "My app"))
        assertEquals(
            mapOf("endpoint" to "https://e", "p256dh" to "pub", "auth" to "auth", "distributor" to ntfy),
            answer.values.single()
        )
        assertEquals("V", store.vapid)
        assertEquals("My app", store.description)
    }

    @Test fun startHandsTheEventsKept() {
        store.enqueue(UnifiedPushStore.PendingEvent.Data(byteArrayOf(7)))
        store.enqueue(UnifiedPushStore.PendingEvent.Unregistered)
        call(Defs.METHOD_START)
        val sent = sentToDart()
        assertEquals(listOf(Defs.METHOD_DATA, Defs.METHOD_UNREGISTERED), sent.map { it.method })
        assertArrayEquals(byteArrayOf(7), sent[0].argument<ByteArray>(Defs.ARG_BYTES))
        assertTrue(store.drain().isEmpty())
    }

    @Test fun theDistributors() {
        assertEquals(listOf(ntfy), call(Defs.METHOD_DISTRIBUTORS).values.single())
    }

    @Test fun registerWaitsForTheNewEndpoint() {
        call(Defs.METHOD_START, mapOf("vapid" to "V", "description" to "My app"))
        val answer = call(Defs.METHOD_REGISTER, emptyMap<String, Any?>())
        assertTrue("waiting for the distributor", answer.values.isEmpty())
        assertEquals(listOf(ntfy), connector.saved)
        assertEquals(listOf<Pair<String?, String?>>("My app" to "V"), connector.registrations)

        UnifiedPushReceiver(store) {}.onNewEndpoint("https://e", "pub", "auth")
        idle()
        assertEquals(
            mapOf("success" to Defs.REGISTRATION_SUCCEEDED, "reason" to null, "distributor" to ntfy),
            answer.values.single()
        )
        assertEquals(Defs.METHOD_NEW_ENDPOINT, sentToDart().single().method)
    }

    @Test fun registerAnswersTheDistributorsFailure() {
        val answer = call(Defs.METHOD_REGISTER, mapOf("distributor" to ntfy))
        UnifiedPushReceiver(store) {}.onRegistrationFailed("ACTION_REQUIRED")
        idle()
        assertEquals(
            mapOf("success" to Defs.REGISTRATION_FAILED, "reason" to "ACTION_REQUIRED", "distributor" to ntfy),
            answer.values.single()
        )
    }

    @Test fun registerWithoutADistributor() {
        connector.installed = emptyList()
        assertEquals(
            mapOf("success" to Defs.REGISTRATION_FAILED, "reason" to Defs.REASON_NO_DISTRIBUTOR, "distributor" to null),
            call(Defs.METHOD_REGISTER).values.single()
        )
        assertTrue(connector.saved.isEmpty())
    }

    @Test fun registerWithoutAnAnswerInTime() {
        val answer = call(Defs.METHOD_REGISTER)
        shadowOf(Looper.getMainLooper()).idleFor(Defs.REGISTRATION_TIMEOUT_MS, TimeUnit.MILLISECONDS)
        idle()
        assertEquals(Defs.REASON_INTERNAL_ERROR, (answer.values.single() as Map<*, *>)["reason"])
    }

    @Test fun anInvalidVapidKeyFailsTheRegistration() {
        connector.failure = UnifiedPush.VapidNotValidException()
        val answer = call(Defs.METHOD_REGISTER)
        assertEquals(Defs.REGISTRATION_FAILED, (answer.values.single() as Map<*, *>)["success"])
    }

    @Test fun unregisterForgetsTheEndpoint() {
        store.saveEndpoint("https://e", "pub", "auth")
        assertNull(call(Defs.METHOD_UNREGISTER).values.single())
        assertEquals(1, connector.unregistrations)
        assertTrue(store.endpointState().isEmpty())
    }

    @Test fun aFailingCallAnswersAnError() {
        connector.failure = IllegalStateException("no")
        assertEquals("error:${Defs.REASON_INTERNAL_ERROR}", call(Defs.METHOD_UNREGISTER).values.single())
    }

    @Test fun unknownCalls() {
        assertTrue(call("other").notImplemented)
    }

    @Test fun theServiceEventsReachDart() {
        call(Defs.METHOD_START)
        val receiver = UnifiedPushReceiver(store) {}
        receiver.onMessage("ping".toByteArray(), decrypted = true)
        receiver.onUnregistered()
        idle()
        assertEquals(listOf(Defs.METHOD_DATA, Defs.METHOD_UNREGISTERED), sentToDart().map { it.method })
    }
}
