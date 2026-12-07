package me.carda.awesome_notifications_braze

import android.app.Notification
import android.content.Context
import android.os.Bundle
import com.braze.IBrazeNotificationFactory
import com.braze.models.push.BrazeNotificationPayload
import com.braze.push.BrazeNotificationFactory
import me.carda.android_awn_core.ChannelManager

/**
 * Braze's notification factory, replaced: the SDK hands it every push it is
 * about to show (in every app state, after its own checks and deduplication).
 * The core shows the push and the SDK gets no notification to post (null);
 * the pushes the core doesn't take are built by Braze's own factory.
 */
class AwnBrazeNotificationFactory internal constructor(
    private val handlerOf: (Context) -> BrazePushHandler,
    private val analyticsOf: (Context) -> BrazeAnalytics,
    private val fallback: () -> IBrazeNotificationFactory
) : IBrazeNotificationFactory {

    constructor() : this(::defaultHandler, { BrazeAnalytics.Default(it) }, { BrazeNotificationFactory.instance })

    override fun createNotification(payload: BrazeNotificationPayload): Notification? {
        val context = payload.context?.applicationContext
            ?: return fallback().createNotification(payload)
        val raw = payload.notificationExtras.strings()
        val extras = payload.brazeExtras.strings()
        val outcome = handlerOf(context).handle(raw, extras) { id ->
            BrazeRawExtras.put(id, Bundle(payload.notificationExtras))
        }
        return when (outcome) {
            BrazePushHandler.Outcome.Shown -> {
                analyticsOf(context).onDisplayed(payload)
                null
            }
            BrazePushHandler.Outcome.ShownByBraze -> fallback().createNotification(payload)
            BrazePushHandler.Outcome.NotShown -> null
        }
    }

    companion object {
        fun defaultHandler(context: Context): BrazePushHandler {
            val store = BrazeStore(context)
            return BrazePushHandler(
                parser = BrazePushParser(),
                defaultChannelKey = { store.defaultChannelKey },
                channelExists = { ChannelManager.exists(context, it) },
                firstChannel = { firstChannel(context) },
                poster = CorePoster(context)
            )
        }

        /** The first channel the app created (as the FCM package falls back to). */
        fun firstChannel(context: Context): String? {
            val manager = context.getSystemService(Context.NOTIFICATION_SERVICE)
                as? android.app.NotificationManager ?: return null
            return manager.notificationChannels
                .firstOrNull { it.id != BrazeDefinitions.DEFAULT_CHANNEL_ID }?.id
        }

        /** The string values of a Braze bundle (FCM data and key-value pairs are strings). */
        @Suppress("DEPRECATION")
        fun Bundle?.strings(): Map<String, String> {
            val bundle = this ?: return emptyMap()
            val out = LinkedHashMap<String, String>()
            for (key in bundle.keySet()) (bundle.get(key) as? String)?.let { out[key] = it }
            return out
        }
    }
}
