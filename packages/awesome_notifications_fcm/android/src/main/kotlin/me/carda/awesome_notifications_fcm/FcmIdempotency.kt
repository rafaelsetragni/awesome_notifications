package me.carda.awesome_notifications_fcm

import android.content.Context
import org.json.JSONArray

/**
 * Idempotency of the pushes: a push already received (the same idempotency
 * key) is dropped before it reaches the core or the silent handler, so it
 * creates no notification and emits no event again. Push services deliver at
 * least once: the same message may arrive twice.
 *
 * The key is the payload's `idempotencyKey` (set by your server), or the
 * message id Firebase gives every message. The last [CAPACITY] keys are kept
 * across restarts.
 */
object FcmIdempotency {
    /** The payload key your server sets. */
    const val PAYLOAD_KEY = "idempotencyKey"
    const val CAPACITY = 100

    private const val PREFERENCE = "recentIdempotencyKeys"

    /** The key of a push: the payload's, else Firebase's message id. */
    fun keyOf(payloadKey: String?, messageId: String?): String? =
        payloadKey?.takeIf { it.isNotBlank() } ?: messageId?.takeIf { it.isNotBlank() }

    /** True when [key] was already received (it is remembered otherwise). */
    @Synchronized
    fun isDuplicate(context: Context, key: String?): Boolean {
        if (key.isNullOrBlank()) return false
        val prefs = context.getSharedPreferences(FcmDefinitions.SHARED_FCM_DEFAULTS, Context.MODE_PRIVATE)
        val recent = try {
            val array = JSONArray(prefs.getString(PREFERENCE, "[]"))
            MutableList(array.length()) { array.getString(it) }
        } catch (_: Exception) {
            mutableListOf()
        }
        if (recent.contains(key)) return true
        recent.add(key)
        while (recent.size > CAPACITY) recent.removeAt(0)
        // Committed now: the next push may run in a new process.
        prefs.edit().putString(PREFERENCE, JSONArray(recent).toString()).commit()
        return false
    }
}
