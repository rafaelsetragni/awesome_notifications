package me.carda.awesome_notifications_unifiedpush

import android.content.Context
import androidx.test.core.app.ApplicationProvider
import me.carda.awesome_notifications_unifiedpush.UnifiedPushStore.PendingEvent
import org.junit.After
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.unifiedpush.android.connector.FailedReason
import org.unifiedpush.android.connector.INSTANCE_DEFAULT
import org.unifiedpush.android.connector.data.PublicKeySet
import org.unifiedpush.android.connector.data.PushEndpoint
import org.unifiedpush.android.connector.data.PushMessage

/** The connector's events, through the service. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class AwnUnifiedPushServiceTest {
    private val context: Context = ApplicationProvider.getApplicationContext()
    private val service = Robolectric.buildService(AwnUnifiedPushService::class.java).create().get()
    private val store = UnifiedPushStore(context)
    private val answers = mutableListOf<Pair<Boolean, String?>>()

    @After fun reset() = UnifiedPushEvents.answerRegistration(false)

    @Test fun theEndpoint() {
        UnifiedPushEvents.awaitRegistration { ok, reason -> answers.add(ok to reason) }
        service.onNewEndpoint(PushEndpoint("https://e", PublicKeySet("pub", "auth"), false), INSTANCE_DEFAULT)
        assertEquals("https://e", store.endpointState()["endpoint"])
        assertEquals(listOf(true to null), answers)
    }

    @Test fun aFailure() {
        UnifiedPushEvents.awaitRegistration { ok, reason -> answers.add(ok to reason) }
        service.onRegistrationFailed(FailedReason.NETWORK, INSTANCE_DEFAULT)
        assertEquals(listOf(false to "NETWORK"), answers)
    }

    @Test fun dataAndUnregistrationAreKeptForDart() {
        service.onMessage(PushMessage("ping".toByteArray(), true), INSTANCE_DEFAULT)
        store.saveEndpoint("https://e", "pub", "auth")
        service.onUnregistered(INSTANCE_DEFAULT)
        val kept = store.drain()
        assertArrayEquals("ping".toByteArray(), (kept[0] as PendingEvent.Data).bytes)
        assertEquals(PendingEvent.Unregistered, kept[1])
        assertTrue(store.endpointState().isEmpty())
    }

    @Test fun aNotificationGoesToTheCore() {
        // No channel exists here: the core refuses it, without an error escaping.
        service.onMessage(
            PushMessage("""{"content":{"id":1,"channelKey":"none"}}""".toByteArray(), true),
            INSTANCE_DEFAULT
        )
        assertTrue(store.drain().isEmpty())
    }

    @Test fun otherInstancesAreIgnored() {
        UnifiedPushEvents.awaitRegistration { ok, reason -> answers.add(ok to reason) }
        service.onNewEndpoint(PushEndpoint("https://e", PublicKeySet("pub", "auth"), false), "other")
        service.onMessage(PushMessage("ping".toByteArray(), true), "other")
        service.onRegistrationFailed(FailedReason.NETWORK, "other")
        service.onUnregistered("other")
        assertTrue(answers.isEmpty())
        assertTrue(store.endpointState().isEmpty())
        assertTrue(store.drain().isEmpty())
    }
}
