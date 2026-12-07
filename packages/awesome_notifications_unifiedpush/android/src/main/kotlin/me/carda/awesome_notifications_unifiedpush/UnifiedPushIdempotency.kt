package me.carda.awesome_notifications_unifiedpush

import org.json.JSONArray

/**
 * Idempotency of the pushes: a push already received (the same idempotency
 * key) creates no notification and emits no event again. Push services deliver
 * at least once: the same message may arrive twice.
 *
 * The key is the payload's `idempotencyKey` (set by your server): the Android
 * distributors give the app no message id. The last [CAPACITY] keys are kept
 * across restarts.
 */
object UnifiedPushIdempotency {
    /** The payload key your server sets. */
    const val PAYLOAD_KEY = "idempotencyKey"
    const val CAPACITY = 100

    /** True when [key] was already received (it is remembered otherwise). */
    @Synchronized
    fun isDuplicate(store: UnifiedPushStore, key: String?): Boolean {
        if (key.isNullOrBlank()) return false
        val recent = store.recentKeys().toMutableList()
        if (recent.contains(key)) return true
        recent.add(key)
        while (recent.size > CAPACITY) recent.removeAt(0)
        store.setRecentKeys(recent)
        return false
    }

    internal fun encode(keys: List<String>): String = JSONArray(keys).toString()

    internal fun decode(raw: String?): List<String> = try {
        val array = JSONArray(raw ?: "[]")
        List(array.length()) { array.getString(it) }
    } catch (_: Exception) {
        emptyList()
    }
}
