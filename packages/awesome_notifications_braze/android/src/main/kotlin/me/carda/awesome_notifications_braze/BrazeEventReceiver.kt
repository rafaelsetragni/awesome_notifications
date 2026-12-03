package me.carda.awesome_notifications_braze

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Receives the swipe (and the buttons that don't open the app) of a
 * notification the core built from a Braze push: the core's receiver gets its
 * intent, then Braze gets its own.
 */
class BrazeEventReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        BrazeIntents.deliver(context, intent, fromActivity = false)
    }
}
