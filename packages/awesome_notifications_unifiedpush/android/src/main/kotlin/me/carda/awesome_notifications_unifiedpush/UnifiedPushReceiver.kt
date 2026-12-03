package me.carda.awesome_notifications_unifiedpush

import android.util.Log

/**
 * What happens with each event of the distributor, kept apart from the
 * Android service so it is testable: [create] shows a notification through
 * the core.
 */
class UnifiedPushReceiver(
    private val store: UnifiedPushStore,
    private val create: (Map<String, Any?>) -> Unit
) {

    fun onNewEndpoint(url: String, p256dh: String?, auth: String?) {
        // Without its keys the server can't encrypt for this app (a distributor
        // of the old spec): the registration counts as failed.
        if (p256dh.isNullOrBlank() || auth.isNullOrBlank()) {
            log("The distributor gave an endpoint without Web Push keys; it was ignored.")
            UnifiedPushEvents.answerRegistration(false, UnifiedPushDefinitions.REASON_INTERNAL_ERROR)
            return
        }
        store.saveEndpoint(url, p256dh, auth)
        UnifiedPushEvents.answerRegistration(true)
        UnifiedPushEvents.listener?.onNewEndpoint(store.endpointState())
    }

    fun onMessage(content: ByteArray, decrypted: Boolean) {
        if (!decrypted) {
            log("A message could not be decrypted; it was ignored.")
            return
        }
        val payload = UnifiedPushPayload.parse(content)
        if (UnifiedPushIdempotency.isDuplicate(store, payload.idempotencyKey)) return
        if (payload.isNotification) {
            create(payload.toNotificationModel())
            return
        }
        val listener = UnifiedPushEvents.listener
        if (listener != null) listener.onData(content)
        else store.enqueue(UnifiedPushStore.PendingEvent.Data(content))
    }

    fun onRegistrationFailed(reason: String) {
        UnifiedPushEvents.answerRegistration(false, reason)
    }

    fun onUnregistered() {
        store.clearEndpoint()
        val listener = UnifiedPushEvents.listener
        if (listener != null) listener.onUnregistered()
        else store.enqueue(UnifiedPushStore.PendingEvent.Unregistered)
    }

    private fun log(message: String) {
        try {
            Log.w(UnifiedPushDefinitions.TAG, message)
        } catch (_: RuntimeException) {
            // Plain JVM tests: no Log.
        }
    }
}
