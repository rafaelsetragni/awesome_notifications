package me.carda.awesome_notifications_unifiedpush

import android.content.Context
import androidx.test.core.app.ApplicationProvider
import me.carda.awesome_notifications_unifiedpush.UnifiedPushStore.PendingEvent
import org.junit.After
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class UnifiedPushReceiverTest {
    private val context: Context = ApplicationProvider.getApplicationContext()
    private val store = UnifiedPushStore(context)
    private val created = mutableListOf<Map<String, Any?>>()
    private val receiver = UnifiedPushReceiver(store) { created.add(it) }
    private val answers = mutableListOf<Pair<Boolean, String?>>()

    private class Recorder : UnifiedPushEvents.Listener {
        val endpoints = mutableListOf<Map<String, Any?>>()
        val data = mutableListOf<ByteArray>()
        var unregistered = 0
        override fun onNewEndpoint(state: Map<String, Any?>) { endpoints.add(state) }
        override fun onData(bytes: ByteArray) { data.add(bytes) }
        override fun onUnregistered() { unregistered++ }
    }

    @Before fun waitRegistration() {
        UnifiedPushEvents.awaitRegistration { ok, reason -> answers.add(ok to reason) }
    }

    @After fun reset() {
        UnifiedPushEvents.listener = null
        UnifiedPushEvents.answerRegistration(false)
    }

    @Test fun anEndpointIsKeptAndAnswersTheRegistration() {
        val recorder = Recorder().also { UnifiedPushEvents.listener = it }
        receiver.onNewEndpoint("https://e", "pub", "auth")
        assertEquals(listOf(true to null), answers)
        assertEquals("https://e", store.endpointState()["endpoint"])
        assertEquals(listOf(store.endpointState()), recorder.endpoints)
        // A change later, with no registration waiting: only the app hears it.
        receiver.onNewEndpoint("https://f", "pub", "auth")
        assertEquals(1, answers.size)
        assertEquals(2, recorder.endpoints.size)
    }

    @Test fun anEndpointWithoutKeysFailsTheRegistration() {
        receiver.onNewEndpoint("https://e", null, "auth")
        receiver.onNewEndpoint("https://e", "pub", "")
        assertEquals(listOf(false to UnifiedPushDefinitions.REASON_INTERNAL_ERROR), answers)
        assertTrue(store.endpointState().isEmpty())
    }

    @Test fun aFailureAnswersTheRegistration() {
        receiver.onRegistrationFailed("NETWORK")
        assertEquals(listOf(false to "NETWORK"), answers)
    }

    @Test fun aNotificationIsShownOnce() {
        val push = """{"idempotencyKey":"k","content":"{\"id\":1,\"channelKey\":\"basic\"}"}"""
        receiver.onMessage(push.toByteArray(), decrypted = true)
        receiver.onMessage(push.toByteArray(), decrypted = true)
        assertEquals(1, created.size)
        assertEquals(mapOf("id" to 1, "channelKey" to "basic"), created.single()["content"])
    }

    @Test fun withoutAKeyEveryPushCounts() {
        val push = """{"content":{"id":1,"channelKey":"basic"}}""".toByteArray()
        receiver.onMessage(push, decrypted = true)
        receiver.onMessage(push, decrypted = true)
        assertEquals(2, created.size)
    }

    @Test fun anUndecryptedMessageIsIgnored() {
        receiver.onMessage("""{"content":{}}""".toByteArray(), decrypted = false)
        assertTrue(created.isEmpty())
        assertTrue(store.drain().isEmpty())
    }

    @Test fun dataReachesDartNowOrLater() {
        receiver.onMessage("ping".toByteArray(), decrypted = true)
        receiver.onMessage("""{"idempotencyKey":"d"}""".toByteArray(), decrypted = true)
        receiver.onMessage("""{"idempotencyKey":"d"}""".toByteArray(), decrypted = true)
        val kept = store.drain()
        assertEquals(2, kept.size)
        assertArrayEquals("ping".toByteArray(), (kept[0] as PendingEvent.Data).bytes)

        val recorder = Recorder().also { UnifiedPushEvents.listener = it }
        receiver.onMessage("pong".toByteArray(), decrypted = true)
        assertArrayEquals("pong".toByteArray(), recorder.data.single())
        assertTrue(created.isEmpty())
    }

    @Test fun anUnregistrationForgetsTheEndpoint() {
        store.saveEndpoint("https://e", "pub", "auth")
        receiver.onUnregistered()
        assertTrue(store.endpointState().isEmpty())
        assertEquals(listOf<PendingEvent>(PendingEvent.Unregistered), store.drain())

        val recorder = Recorder().also { UnifiedPushEvents.listener = it }
        receiver.onUnregistered()
        assertEquals(1, recorder.unregistered)
        assertTrue(store.drain().isEmpty())
    }

    @Test fun aNewRegistrationEndsTheOneWaiting() {
        val second = mutableListOf<Pair<Boolean, String?>>()
        UnifiedPushEvents.awaitRegistration { ok, reason -> second.add(ok to reason) }
        assertEquals(listOf(false to UnifiedPushDefinitions.REASON_INTERNAL_ERROR), answers)
        UnifiedPushEvents.answerRegistration(true)
        assertEquals(listOf(true to null), second)
    }
}
