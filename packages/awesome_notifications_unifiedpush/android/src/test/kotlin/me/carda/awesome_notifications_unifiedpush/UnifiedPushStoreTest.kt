package me.carda.awesome_notifications_unifiedpush

import android.content.Context
import androidx.test.core.app.ApplicationProvider
import me.carda.awesome_notifications_unifiedpush.UnifiedPushStore.PendingEvent
import org.json.JSONObject
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class UnifiedPushStoreTest {
    private val context: Context = ApplicationProvider.getApplicationContext()
    private val store = UnifiedPushStore(context)

    @Test fun theEndpointIsKeptAndCleared() {
        assertEquals(emptyMap<String, Any?>(), store.endpointState())
        store.saveEndpoint("https://e", "pub", "auth")
        assertEquals(
            mapOf("endpoint" to "https://e", "p256dh" to "pub", "auth" to "auth"),
            UnifiedPushStore(context).endpointState()
        )
        store.clearEndpoint()
        assertEquals(emptyMap<String, Any?>(), store.endpointState())
    }

    @Test fun theOptionsAreKept() {
        assertNull(store.vapid)
        store.saveOptions("V", "My app")
        assertEquals("V", UnifiedPushStore(context).vapid)
        assertEquals("My app", UnifiedPushStore(context).description)
        store.saveOptions(null, null)
        assertNull(store.description)
    }

    @Test fun theEventsAreKeptInOrderUntilDrained() {
        store.enqueue(PendingEvent.Data(byteArrayOf(1, 2)))
        store.enqueue(PendingEvent.Unregistered)
        val events = UnifiedPushStore(context).drain()
        assertArrayEquals(byteArrayOf(1, 2), (events[0] as PendingEvent.Data).bytes)
        assertSame(PendingEvent.Unregistered, events[1])
        assertTrue(store.drain().isEmpty())
    }

    @Test fun onlyTheLastEventsAreKept() {
        for (i in 0..UnifiedPushStore.MAX_PENDING) store.enqueue(PendingEvent.Data(byteArrayOf(i.toByte())))
        val events = store.drain()
        assertEquals(UnifiedPushStore.MAX_PENDING, events.size)
        assertArrayEquals(byteArrayOf(1), (events.first() as PendingEvent.Data).bytes)
    }

    @Test fun brokenEventsAreSkipped() {
        context.getSharedPreferences(UnifiedPushStore.PREFERENCES, Context.MODE_PRIVATE).edit()
            .putString("pending", """[{"type":"data","bytes":"%%"},{"type":"other"},1,{"type":"unregistered"}]""")
            .commit()
        assertEquals(listOf(PendingEvent.Unregistered), store.drain())
        context.getSharedPreferences(UnifiedPushStore.PREFERENCES, Context.MODE_PRIVATE).edit()
            .putString("pending", "not json").commit()
        assertTrue(store.drain().isEmpty())
        assertNull(PendingEvent.fromJson(null))
        assertNull(PendingEvent.fromJson(JSONObject().put("type", "data")))
    }

    @Test fun aKeyIsReceivedOnce() {
        assertFalse(UnifiedPushIdempotency.isDuplicate(store, "a"))
        assertTrue(UnifiedPushIdempotency.isDuplicate(UnifiedPushStore(context), "a"))
        assertFalse(UnifiedPushIdempotency.isDuplicate(store, "b"))
    }

    @Test fun noKeyIsNeverADuplicate() {
        assertFalse(UnifiedPushIdempotency.isDuplicate(store, null))
        assertFalse(UnifiedPushIdempotency.isDuplicate(store, null))
        assertFalse(UnifiedPushIdempotency.isDuplicate(store, " "))
    }

    @Test fun theLastKeysAreKept() {
        for (i in 0..UnifiedPushIdempotency.CAPACITY) UnifiedPushIdempotency.isDuplicate(store, "k$i")
        assertEquals(UnifiedPushIdempotency.CAPACITY, store.recentKeys().size)
        assertFalse("the oldest was forgotten", UnifiedPushIdempotency.isDuplicate(store, "k0"))
        assertTrue(UnifiedPushIdempotency.isDuplicate(store, "k${UnifiedPushIdempotency.CAPACITY}"))
    }

    @Test fun brokenKeysStartOver() {
        assertEquals(emptyList<String>(), UnifiedPushIdempotency.decode("not json"))
        assertEquals(emptyList<String>(), UnifiedPushIdempotency.decode(null))
    }
}
