package me.carda.awesome_notifications_unifiedpush

import me.carda.android_awn_core.AwesomeNotifications
import org.unifiedpush.android.connector.FailedReason
import org.unifiedpush.android.connector.INSTANCE_DEFAULT
import org.unifiedpush.android.connector.PushService
import org.unifiedpush.android.connector.data.PushEndpoint
import org.unifiedpush.android.connector.data.PushMessage

/**
 * The connector's [PushService]: receives the distributor's events in every
 * app state (the connector starts the process for them). A push that is a
 * notification is shown through the core's Flutter-free engine; data reaches
 * Dart, now or at its next initialization.
 */
class AwnUnifiedPushService : PushService() {

    private val receiver by lazy {
        UnifiedPushReceiver(UnifiedPushStore(applicationContext)) { model ->
            AwesomeNotifications(applicationContext).createNotification(model) { /* posted */ }
        }
    }

    override fun onNewEndpoint(endpoint: PushEndpoint, instance: String) {
        if (instance != INSTANCE_DEFAULT) return
        receiver.onNewEndpoint(endpoint.url, endpoint.pubKeySet?.pubKey, endpoint.pubKeySet?.auth)
    }

    override fun onMessage(message: PushMessage, instance: String) {
        if (instance != INSTANCE_DEFAULT) return
        receiver.onMessage(message.content, message.decrypted)
    }

    override fun onRegistrationFailed(reason: FailedReason, instance: String) {
        if (instance != INSTANCE_DEFAULT) return
        receiver.onRegistrationFailed(reason.name)
    }

    override fun onUnregistered(instance: String) {
        if (instance != INSTANCE_DEFAULT) return
        receiver.onUnregistered()
    }
}
