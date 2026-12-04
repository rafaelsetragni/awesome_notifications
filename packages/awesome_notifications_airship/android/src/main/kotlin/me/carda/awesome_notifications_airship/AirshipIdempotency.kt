package me.carda.awesome_notifications_airship

import android.content.Context
import org.json.JSONArray

/**
 * Idempotency of the pushes: a push already received (the same idempotency
 * key) creates no notification and emits no event again. Push services deliver
 * at least once: the same message may arrive twice.
 *
 * The key is the payload's `idempotencyKey`, else Airship's send id. The last
 * [CAPACITY] keys are kept across restarts, in the app's preferences.
 */
class AirshipIdempotency(context: Context) {

    private val prefs = context.applicationContext
        .getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)

    /** True when [key] was already received (it is remembered otherwise). */
    fun isDuplicate(key: String?): Boolean {
        if (key.isNullOrBlank()) return false
        synchronized(LOCK) {
            val recent = decode(prefs.getString(RECENT_KEYS, null)).toMutableList()
            if (recent.contains(key)) return true
            recent.add(key)
            while (recent.size > CAPACITY) recent.removeAt(0)
            // Committed now: the next push may run in a new process.
            prefs.edit().putString(RECENT_KEYS, JSONArray(recent).toString()).commit()
            return false
        }
    }

    companion object {
        const val PREFERENCES = "awesome_notifications_airship"
        const val CAPACITY = 100
        private const val RECENT_KEYS = "recentKeys"
        private val LOCK = Any()

        internal fun decode(raw: String?): List<String> = try {
            val array = JSONArray(raw ?: "[]")
            List(array.length()) { array.getString(it) }
        } catch (_: Exception) {
            emptyList()
        }
    }
}
