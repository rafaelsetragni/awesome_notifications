package me.carda.awesome_notifications_unifiedpush

/**
 * Process-global bridge between [AwnUnifiedPushService] (which the connector
 * starts, with or without a Flutter engine) and the plugin: the service
 * publishes here, and the plugin listens while Dart is initialized.
 */
object UnifiedPushEvents {

    interface Listener {
        fun onNewEndpoint(state: Map<String, Any?>)
        fun onData(bytes: ByteArray)
        fun onUnregistered()
    }

    /** The registration's answer: the code Dart reads, and its failure. */
    fun interface RegistrationCallback {
        fun onAnswer(succeeded: Boolean, reason: String?)
    }

    @Volatile
    var listener: Listener? = null

    private var pendingRegistration: RegistrationCallback? = null

    /** Waits for the distributor's answer to the registration just sent. */
    @Synchronized
    fun awaitRegistration(callback: RegistrationCallback) {
        pendingRegistration?.onAnswer(false, UnifiedPushDefinitions.REASON_INTERNAL_ERROR)
        pendingRegistration = callback
    }

    /** Answers the registration being waited for (none: nothing happens). */
    fun answerRegistration(succeeded: Boolean, reason: String? = null) {
        val callback = synchronized(this) {
            pendingRegistration.also { pendingRegistration = null }
        }
        callback?.onAnswer(succeeded, reason)
    }
}
