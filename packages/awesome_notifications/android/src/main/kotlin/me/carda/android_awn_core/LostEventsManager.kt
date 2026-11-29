package me.carda.android_awn_core

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject

/**
 * The events emitted while no app was listening (0.12 `LostEventsManager`): a
 * push or a schedule displayed with the app killed, or a notification
 * dismissed then. They are kept, in order, until the app sets its listeners,
 * and then delivered to them.
 */
object LostEventsManager {

    private const val PREFERENCES = "awesome_notifications_lost_events"
    private const val KEY_EVENTS = "events"
    private const val EVENT = "event"
    private const val CONTENT = "content"

    private val RECOVERABLE = setOf(
        Definitions.EVENT_NOTIFICATION_CREATED,
        Definitions.EVENT_NOTIFICATION_DISPLAYED,
        Definitions.EVENT_NOTIFICATION_DISMISSED
    )

    /** The four events an app listens to: kept until its listeners are set. */
    private val LISTENED = RECOVERABLE + Definitions.EVENT_DEFAULT_ACTION

    /** The most kept, so an app that never sets listeners doesn't grow them. */
    private const val LIMIT = 100

    fun isRecoverable(eventType: String): Boolean = eventType in RECOVERABLE

    /** Whether [eventType] is one of the four events an app's listeners receive. */
    fun isListened(eventType: String): Boolean = eventType in LISTENED

    private fun preferences(context: Context) =
        context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)

    /** Keeps [content] of [eventType] for the next time the app listens. */
    @Synchronized
    fun save(context: Context, eventType: String, content: Map<String, Any?>) {
        val events = read(context)
        events.put(JSONObject().apply {
            put(EVENT, eventType)
            put(CONTENT, JSONObject(JsonUtils.getInstance().toJson(content)))
        })
        while (events.length() > LIMIT) events.remove(0)
        preferences(context).edit().putString(KEY_EVENTS, events.toString()).apply()
    }

    /** Forgets the kept events [matches] returns true for. */
    @Synchronized
    fun remove(context: Context, matches: (String, Map<String, Any?>) -> Boolean) {
        val events = read(context)
        val kept = JSONArray()
        for (i in 0 until events.length()) {
            val entry = events.optJSONObject(i) ?: continue
            val type = entry.optString(EVENT)
            val content = entry.optJSONObject(CONTENT)?.let {
                JsonUtils.getInstance().fromJson(it.toString())
            } ?: continue
            if (!matches(type, content)) kept.put(entry)
        }
        preferences(context).edit().putString(KEY_EVENTS, kept.toString()).apply()
    }

    /** The kept events, oldest first, removing them. */
    @Synchronized
    fun takeAll(context: Context): List<Pair<String, Map<String, Any?>>> {
        val events = read(context)
        preferences(context).edit().remove(KEY_EVENTS).apply()
        val out = mutableListOf<Pair<String, Map<String, Any?>>>()
        for (i in 0 until events.length()) {
            val entry = events.optJSONObject(i) ?: continue
            val type = entry.optString(EVENT).takeIf { it.isNotEmpty() } ?: continue
            val content = entry.optJSONObject(CONTENT) ?: continue
            out.add(type to JsonUtils.getInstance().fromJson(content.toString()))
        }
        return out
    }

    private fun read(context: Context): JSONArray =
        try {
            JSONArray(preferences(context).getString(KEY_EVENTS, null) ?: "[]")
        } catch (_: Exception) {
            JSONArray()
        }
}
