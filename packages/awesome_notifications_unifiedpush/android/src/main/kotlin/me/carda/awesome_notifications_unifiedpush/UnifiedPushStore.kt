package me.carda.awesome_notifications_unifiedpush

import android.content.Context
import android.util.Base64
import org.json.JSONArray
import org.json.JSONObject

/**
 * What this package keeps between runs (the process may start only for a
 * push): the endpoint with its keys, the registration's options, the last
 * idempotency keys, and the events that arrived while Dart wasn't listening.
 * Every write is committed now: the next event may run in a new process.
 */
class UnifiedPushStore(context: Context) {

    private val prefs = context.applicationContext
        .getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)

    // MARK: - Endpoint

    fun saveEndpoint(url: String, p256dh: String, auth: String) {
        prefs.edit()
            .putString(ENDPOINT, url)
            .putString(P256DH, p256dh)
            .putString(AUTH, auth)
            .commit()
    }

    fun clearEndpoint() {
        prefs.edit().remove(ENDPOINT).remove(P256DH).remove(AUTH).commit()
    }

    /** The state Dart reads: the endpoint and its keys, when there is one. */
    fun endpointState(): Map<String, Any?> {
        val url = prefs.getString(ENDPOINT, null) ?: return emptyMap()
        return mapOf(
            ENDPOINT to url,
            P256DH to prefs.getString(P256DH, null),
            AUTH to prefs.getString(AUTH, null)
        )
    }

    // MARK: - Registration options

    fun saveOptions(vapid: String?, description: String?) {
        prefs.edit().putString(VAPID, vapid).putString(DESCRIPTION, description).commit()
    }

    val vapid: String? get() = prefs.getString(VAPID, null)
    val description: String? get() = prefs.getString(DESCRIPTION, null)

    // MARK: - Idempotency

    fun recentKeys(): List<String> = UnifiedPushIdempotency.decode(prefs.getString(RECENT_KEYS, null))

    fun setRecentKeys(keys: List<String>) {
        prefs.edit().putString(RECENT_KEYS, UnifiedPushIdempotency.encode(keys)).commit()
    }

    // MARK: - Events for Dart

    /** Keeps an event for the next time Dart listens (the oldest go first). */
    @Synchronized
    fun enqueue(event: PendingEvent) {
        val array = pendingArray()
        array.put(event.toJson())
        while (array.length() > MAX_PENDING) array.remove(0)
        prefs.edit().putString(PENDING, array.toString()).commit()
    }

    /** The events kept, removed from the store. */
    @Synchronized
    fun drain(): List<PendingEvent> {
        val array = pendingArray()
        prefs.edit().remove(PENDING).commit()
        return (0 until array.length()).mapNotNull {
            PendingEvent.fromJson(array.optJSONObject(it))
        }
    }

    private fun pendingArray(): JSONArray = try {
        JSONArray(prefs.getString(PENDING, "[]"))
    } catch (_: Exception) {
        JSONArray()
    }

    /** An event Dart didn't receive yet. */
    sealed class PendingEvent {
        class Data(val bytes: ByteArray) : PendingEvent()
        object Unregistered : PendingEvent()

        fun toJson(): JSONObject = when (this) {
            is Data -> JSONObject()
                .put(TYPE, TYPE_DATA)
                .put(BYTES, Base64.encodeToString(bytes, Base64.NO_WRAP))
            Unregistered -> JSONObject().put(TYPE, TYPE_UNREGISTERED)
        }

        companion object {
            private const val TYPE = "type"
            private const val BYTES = "bytes"
            private const val TYPE_DATA = "data"
            private const val TYPE_UNREGISTERED = "unregistered"

            fun fromJson(json: JSONObject?): PendingEvent? = when (json?.optString(TYPE)) {
                TYPE_DATA -> try {
                    Base64.decode(json.getString(BYTES), Base64.NO_WRAP)
                        .takeIf { it.isNotEmpty() }?.let(::Data)
                } catch (_: Exception) {
                    null
                }
                TYPE_UNREGISTERED -> Unregistered
                else -> null
            }
        }
    }

    companion object {
        const val PREFERENCES = "awesome_notifications_unifiedpush"
        const val ENDPOINT = "endpoint"
        const val P256DH = "p256dh"
        const val AUTH = "auth"
        private const val VAPID = "vapid"
        private const val DESCRIPTION = "description"
        private const val RECENT_KEYS = "recentKeys"
        private const val PENDING = "pending"

        /** The most events kept for Dart (the oldest are dropped). */
        const val MAX_PENDING = 100
    }
}
