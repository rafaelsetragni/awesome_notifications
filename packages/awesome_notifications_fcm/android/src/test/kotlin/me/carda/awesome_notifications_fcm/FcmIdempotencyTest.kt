package me.carda.awesome_notifications_fcm

import android.content.Context
import androidx.test.core.app.ApplicationProvider
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class FcmIdempotencyTest {
    private val context: Context = ApplicationProvider.getApplicationContext()

    @Test fun theKeyIsThePayloadsElseTheMessageId() {
        assertEquals("k", FcmIdempotency.keyOf("k", "m"))
        assertEquals("m", FcmIdempotency.keyOf(" ", "m"))
        assertEquals("m", FcmIdempotency.keyOf(null, "m"))
        assertNull(FcmIdempotency.keyOf(null, ""))
    }

    @Test fun aKeyIsReceivedOnce() {
        assertFalse(FcmIdempotency.isDuplicate(context, "a"))
        assertTrue(FcmIdempotency.isDuplicate(context, "a"))
        assertFalse(FcmIdempotency.isDuplicate(context, "b"))
    }

    @Test fun noKeyIsNeverADuplicate() {
        assertFalse(FcmIdempotency.isDuplicate(context, null))
        assertFalse(FcmIdempotency.isDuplicate(context, null))
        assertFalse(FcmIdempotency.isDuplicate(context, ""))
    }

    @Test fun theLastKeysAreKept() {
        for (i in 0 until FcmIdempotency.CAPACITY + 1) FcmIdempotency.isDuplicate(context, "k$i")
        assertFalse("the oldest one was forgotten", FcmIdempotency.isDuplicate(context, "k0"))
        assertTrue(FcmIdempotency.isDuplicate(context, "k${FcmIdempotency.CAPACITY}"))
    }

    @Test fun aBrokenStoreStartsOver() {
        context.getSharedPreferences(FcmDefinitions.SHARED_FCM_DEFAULTS, Context.MODE_PRIVATE)
            .edit().putString("recentIdempotencyKeys", "not json").commit()
        assertFalse(FcmIdempotency.isDuplicate(context, "a"))
        assertTrue(FcmIdempotency.isDuplicate(context, "a"))
    }
}
