package me.carda.awesome_notifications_onesignal

import android.content.Context
import androidx.test.core.app.ApplicationProvider
import com.onesignal.notifications.IDisplayableMutableNotification
import com.onesignal.notifications.INotificationReceivedEvent
import com.onesignal.notifications.INotificationWillDisplayEvent
import me.carda.android_awn_core.NotificationLifeCycle
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.mockito.Mockito.mock
import org.mockito.Mockito.verify
import org.mockito.Mockito.`when`
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class AwnOneSignalNotificationExtensionTest {
    private val context: Context = ApplicationProvider.getApplicationContext()
    private val raw = JSONObject(mapOf(
        "alert" to "Body", "custom" to JSONObject(mapOf("i" to "os-1")).toString()
    )).toString()

    private val notification = mock(IDisplayableMutableNotification::class.java).also {
        `when`(it.rawPayload).thenReturn(raw)
        `when`(it.title).thenReturn("Hi")
    }

    private fun event(): INotificationReceivedEvent = mock(INotificationReceivedEvent::class.java).also {
        `when`(it.context).thenReturn(context)
        `when`(it.notification).thenReturn(notification)
    }

    /** Fires the listeners with [listener] instead of the SDK's. */
    private open inner class Testable(
        val lifeCycle: NotificationLifeCycle,
        val listener: ((INotificationWillDisplayEvent) -> Unit)? = null
    ) : AwnOneSignalNotificationExtension() {
        val created = mutableListOf<Map<String, Any?>>()
        override fun handler(context: Context) = OneSignalPushHandler(
            store = OneSignalStore(context).apply { defaultChannelKey = "push" },
            parser = OneSignalPushParser { false },
            lifeCycle = { lifeCycle },
            create = { model, done -> created.add(model); done(true) },
            canWait = { true },
            background = { it.run() },
            timeoutMs = 50
        )

        public override fun fireWillDisplay(event: INotificationWillDisplayEvent): Boolean {
            val listener = listener ?: return super.fireWillDisplay(event)
            listener(event)
            return true
        }
    }

    @Test fun aPushIsShownByTheCore() {
        val event = event()
        val extension = Testable(NotificationLifeCycle.Background)
        extension.onNotificationReceived(event)
        verify(event).preventDefault(true)
        assertEquals(1, extension.created.size)
    }

    @Test fun inForegroundTheListenersSeeTheSdksNotification() {
        val seen = mutableListOf<String?>()
        val shown = Testable(NotificationLifeCycle.Foreground) { seen.add(it.notification.title) }
        shown.onNotificationReceived(event())
        assertEquals(listOf<String?>("Hi"), seen)
        assertEquals(1, shown.created.size)

        val hidden = Testable(NotificationLifeCycle.Foreground) { it.preventDefault(true) }
        hidden.onNotificationReceived(event())
        assertTrue(hidden.created.isEmpty())

        val later = Testable(NotificationLifeCycle.Foreground) {
            it.preventDefault()
            it.notification.display()
        }
        later.onNotificationReceived(event())
        assertEquals(1, later.created.size)
    }

    @Test fun withoutTheSdkTheListenersAreSkipped() {
        // OneSignal isn't initialized here: its service can't be reached.
        val extension = Testable(NotificationLifeCycle.Foreground)
        extension.onNotificationReceived(event())
        assertEquals(1, extension.created.size)
        assertFalse(extension.fireWillDisplay(mock(INotificationWillDisplayEvent::class.java)))
    }

    @Test fun restoringIsRead() {
        val event = event()
        `when`(event.restoring).thenReturn(true)
        val extension = Testable(NotificationLifeCycle.Background)
        extension.onNotificationReceived(event)
        assertTrue(extension.created.isEmpty())
    }

    @Test fun theDefaultHandlerShowsThroughTheCore() {
        // On the main thread: the core's answer isn't awaited.
        val event = event()
        AwnOneSignalNotificationExtension().onNotificationReceived(event)
        verify(event).preventDefault(true)
    }
}
