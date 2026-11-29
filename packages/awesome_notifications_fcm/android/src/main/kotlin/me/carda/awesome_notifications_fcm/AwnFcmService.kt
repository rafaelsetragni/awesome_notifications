package me.carda.awesome_notifications_fcm

import android.content.Intent
import android.net.Uri
import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage
import me.carda.android_awn_core.AwesomeNotifications
import kotlin.math.abs

/**
 * The FirebaseMessagingService that receives every push. Registered in the
 * plugin manifest, so it runs in all app states (foreground / background /
 * terminated) for data messages.
 *
 * Displayable messages are turned into a core payload and posted through the
 * Flutter-free [AwesomeNotifications] engine (no Flutter engine required). Pure
 * data messages are routed to the silent handler — to the attached plugin if the
 * app is alive, otherwise to a headless Dart isolate.
 */
class AwnFcmService : FirebaseMessagingService() {

    private val parser = FcmMessageParser()

    /**
     * As 0.12: EVERY push goes through [onMessageReceived], also one with a
     * `notification` block while the app is in background or killed (which the
     * Firebase SDK would display itself, with no awesome events). The rest
     * (tokens, deleted / sent messages) stays with the SDK.
     */
    override fun handleIntent(intent: Intent) {
        val isMessage = intent.action == ACTION_RECEIVE || intent.action == ACTION_DIRECT_BOOT_RECEIVE
        val type = intent.getStringExtra(EXTRA_MESSAGE_TYPE) ?: MESSAGE_TYPE_GCM
        if (!isMessage || type != MESSAGE_TYPE_GCM) {
            super.handleIntent(intent)
            return
        }
        // Only FCM's own id: a sender's data key (e.g. `message_id`) is no id.
        if (alreadyReceived(intent.getStringExtra(EXTRA_MESSAGE_ID))) return
        val extras = intent.extras ?: return
        onMessageReceived(RemoteMessage(extras))
    }

    override fun onNewToken(token: String) {
        FcmDefaultsManager.setLastToken(this, token)
        FcmEventsReceiver.notifyFcmToken(token)
    }

    override fun onMessageReceived(remoteMessage: RemoteMessage) {
        val data = remoteMessage.data
        val notification = remoteMessage.notification?.let {
            FcmMessageParser.StandardNotification(
                title = it.title,
                body = it.body,
                channelId = it.channelId,
                imageUrl = it.imageUrl?.let(Uri::toString),
                sticky = it.sticky
            )
        }

        val notificationId = messageIdToInt(remoteMessage)

        if (parser.isDisplayable(data, notification)) {
            val lifeCycle = FcmLifecycle.current(applicationContext)
            val model = parser.buildAwesomeMap(
                applicationContext, notificationId, data, notification, lifeCycle
            )
            AwesomeNotifications(applicationContext).createNotification(model) { /* posted */ }
        } else {
            val silentData = SilentDataModel().apply {
                createdLifeCycle = FcmLifecycle.current(applicationContext)
            }.fromData(data)
            // A foreground plugin consumes it directly; otherwise a headless
            // isolate runs the registered background handler.
            if (!FcmEventsReceiver.notifySilentData(silentData)) {
                FcmBackgroundExecutor.enqueue(applicationContext, silentData)
            }
        }
    }

    companion object {
        internal const val ACTION_RECEIVE = "com.google.android.c2dm.intent.RECEIVE"
        internal const val ACTION_DIRECT_BOOT_RECEIVE = "com.google.firebase.messaging.RECEIVE_DIRECT_BOOT"
        private const val EXTRA_MESSAGE_TYPE = "message_type"
        private const val MESSAGE_TYPE_GCM = "gcm"
        private const val EXTRA_MESSAGE_ID = "google.message_id"

        /** The last message ids received: FCM may deliver one twice. */
        private val recentIds = ArrayDeque<String>()

        @Synchronized
        internal fun alreadyReceived(messageId: String?): Boolean {
            if (messageId.isNullOrEmpty()) return false
            if (recentIds.contains(messageId)) return true
            if (recentIds.size >= 10) recentIds.removeFirst()
            recentIds.addLast(messageId)
            return false
        }
    }

    /** Derives a stable notification id from the FCM message id, else random. */
    private fun messageIdToInt(remoteMessage: RemoteMessage): Int {
        val messageId = remoteMessage.messageId
        if (!messageId.isNullOrEmpty()) {
            Regex("^.*:(\\d{1,8})%").find(messageId)?.groupValues?.getOrNull(1)?.toIntOrNull()
                ?.let { return it }
            return abs(messageId.hashCode())
        }
        return abs((System.nanoTime()).toInt())
    }
}
