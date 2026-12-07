package me.carda.awesome_notifications_onesignal

import android.content.Context
import android.os.Looper
import android.util.Log
import com.onesignal.OneSignal
import com.onesignal.notifications.INotificationReceivedEvent
import com.onesignal.notifications.INotificationServiceExtension
import com.onesignal.notifications.INotificationWillDisplayEvent
import com.onesignal.notifications.internal.lifecycle.INotificationLifecycleService
import me.carda.android_awn_core.AppLifeCycle
import me.carda.android_awn_core.AwesomeNotifications
import me.carda.android_awn_core.ChannelManager

/**
 * The OneSignal SDK's notification service extension, declared in this
 * package's manifest (`com.onesignal.NotificationServiceExtension`). The SDK
 * calls it for every push, in every app state: it starts the process (with no
 * Flutter engine) for a push that arrives with the app closed.
 *
 * Open, so an app that needs its own extension can extend it (and declare its
 * class in the manifest with `tools:replace="android:value"`).
 */
open class AwnOneSignalNotificationExtension : INotificationServiceExtension {

    override fun onNotificationReceived(event: INotificationReceivedEvent) {
        handler(event.context.applicationContext ?: event.context)
            .handle(EventPush(event, ::fireWillDisplay))
    }

    /** The handler of [context]'s pushes. */
    protected open fun handler(context: Context): OneSignalPushHandler = OneSignalPushHandler(
        store = OneSignalStore(context),
        parser = OneSignalPushParser { ChannelManager.exists(context, it) },
        lifeCycle = { AppLifeCycle.current(context) },
        create = { model, done -> AwesomeNotifications(context).createNotification(model, null, done) },
        canWait = { Looper.myLooper() != Looper.getMainLooper() }
    )

    /**
     * Hands [event] to the SDK's foreground listeners, as the SDK does for its
     * own pushes (`NotificationGenerationProcessor`). The SDK has no public call
     * for it: its lifecycle service is reached through `OneSignal.getService`.
     * False when it can't be reached (the push is then shown).
     */
    protected open fun fireWillDisplay(event: INotificationWillDisplayEvent): Boolean = try {
        OneSignal.getService<INotificationLifecycleService>()
            .externalNotificationWillShowInForeground(event)
        true
    } catch (error: Throwable) {
        try {
            Log.w(OneSignalDefinitions.TAG, "OneSignal's foreground listeners unreachable: $error")
        } catch (_: RuntimeException) {
        }
        false
    }

    internal class EventPush(
        private val event: INotificationReceivedEvent,
        private val fire: (INotificationWillDisplayEvent) -> Boolean
    ) : ReceivedPush {
        override val rawPayload: String get() = event.notification.rawPayload
        override val restoring: Boolean get() = event.restoring
        override fun preventDefault(discard: Boolean) = event.preventDefault(discard)

        override fun willDisplay(timeoutMs: Long): Boolean {
            val willDisplay = OneSignalWillDisplay(event.notification)
            if (!fire(willDisplay)) return true
            return willDisplay.shouldDisplay(timeoutMs)
        }
    }
}
