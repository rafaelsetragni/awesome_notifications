package me.carda.awesome_notifications_foreground_service

/** The channel contract of 0.12.1. */
internal object ForegroundKeys {
    const val METHOD_START = "startForeground"
    const val METHOD_STOP = "stopForeground"
    const val MODEL = "notificationModel"
    const val START_MODE = "startMode"
    const val SERVICE_TYPE = "foregroundServiceType"
    const val ID = "id"

    /** `createdSource` of a foreground service's notification (0.12.1 `NotificationSource`). */
    const val SOURCE = "ForegroundService"

    /** A schedule add-on's block: a foreground service starts now. */
    const val SCHEDULE = "schedule"
}
