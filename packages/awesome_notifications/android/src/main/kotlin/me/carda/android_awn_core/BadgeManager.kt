package me.carda.android_awn_core

import android.content.Context
import android.content.SharedPreferences
import me.leolin.shortcutbadger.ShortcutBadger

/**
 * 0.12.1 `BadgeManager`: the app's badge counter, kept in the app's default
 * preferences under the same key (an app updated from 0.12.1 keeps its count)
 * and applied to the launcher icon where the launcher supports a number.
 */
object BadgeManager {

    private const val BADGE_COUNT = "badgeCount"

    fun get(context: Context): Int = maxOf(preferences(context).getInt(BADGE_COUNT, 0), 0)

    fun set(context: Context, count: Int) {
        preferences(context).edit().putInt(BADGE_COUNT, count).apply()
        ShortcutBadger.applyCount(context, count)
    }

    fun reset(context: Context) = set(context, 0)

    fun increment(context: Context): Int = (get(context) + 1).also { set(context, it) }

    fun decrement(context: Context): Int = maxOf(get(context) - 1, 0).also { set(context, it) }

    /** `PreferenceManager.getDefaultSharedPreferences`, the file 0.12.1 used. */
    private fun preferences(context: Context): SharedPreferences =
        context.getSharedPreferences("${context.packageName}_preferences", Context.MODE_PRIVATE)
}
