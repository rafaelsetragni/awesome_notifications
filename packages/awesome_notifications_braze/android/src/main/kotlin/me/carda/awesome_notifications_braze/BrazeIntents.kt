package me.carda.awesome_notifications_braze

import android.app.ActivityOptions
import android.app.Notification
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.util.Log
import com.braze.Constants
import com.braze.push.BrazePushReceiver
import me.carda.android_awn_core.ActionType
import me.carda.android_awn_core.Definitions
import me.carda.awesome_notifications_braze.BrazeDefinitions as Braze

/**
 * Both plugins see every action on a notification the core built from a Braze
 * push. Each of its intents (the tap, the swipe, Braze's buttons) is routed
 * through this package first: the core's own intent is sent unchanged (its
 * action, dismissed and initial-action events), then the same intent Braze's
 * own notification would have sent reaches the SDK's `BrazePushReceiver`
 * (Braze's open / click / delete analytics, braze_plugin's push events, and
 * Braze's deep links where the app enabled them).
 */
object BrazeIntents {
    const val EXTRA_FORWARD = "awn.braze.forward"
    const val EXTRA_BRAZE = "awn.braze.intent"

    /** Hands an intent to the Braze SDK (replaced in tests). */
    internal var router: (Context, Intent, Boolean) -> Unit = { context, intent, onThread ->
        BrazePushReceiver.handleReceivedIntent(
            context, Intent(intent).setClass(context, BrazePushReceiver::class.java), onThread
        )
    }

    /**
     * Routes the intents of [notification] (built from [model], id [id])
     * through this package. [braze] are the push's Braze extras.
     */
    fun wrap(context: Context, id: Int, model: Map<String, Any?>, notification: Notification, braze: Bundle) {
        notification.contentIntent?.let {
            notification.contentIntent = trampoline(
                context, requestCode(id, 0), it, Intent(Constants.BRAZE_PUSH_CLICKED_ACTION).putExtras(braze))
        }
        notification.deleteIntent?.let {
            notification.deleteIntent = receiver(
                context, requestCode(id, 1), it, Intent(Constants.BRAZE_PUSH_DELETED_ACTION).putExtras(braze))
        }
        val actions = notification.actions ?: return
        @Suppress("UNCHECKED_CAST")
        val buttons = (model[Braze.MODEL_BUTTONS] as? List<Map<String, Any?>>).orEmpty()
        val fields = braze.strings()
        actions.forEachIndexed { slot, action ->
            if (!action.remoteInputs.isNullOrEmpty()) return@forEachIndexed
            val button = buttons.firstOrNull {
                it[Definitions.NOTIFICATION_BUTTON_LABEL]?.toString() == action.title?.toString()
            } ?: buttons.getOrNull(slot).takeIf { buttons.size == actions.size } ?: return@forEachIndexed
            val key = button[Definitions.NOTIFICATION_BUTTON_KEY] as? String ?: return@forEachIndexed
            // Only Braze's own buttons: the awesome sections' ones mean nothing to Braze.
            val index = (0 until Braze.MAX_BUTTONS).firstOrNull {
                fields[BrazePushParser.buttonField(it, Braze.BUTTON_TEXT)] != null &&
                    BrazePushParser.buttonKey(fields, it) == key
            } ?: return@forEachIndexed
            val click = Intent(Constants.BRAZE_ACTION_CLICKED_ACTION).putExtras(braze)
                .putExtra(Constants.BRAZE_ACTION_INDEX_KEY, index)
                .putExtra(Constants.BRAZE_ACTION_TYPE_KEY,
                    fields[BrazePushParser.buttonField(index, Braze.BUTTON_TYPE)] ?: Braze.BUTTON_TYPE_OPEN)
            fields[BrazePushParser.buttonField(index, Braze.BUTTON_ID)]
                ?.let { click.putExtra(Constants.BRAZE_ACTION_ID_KEY, it) }
            fields[BrazePushParser.buttonField(index, Braze.BUTTON_URI)]
                ?.let { click.putExtra(Constants.BRAZE_ACTION_URI_KEY, it) }
            fields[BrazePushParser.buttonField(index, "_use_webview")]
                ?.let { click.putExtra(Constants.BRAZE_ACTION_USE_WEBVIEW_KEY, it) }
            val code = requestCode(id, 2 + slot)
            val opensApp = ActionType.from(button[Definitions.NOTIFICATION_ACTION_TYPE] as? String) == ActionType.Default
            action.actionIntent =
                if (opensApp) trampoline(context, code, action.actionIntent, click)
                else receiver(context, code, action.actionIntent, click)
        }
    }

    /**
     * The extras Braze's own notification would carry, rebuilt from the
     * notification's payload (when the push's own are gone).
     */
    fun extrasFrom(payload: Map<String, Any?>): Bundle {
        val bundle = Bundle()
        for ((key, value) in payload) if (value is String) bundle.putString(key, value)
        return bundle
    }

    /**
     * Delivers what a wrapped intent carries: the core's intent first (the app
     * opens, its action event), then Braze's. [fromActivity]: Braze runs on
     * this thread, with the activity's context for its deep links (as its own
     * trampoline does).
     */
    fun deliver(context: Context, intent: Intent, fromActivity: Boolean) {
        val forward = intent.parcelable<PendingIntent>(EXTRA_FORWARD)
        try {
            forward?.send(context, 0, null, null, null, null, sendOptions())
        } catch (error: PendingIntent.CanceledException) {
            Log.w(Braze.TAG, "The notification's own intent was canceled: $error")
        }
        val braze = intent.parcelable<Intent>(EXTRA_BRAZE) ?: return
        try {
            router(context, braze, !fromActivity)
        } catch (error: Exception) {
            Log.w(Braze.TAG, "Braze could not handle a notification action: $error")
        }
    }

    private fun trampoline(context: Context, code: Int, forward: PendingIntent, braze: Intent): PendingIntent {
        val intent = Intent(context, BrazeTrampolineActivity::class.java)
            .putExtra(EXTRA_FORWARD, forward)
            .putExtra(EXTRA_BRAZE, braze)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_NO_ANIMATION)
        return PendingIntent.getActivity(context, code, intent, FLAGS)
    }

    private fun receiver(context: Context, code: Int, forward: PendingIntent, braze: Intent): PendingIntent {
        val intent = Intent(context, BrazeEventReceiver::class.java)
            .putExtra(EXTRA_FORWARD, forward)
            .putExtra(EXTRA_BRAZE, braze)
        return PendingIntent.getBroadcast(context, code, intent, FLAGS)
    }

    /** Lets the core's intent start the app from the trampoline (Android 14+). */
    private fun sendOptions(): Bundle? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            ActivityOptions.makeBasic()
                .setPendingIntentBackgroundActivityStartMode(ActivityOptions.MODE_BACKGROUND_ACTIVITY_START_ALLOWED)
                .toBundle()
        } else null

    private fun requestCode(id: Int, slot: Int): Int = id * 8 + slot

    private const val FLAGS = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE

    @Suppress("DEPRECATION")
    private inline fun <reified T : android.os.Parcelable> Intent.parcelable(key: String): T? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) getParcelableExtra(key, T::class.java)
        else getParcelableExtra(key) as? T

    @Suppress("DEPRECATION")
    internal fun Bundle.strings(): Map<String, String> {
        val out = LinkedHashMap<String, String>()
        for (key in keySet()) (get(key) as? String)?.let { out[key] = it }
        return out
    }
}
