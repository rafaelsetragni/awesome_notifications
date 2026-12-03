package me.carda.awesome_notifications_fcm

import android.os.Bundle
import com.google.firebase.messaging.RemoteMessage
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** The push's own keys the core keeps in the notification and its tap's intent. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class FcmPushExtrasTest {

    @Test fun everyKeyOfThePushIsKeptAsText() {
        val message = RemoteMessage(Bundle().apply {
            putString("google.message_id", "0:1%x")
            putLong("google.sent_time", 1700000000000L)
            putInt("google.ttl", 60)
            putBoolean("flag", true)
            putString("from", "123")
            putString("collapse_key", "app")
            putString("orderId", "9")
            putByteArray("rawData", byteArrayOf(1))
            putBundle("nested", Bundle())
            putInt("androidx.content.wakelockid", 3)
        })
        assertEquals(
            mapOf(
                "google.message_id" to "0:1%x",
                "google.sent_time" to "1700000000000",
                "google.ttl" to "60",
                "flag" to "true",
                "from" to "123",
                "collapse_key" to "app",
                "orderId" to "9"
            ),
            FcmPushExtras.of(message)
        )
    }

    @Test fun noBundleNoKeys() {
        assertTrue(FcmPushExtras.of(null as Bundle?).isEmpty())
    }
}
