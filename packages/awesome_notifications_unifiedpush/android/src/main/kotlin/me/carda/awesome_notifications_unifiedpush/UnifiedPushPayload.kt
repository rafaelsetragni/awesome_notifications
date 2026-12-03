package me.carda.awesome_notifications_unifiedpush

import org.json.JSONArray
import org.json.JSONObject

/**
 * A decrypted push, read with the rules of the family's push packages (the
 * same as the Linux side of this package): a JSON object with a `content`
 * section, and no `isSilentData` flag, is a notification for the core; anything
 * else is the app's own data.
 */
class UnifiedPushPayload private constructor(
    val text: String,
    val json: Map<String, Any?>?
) {
    /** A notification to show (vs. data for the app). */
    val isNotification: Boolean
        get() {
            val json = json ?: return false
            if (!json.containsKey(CONTENT)) return false
            val silent = json[SILENT_DATA]
            return silent != true && silent != "true"
        }

    /** The payload's `idempotencyKey` (the distributors give no message id). */
    val idempotencyKey: String?
        get() = (json?.get(UnifiedPushIdempotency.PAYLOAD_KEY) as? String)
            ?.takeIf { it.isNotBlank() }

    /**
     * The notification for the core: each top-level section given as a JSON
     * string (as FCM data needs) becomes its object or list, as the core's
     * `createNotificationFromJsonData` does on the other platforms.
     */
    fun toNotificationModel(): Map<String, Any?> {
        val model = LinkedHashMap<String, Any?>()
        for ((key, value) in json ?: emptyMap()) {
            model[key] = (value as? String)?.let(::parseSection) ?: value
        }
        return model
    }

    companion object {
        const val CONTENT = "content"
        const val SILENT_DATA = "isSilentData"

        fun parse(bytes: ByteArray): UnifiedPushPayload {
            val text = String(bytes, Charsets.UTF_8)
            val json = try {
                val trimmed = text.trim()
                if (trimmed.startsWith("{")) unwrapObject(JSONObject(trimmed)) else null
            } catch (_: Exception) {
                null
            }
            return UnifiedPushPayload(text, json)
        }

        private fun parseSection(raw: String): Any? {
            val trimmed = raw.trim()
            return try {
                when {
                    trimmed.startsWith("{") -> unwrapObject(JSONObject(trimmed))
                    trimmed.startsWith("[") -> unwrapArray(JSONArray(trimmed))
                    else -> null
                }
            } catch (_: Exception) {
                null
            }
        }

        private fun unwrapObject(obj: JSONObject): Map<String, Any?> {
            val map = LinkedHashMap<String, Any?>()
            for (key in obj.keys()) map[key] = unwrap(obj.get(key))
            return map
        }

        private fun unwrapArray(array: JSONArray): List<Any?> =
            (0 until array.length()).map { unwrap(array.get(it)) }

        private fun unwrap(value: Any?): Any? = when (value) {
            is JSONObject -> unwrapObject(value)
            is JSONArray -> unwrapArray(value)
            JSONObject.NULL -> null
            else -> value
        }
    }
}
