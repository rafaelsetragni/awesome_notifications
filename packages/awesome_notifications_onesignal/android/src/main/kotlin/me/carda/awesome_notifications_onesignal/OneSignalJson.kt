package me.carda.awesome_notifications_onesignal

import org.json.JSONArray
import org.json.JSONObject

/**
 * Tolerant JSON for the push: a section may be a JSON object, or a JSON
 * string of one. Anything else is null, so a bad section is skipped instead of
 * dropping the whole push.
 */
object OneSignalJson {

    fun objectOf(raw: Any?): Map<String, Any?>? = when (raw) {
        is JSONObject -> unwrapObject(raw)
        is Map<*, *> -> raw.entries.associate { (k, v) -> k.toString() to unwrap(v) }
        is String -> parse(raw) as? Map<String, Any?>
        else -> null
    }

    fun listOf(raw: Any?): List<Any?>? = when (raw) {
        is JSONArray -> unwrapArray(raw)
        is List<*> -> raw.map { unwrap(it) }
        is String -> parse(raw) as? List<Any?>
        else -> null
    }

    private fun parse(text: String): Any? {
        val trimmed = text.trim()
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

    /** A value as text, for the core's string payload. */
    fun text(value: Any?): String? = when (value) {
        null, JSONObject.NULL -> null
        is String -> value
        is Map<*, *> -> JSONObject(value).toString()
        is List<*> -> JSONArray(value).toString()
        else -> value.toString()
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
