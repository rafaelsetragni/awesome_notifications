package me.carda.awesome_notifications_fcm

import android.content.Context
import me.carda.android_awn_core.AppLifeCycle
import me.carda.android_awn_core.NotificationLifeCycle

/**
 * The app's lifecycle when a push arrives: the core's rule (0.12), so a push
 * received with the app killed (the process started only for the push) is
 * Terminated, not Background.
 */
object FcmLifecycle {
    fun current(context: Context): NotificationLifeCycle = AppLifeCycle.current(context)
}
