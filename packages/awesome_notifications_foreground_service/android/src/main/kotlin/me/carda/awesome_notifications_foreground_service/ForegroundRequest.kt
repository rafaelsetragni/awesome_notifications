package me.carda.awesome_notifications_foreground_service

import android.app.Notification

/** A failure the bridge answers as a `PlatformException(code, message, details)`. */
internal data class ForegroundFailure(val code: String, val message: String, val details: String?)

/** A built notification waiting for (or shown by) the service. */
internal class ForegroundRequest(
    val id: Int,
    val notification: Notification,
    /** The model as the decorators left it, for the events. */
    val model: Map<String, Any?>,
    val startMode: ForegroundStartMode,
    val serviceType: ForegroundServiceType,
    /** The call's answer: null when the notification is shown. */
    val answer: (ForegroundFailure?) -> Unit
)
