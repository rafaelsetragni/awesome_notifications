package me.carda.awesome_notifications_braze

import android.content.Context

/**
 * The bridge's settings, kept for the pushes received while the app is
 * terminated (no Dart to ask): the channel a push uses when it names none.
 */
class BrazeStore(context: Context) {
    private val preferences =
        context.applicationContext.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)

    var defaultChannelKey: String?
        get() = preferences.getString(DEFAULT_CHANNEL_KEY, null)
        set(value) {
            preferences.edit().apply {
                if (value.isNullOrBlank()) remove(DEFAULT_CHANNEL_KEY) else putString(DEFAULT_CHANNEL_KEY, value)
            }.apply()
        }

    companion object {
        const val PREFERENCES = "awesome_notifications_braze"
        const val DEFAULT_CHANNEL_KEY = "defaultChannelKey"
    }
}
