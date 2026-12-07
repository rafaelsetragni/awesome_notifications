package me.carda.awesome_notifications_onesignal

import android.content.Context
import android.content.Intent
import android.util.Log
import me.carda.android_awn_core.ActionType
import me.carda.android_awn_core.CancelInterceptor
import me.carda.android_awn_core.Definitions
import me.carda.android_awn_core.NotificationLifeCycle
import me.carda.awesome_notifications_onesignal.OneSignalDefinitions as Defs
import org.json.JSONObject

/**
 * Hands the taps on the core's notifications of OneSignal pushes to the
 * OneSignal SDK, as taps on its own notifications: the core keeps its own
 * handling (the action event, `getInitialAction`), and the SDK reports the open
 * (its delivery statistics, the session's direct influence), fires its click
 * listeners (`OneSignal.Notifications.addClickListener`) and opens the app or
 * the launch URL, as for its own notifications.
 *
 * The core tells its add-ons of a tap or a button that dismisses its
 * notification ([CancelInterceptor.onActionDismiss], before the action event);
 * the SDK's own entry for a tap is the invisible activity its notifications
 * open, with the push in its extras ([Defs.OPENED_ACTIVITY]). The push is the
 * one [OneSignalPushHandler] kept.
 *
 * Not handed over: a dismiss (`DismissAction`), a silent button (it must not
 * open the app, which the SDK always does for a click), a disabled one, and a
 * tap on a notification that isn't auto-dismissible (the core tells nothing).
 */
class OneSignalClickForwarder(
    private val store: (Context) -> OneSignalStore,
    private val parser: OneSignalPushParser,
    private val start: (Context, Intent) -> Unit = { context, intent -> context.startActivity(intent) }
) : CancelInterceptor {

    override fun onActionDismiss(context: Context, content: Map<String, Any?>) {
        val intent = intentFor(context, content) ?: return
        try {
            start(context, intent)
        } catch (error: RuntimeException) {
            log("OneSignal's click activity couldn't start: ${error.message}")
        }
    }

    /** The SDK's click intent for the tap of [content], or null when it isn't one. */
    fun intentFor(context: Context, content: Map<String, Any?>): Intent? {
        val payload = content[Definitions.NOTIFICATION_PAYLOAD] as? Map<*, *> ?: return null
        val oneSignalId = payload[Defs.PAYLOAD_ID] as? String ?: return null
        val rawPayload = store(context).push(oneSignalId) ?: return null
        if (content[Definitions.NOTIFICATION_ACTION_TYPE] == ActionType.DismissAction.name) {
            return null
        }
        val buttonKey = (content[Definitions.NOTIFICATION_BUTTON_KEY_PRESSED] as? String)
            ?.takeIf { it.isNotEmpty() }
        if (buttonKey != null && !opensTheApp(rawPayload, buttonKey)) return null

        val data = try {
            JSONObject(rawPayload)
        } catch (_: Exception) {
            return null
        }
        // As the SDK's own buttons: the pressed one is the click's actionId.
        buttonKey?.let { data.put("actionId", it) }
        val id = (content[Definitions.NOTIFICATION_ID] as? Number)?.toInt() ?: 0
        return Intent().setClassName(context.packageName, Defs.OPENED_ACTIVITY)
            .putExtra(Defs.EXTRA_ONESIGNAL_DATA, data.toString())
            .putExtra(Defs.EXTRA_ANDROID_NOTIFICATION_ID, id)
            .apply { data.optString(Defs.OS_GROUP).takeIf { it.isNotEmpty() }?.let { putExtra(Defs.EXTRA_GROUP, it) } }
            .addFlags(
                Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP
            )
    }

    /** The pressed button opens the app (not silent, dismiss or disabled). */
    @Suppress("UNCHECKED_CAST")
    private fun opensTheApp(rawPayload: String, buttonKey: String): Boolean {
        val model = parser.parse(rawPayload, null, NotificationLifeCycle.Foreground) ?: return true
        val button = (model[Defs.MODEL_BUTTONS] as? List<*>)
            ?.mapNotNull { it as? Map<String, Any?> }
            ?.firstOrNull { it[Definitions.NOTIFICATION_BUTTON_KEY] == buttonKey }
            ?: return true
        return button[Definitions.NOTIFICATION_ACTION_TYPE]?.toString() !in SILENT
    }

    private fun log(message: String) {
        try {
            Log.w(Defs.TAG, message)
        } catch (_: RuntimeException) {
            // Plain JVM tests: no Log.
        }
    }

    companion object {
        private val SILENT = setOf(
            ActionType.SilentAction.name,
            ActionType.SilentBackgroundAction.name,
            ActionType.DismissAction.name,
            ActionType.DisabledAction.name
        )
    }
}
