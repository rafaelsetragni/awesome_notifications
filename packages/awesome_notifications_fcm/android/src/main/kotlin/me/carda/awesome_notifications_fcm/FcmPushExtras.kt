package me.carda.awesome_notifications_fcm

import android.os.Bundle
import com.google.firebase.messaging.RemoteMessage

/**
 * The push's own keys (`google.message_id`, `google.sent_time`, `from`,
 * `collapse_key`, the data keys…), kept by the core in the notification it
 * shows and in the intent its tap opens, so other code in the app (e.g.
 * firebase_messaging) recognizes the push.
 */
internal object FcmPushExtras {

    fun of(message: RemoteMessage): Map<String, String> =
        of(message.toIntent().extras)

    fun of(bundle: Bundle?): Map<String, String> {
        val extras = LinkedHashMap<String, String>()
        bundle ?: return extras
        for (key in bundle.keySet()) {
            @Suppress("DEPRECATION")
            when (val value = bundle.get(key)) {
                is String -> extras[key] = value
                is Number, is Boolean -> extras[key] = value.toString()
                else -> {} // binary or nested values: not a key of the push
            }
        }
        extras.remove(WAKE_LOCK_ID)
        return extras
    }

    /** Set by the system on the delivered intent, not by the sender. */
    private const val WAKE_LOCK_ID = "androidx.content.wakelockid"
}
