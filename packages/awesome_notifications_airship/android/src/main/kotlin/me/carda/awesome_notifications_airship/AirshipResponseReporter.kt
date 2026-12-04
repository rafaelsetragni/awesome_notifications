package me.carda.awesome_notifications_airship

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Bundle
import com.urbanairship.push.PushManager
import me.carda.android_awn_core.CancelInterceptor
import java.util.UUID
import me.carda.awesome_notifications_airship.AirshipDefinitions as Defs

/**
 * Reports to Airship the user's response to a notification the core showed for
 * an Airship push, as if it were Airship's own: the SDK counts the open
 * (conversion send id and metadata), records the button
 * (InteractiveNotificationEvent), runs the push's actions (deep link, open URL,
 * Message Center…), and airship_flutter emits `onNotificationResponse`.
 *
 * It hands the SDK the very intent its own notifications send when tapped
 * (`PushManager.ACTION_NOTIFICATION_RESPONSE`, with the push's bundle) to its
 * `NotificationProxyReceiver`, which runs `NotificationIntentProcessor`.
 *
 * The core tells it of each tap and button through its [CancelInterceptor]
 * hook `onActionDismiss` (the user's action dismissing its notification, the
 * default of these pushes), in every app state, after the core handled the
 * action itself: both plugins see the same response.
 */
class AirshipResponseReporter(
    private val context: Context,
    private val sdk: AirshipSdk = AirshipSdk.Default,
    private val parser: AirshipPushParser = AirshipPushParser(),
    private val send: (Intent) -> Unit = { context.sendBroadcast(it) }
) : CancelInterceptor {

    override fun onActionDismiss(context: Context, content: Map<String, Any?>) {
        try {
            report(content)
        } catch (error: Exception) {
            AwnAirshipNotificationProvider.log("Airship was not told of the response: ${error.message}")
        }
    }

    /** Sends the response of [content] (a core action event) to Airship. */
    fun report(content: Map<String, Any?>): Boolean {
        val payload = payloadOf(content)
        if (!parser.isAirshipPush(payload)) return false
        val id = (content[AirshipPushParser.ID] as? Number)?.toInt() ?: -1
        val buttonKey = content[BUTTON_KEY_PRESSED] as? String ?: ""
        val foreground = buttonKey.isEmpty() ||
            sdk.buttons(context, payload[Defs.INTERACTIVE_TYPE])
                ?.firstOrNull { it.id == buttonKey }?.foreground ?: true
        send(responseIntent(payload, id, buttonKey, foreground))
        return true
    }

    /** The intent Airship's own notification would have sent. */
    fun responseIntent(
        payload: Map<String, String>,
        id: Int,
        buttonKey: String,
        foreground: Boolean
    ): Intent {
        val bundle = Bundle()
        for ((key, value) in payload) bundle.putString(key, value)
        val intent = Intent(PushManager.ACTION_NOTIFICATION_RESPONSE)
            .setClassName(context.packageName, PROXY_RECEIVER)
            .addCategory(UUID.randomUUID().toString())
            .putExtra(PushManager.EXTRA_PUSH_MESSAGE_BUNDLE, bundle)
            .putExtra(PushManager.EXTRA_NOTIFICATION_ID, id)
            // The core already opened the app: Airship "launches" it through
            // this content intent instead, which does nothing.
            .putExtra(PushManager.EXTRA_NOTIFICATION_CONTENT_INTENT, noOpIntent())
        if (buttonKey.isNotEmpty()) {
            intent.putExtra(PushManager.EXTRA_NOTIFICATION_BUTTON_ID, buttonKey)
                .putExtra(PushManager.EXTRA_NOTIFICATION_BUTTON_FOREGROUND, foreground)
                .putExtra(PushManager.EXTRA_NOTIFICATION_ACTION_BUTTON_DESCRIPTION, buttonKey)
            buttonActions(payload[Defs.INTERACTIVE_ACTIONS], buttonKey)?.let {
                intent.putExtra(PushManager.EXTRA_NOTIFICATION_BUTTON_ACTIONS_PAYLOAD, it)
            }
        }
        return intent
    }

    /** A broadcast to Airship's receiver without an action: it ignores it. */
    private fun noOpIntent(): PendingIntent = PendingIntent.getBroadcast(
        context, 0,
        Intent().setClassName(context.packageName, PROXY_RECEIVER),
        PendingIntent.FLAG_IMMUTABLE
    )

    companion object {
        /** Airship's receiver of its notifications' responses (manifest-declared). */
        const val PROXY_RECEIVER = "com.urbanairship.push.NotificationProxyReceiver"

        /** The core's key of the pressed button in an action event. */
        const val BUTTON_KEY_PRESSED = "buttonKeyPressed"

        /** The string payload of a core action event. */
        fun payloadOf(content: Map<String, Any?>): Map<String, String> {
            val payload = content[AirshipPushParser.PAYLOAD] as? Map<*, *> ?: return emptyMap()
            val strings = LinkedHashMap<String, String>()
            for ((key, value) in payload) {
                if (key is String && value is String) strings[key] = value
            }
            return strings
        }

        /** The Airship actions of [buttonKey] in the push's interactive actions. */
        fun buttonActions(raw: String?, buttonKey: String): String? {
            val actions = AirshipJson.parseObjectOrNull(raw) ?: return null
            val button = actions[buttonKey] as? Map<*, *> ?: return null
            return org.json.JSONObject(button).toString()
        }
    }
}
