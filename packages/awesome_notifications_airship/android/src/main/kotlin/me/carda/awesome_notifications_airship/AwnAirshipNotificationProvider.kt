package me.carda.awesome_notifications_airship

import android.app.Notification
import android.content.Context
import android.app.NotificationManager
import android.util.Log
import com.urbanairship.push.PushMessage
import com.urbanairship.push.notifications.NotificationArguments
import com.urbanairship.push.notifications.NotificationProvider
import com.urbanairship.push.notifications.NotificationResult
import me.carda.android_awn_core.AppLifeCycle
import me.carda.android_awn_core.AwesomeNotifications
import me.carda.android_awn_core.ChannelManager
import me.carda.android_awn_core.NotificationBuilder
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import java.util.concurrent.Executor

/**
 * Airship's notification provider, replaced: instead of building an Android
 * notification, each Airship push becomes a notification of the
 * awesome_notifications core, built and posted by its Flutter-free engine.
 *
 * The SDK calls it on a worker thread for every push it would show, in every
 * app state (its messaging service starts the process for a push). It answers
 * `CANCEL`, so the SDK posts nothing itself: it still reports the push as
 * received (Airship's analytics and `onPushReceived`), but no second copy is
 * shown.
 */
class AwnAirshipNotificationProvider(
    private val parser: AirshipPushParser,
    private val idempotency: AirshipIdempotency,
    private val buttonsOf: (String?) -> List<AirshipPushParser.Button>?,
    private val channelKeyOf: (String?) -> String?,
    private val lifeCycle: () -> String,
    private val create: (Map<String, Any?>) -> Unit,
    private val clock: () -> Long = System::currentTimeMillis
) : NotificationProvider {

    override fun onCreateNotificationArguments(
        context: Context,
        message: PushMessage
    ): NotificationArguments {
        val fallback = (clock() and 0x7fffffff).toInt()
        return NotificationArguments.newBuilder(message)
            .setNotificationChannelId(
                message.notificationChannel ?: NotificationProvider.DEFAULT_NOTIFICATION_CHANNEL)
            .setNotificationId(message.notificationTag, parser.notificationId(dataOf(message), fallback))
            .build()
    }

    override fun onCreateNotification(
        context: Context,
        arguments: NotificationArguments
    ): NotificationResult {
        val message = arguments.message
        val data = dataOf(message)
        if (!parser.isDisplayable(data)) return NotificationResult.cancel()
        if (idempotency.isDuplicate(parser.idempotencyKey(data))) return NotificationResult.cancel()
        val model = parser.buildModel(
            data = data,
            notificationId = arguments.notificationId,
            channelKey = channelKeyOf(message.notificationChannel),
            buttons = buttonsOf(message.interactiveNotificationType),
            createdDate = nowUtc(clock()),
            lifeCycle = lifeCycle()
        )
        try {
            create(model + (NotificationBuilder.PUSH_EXTRAS to data))
        } catch (error: Exception) {
            log("The push could not be shown: ${error.message}")
        }
        // The core showed it: Airship posts nothing.
        return NotificationResult.cancel()
    }

    override fun onNotificationCreated(
        context: Context,
        notification: Notification,
        arguments: NotificationArguments
    ) {
        // Never called: no Airship notification is created.
    }

    companion object {
        /** The provider of a running app, wired to the core and Airship. */
        fun create(context: Context, sdk: AirshipSdk = AirshipSdk.Default): AwnAirshipNotificationProvider {
            val app = context.applicationContext
            return AwnAirshipNotificationProvider(
                parser = AirshipPushParser(),
                idempotency = AirshipIdempotency(app),
                buttonsOf = { sdk.buttons(app, it) },
                channelKeyOf = { channelKey(app, it) },
                lifeCycle = { AppLifeCycle.current(app).name },
                // On this worker thread (Airship waits for the provider), so the
                // notification is posted before the SDK lets the process go.
                create = { model ->
                    AwesomeNotifications(app, Executor(Runnable::run)).createNotification(model) { }
                }
            )
        }

        /** The data of a push, as the FCM data map Airship received. */
        fun dataOf(message: PushMessage): Map<String, String> {
            val bundle = message.getPushBundle()
            val data = LinkedHashMap<String, String>()
            for (key in bundle.keySet()) bundle.getString(key)?.let { data[key] = it }
            return data
        }

        /**
         * The core channel to show a push in: the push's Airship channel when
         * the app created it in the core, else the first core channel of the
         * app (as the FCM package does).
         */
        fun channelKey(context: Context, requested: String?): String? {
            if (requested != null && ChannelManager.getChannel(requested) != null) return requested
            val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            val ids = manager?.notificationChannels?.map { it.id }.orEmpty()
            return ids.firstOrNull { ChannelManager.getChannel(it) != null }
                ?: requested
                ?: ids.firstOrNull { !it.startsWith(AIRSHIP_CHANNEL_PREFIX) }
        }

        /** UTC, formatted as the core's dates. */
        fun nowUtc(millis: Long): String {
            val formatter = SimpleDateFormat("yyyy-MM-dd HH:mm:ss", Locale.US)
            formatter.timeZone = TimeZone.getTimeZone("UTC")
            return formatter.format(Date(millis))
        }

        private const val AIRSHIP_CHANNEL_PREFIX = "com.urbanairship"

        internal fun log(message: String) {
            try {
                Log.w(AirshipDefinitions.TAG, message)
            } catch (_: RuntimeException) {
                // Plain JVM tests: no Log.
            }
        }
    }
}
