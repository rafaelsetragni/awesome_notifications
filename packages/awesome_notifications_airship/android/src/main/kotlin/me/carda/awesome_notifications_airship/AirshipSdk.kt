package me.carda.awesome_notifications_airship

import android.content.Context
import com.urbanairship.Airship
import com.urbanairship.push.notifications.NotificationProvider

/** The calls of the Airship SDK this package makes (faked in the tests). */
interface AirshipSdk {
    /** Whether Airship is ready (took off). */
    fun isReady(): Boolean

    /** The provider that builds Airship's notifications now. */
    fun notificationProvider(): NotificationProvider?

    /** Makes [provider] build Airship's notifications. */
    fun setNotificationProvider(provider: NotificationProvider)

    /** The buttons of the action group [type] registered in Airship (null: none). */
    fun buttons(context: Context, type: String?): List<AirshipPushParser.Button>?

    /** The Airship SDK itself. */
    object Default : AirshipSdk {
        override fun isReady(): Boolean = Airship.isFlying

        override fun notificationProvider(): NotificationProvider? =
            if (Airship.isFlyingOrTakingOff) Airship.push.notificationProvider else null

        override fun setNotificationProvider(provider: NotificationProvider) {
            Airship.push.notificationProvider = provider
        }

        override fun buttons(context: Context, type: String?): List<AirshipPushParser.Button>? {
            if (type.isNullOrEmpty() || !Airship.isFlyingOrTakingOff) return null
            return Airship.push.getNotificationActionGroup(type)?.notificationActionButtons?.map {
                AirshipPushParser.Button(
                    id = it.id,
                    label = it.getLabel(context) ?: it.id,
                    foreground = it.isForegroundAction,
                    requiresInput = it.getRemoteInputs().isNotEmpty()
                )
            }
        }
    }
}
