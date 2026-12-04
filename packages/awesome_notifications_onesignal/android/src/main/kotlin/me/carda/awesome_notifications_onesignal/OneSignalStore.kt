package me.carda.awesome_notifications_onesignal

import android.content.Context
import org.json.JSONObject

/**
 * What the package keeps across processes: the default channel Dart gives at
 * `initialize` (a push may arrive with the app closed, before Dart runs), and
 * the last pushes the core showed, so a tap on one can be handed to OneSignal
 * as the push it received.
 */
class OneSignalStore(context: Context) {
    private val preferences =
        context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)

    var defaultChannelKey: String?
        get() = preferences.getString(KEY_DEFAULT_CHANNEL, null)
        set(value) {
            val editor = preferences.edit()
            if (value.isNullOrBlank()) editor.remove(KEY_DEFAULT_CHANNEL)
            else editor.putString(KEY_DEFAULT_CHANNEL, value)
            editor.commit()
        }

    /** Keeps [rawPayload], the push of OneSignal's notification [id] (the last [CAPACITY]). */
    @Synchronized
    fun rememberPush(id: String, rawPayload: String) {
        val pushes = pushes()
        pushes.remove(id)
        pushes.put(id, rawPayload)
        while (pushes.length() > CAPACITY) pushes.remove(pushes.keys().next())
        // Committed now: the tap may come in another process.
        preferences.edit().putString(KEY_PUSHES, pushes.toString()).commit()
    }

    /** The push of OneSignal's notification [id], if the core showed it. */
    @Synchronized
    fun push(id: String): String? = pushes().optString(id).takeIf { it.isNotEmpty() }

    /** Insertion-ordered (Android's JSONObject keeps the order of its keys). */
    private fun pushes(): JSONObject = try {
        JSONObject(preferences.getString(KEY_PUSHES, "{}")!!)
    } catch (_: Exception) {
        JSONObject()
    }

    companion object {
        const val CAPACITY = 50
        private const val PREFERENCES = "awesome_notifications_onesignal"
        private const val KEY_DEFAULT_CHANNEL = "defaultChannelKey"
        private const val KEY_PUSHES = "pushes"
    }
}
