package me.carda.awesome_notifications_airship

import android.content.Context
import androidx.test.core.app.ApplicationProvider
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** The last keys received, kept across restarts. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class AirshipIdempotencyTest {

    private val context: Context get() = ApplicationProvider.getApplicationContext()
    private val prefs get() =
        context.getSharedPreferences(AirshipIdempotency.PREFERENCES, Context.MODE_PRIVATE)

    @Before
    fun setUp() {
        prefs.edit().clear().commit()
    }

    @Test
    fun aKeyIsReceivedOnce() {
        val store = AirshipIdempotency(context)
        assertFalse(store.isDuplicate("a"))
        assertTrue(store.isDuplicate("a"))
        // Another instance (a new process) reads the same keys.
        assertTrue(AirshipIdempotency(context).isDuplicate("a"))
        assertFalse(store.isDuplicate(null))
        assertFalse(store.isDuplicate(" "))
    }

    @Test
    fun keepsTheLastKeysOnly() {
        val store = AirshipIdempotency(context)
        for (i in 0..AirshipIdempotency.CAPACITY) store.isDuplicate("k$i")
        assertFalse(store.isDuplicate("k0"))
        assertTrue(store.isDuplicate("k${AirshipIdempotency.CAPACITY}"))
    }

    @Test
    fun aCorruptStoreStartsAgain() {
        prefs.edit().putString("recentKeys", "not json").commit()
        assertEquals(emptyList<String>(), AirshipIdempotency.decode("not json"))
        assertFalse(AirshipIdempotency(context).isDuplicate("a"))
    }
}
