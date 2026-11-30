package me.carda.awesome_notifications_foreground_service

import android.content.Context
import me.carda.android_awn_core.CancelInterceptor
import me.carda.android_awn_core.Definitions
import me.carda.android_awn_core.MapUtils
import me.carda.awesome_notifications.core.services.ForegroundService

/**
 * 0.12.1 `NotificationActionReceiver`: an action that dismisses the notification
 * of a foreground service stops the service (a typed reply doesn't).
 */
internal object ForegroundActionInterceptor : CancelInterceptor {
    override fun onActionDismiss(context: Context, content: Map<String, Any?>) {
        if (content[Definitions.NOTIFICATION_CREATED_SOURCE] != ForegroundKeys.SOURCE) return
        if (!(content[Definitions.NOTIFICATION_BUTTON_KEY_INPUT] as? String).isNullOrEmpty()) return
        MapUtils.getInstance().getInt(content[Definitions.NOTIFICATION_ID])
            ?.let { ForegroundService.stop(it) }
    }
}
