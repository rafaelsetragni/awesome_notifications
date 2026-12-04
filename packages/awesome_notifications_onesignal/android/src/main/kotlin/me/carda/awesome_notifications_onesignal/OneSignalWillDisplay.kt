package me.carda.awesome_notifications_onesignal

import com.onesignal.notifications.IDisplayableNotification
import com.onesignal.notifications.INotificationWillDisplayEvent
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

/**
 * The SDK's foreground "will display" event for a push the core shows: its
 * listeners call [preventDefault] to hide it, and `notification.display()` to
 * show it after all, exactly as with the SDK's own event
 * (`NotificationWillDisplayEvent`, OneSignal Android SDK 5). The decision is
 * read with [shouldDisplay].
 */
class OneSignalWillDisplay(base: IDisplayableNotification) : INotificationWillDisplayEvent {

    @Volatile private var prevented = false
    @Volatile private var discarded = false
    @Volatile private var displayed: Boolean? = null
    private val decided = CountDownLatch(1)

    override val notification: IDisplayableNotification =
        object : IDisplayableNotification by base {
            override fun display() = decide(true)
        }

    override fun preventDefault() = preventDefault(false)

    override fun preventDefault(discard: Boolean) {
        // As the SDK: preventDefault(false) then (true) discards it.
        if (prevented && discard) decide(false)
        prevented = true
        discarded = discard
    }

    private fun decide(show: Boolean) {
        if (displayed == null) displayed = show
        decided.countDown()
    }

    /**
     * Called once the listeners ran: shown unless one prevented it; a
     * prevented one waits (up to [timeoutMs]) for `display()`.
     */
    fun shouldDisplay(timeoutMs: Long): Boolean {
        displayed?.let { return it }
        if (!prevented) return true
        if (discarded) return false
        decided.await(timeoutMs, TimeUnit.MILLISECONDS)
        return displayed == true
    }
}
