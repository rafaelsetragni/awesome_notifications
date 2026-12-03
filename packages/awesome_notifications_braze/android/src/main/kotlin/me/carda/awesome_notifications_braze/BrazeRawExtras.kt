package me.carda.awesome_notifications_braze

import android.os.Bundle

/**
 * The extras of the Braze pushes the core is building, by notification id:
 * the decorator hands them to Braze when the notification is opened or
 * dismissed, exactly as Braze's own notifications carry them. In memory only
 * (the build follows right after); without them, the payload's copy is used.
 */
object BrazeRawExtras {
    private const val CAPACITY = 32
    private val entries = object : LinkedHashMap<Int, Bundle>() {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<Int, Bundle>?) = size > CAPACITY
    }

    @Synchronized
    fun put(id: Int, extras: Bundle) {
        entries[id] = extras
    }

    @Synchronized
    fun take(id: Int): Bundle? = entries.remove(id)

    @Synchronized
    internal fun clearForTest() = entries.clear()
}
