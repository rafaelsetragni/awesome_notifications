package me.carda.awesome_notifications_onesignal

import android.content.Context
import androidx.test.core.app.ApplicationProvider
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class OneSignalStoreTest {
    private val context: Context = ApplicationProvider.getApplicationContext()

    @Test fun keepsAndForgetsTheDefaultChannel() {
        OneSignalStore(context).defaultChannelKey = "push"
        assertEquals("push", OneSignalStore(context).defaultChannelKey)
        OneSignalStore(context).defaultChannelKey = " "
        assertNull(OneSignalStore(context).defaultChannelKey)
        OneSignalStore(context).defaultChannelKey = "push"
        OneSignalStore(context).defaultChannelKey = null
        assertNull(OneSignalStore(context).defaultChannelKey)
    }

    @Test fun keepsTheLastPushes() {
        val store = OneSignalStore(context)
        for (i in 0..OneSignalStore.CAPACITY) store.rememberPush("id$i", "push$i")
        // The oldest one left; a repeated one moves to the end.
        assertNull(store.push("id0"))
        assertEquals("push1", OneSignalStore(context).push("id1"))
        store.rememberPush("id1", "again")
        store.rememberPush("new", "x")
        assertEquals("again", store.push("id1"))
        assertNull(store.push("id2"))
        assertNull(store.push("unknown"))
    }

    @Test fun aBrokenStoreIsEmpty() {
        context.getSharedPreferences("awesome_notifications_onesignal", Context.MODE_PRIVATE)
            .edit().putString("pushes", "{bad").commit()
        assertNull(OneSignalStore(context).push("x"))
        OneSignalStore(context).rememberPush("x", "y")
        assertEquals("y", OneSignalStore(context).push("x"))
    }
}
