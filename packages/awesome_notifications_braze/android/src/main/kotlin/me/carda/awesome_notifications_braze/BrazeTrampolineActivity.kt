package me.carda.awesome_notifications_braze

import android.app.Activity
import android.os.Handler
import android.os.Looper

/**
 * Receives the tap (or an app-opening Braze button) of a notification the core
 * built from a Braze push, invisibly: opens the app as the core's notification
 * does, then tells Braze, as Braze's own `NotificationTrampolineActivity` does.
 */
class BrazeTrampolineActivity : Activity() {
    private var delivered = false

    override fun onResume() {
        super.onResume()
        if (!delivered) {
            delivered = true
            intent?.let { BrazeIntents.deliver(this, it, fromActivity = true) }
        }
        // As Braze's trampoline: finished a moment later, so the starts above
        // count as made by a visible activity.
        Handler(Looper.getMainLooper()).postDelayed({ finish() }, FINISH_DELAY_MILLIS)
    }

    override fun onPause() {
        super.onPause()
        finish()
    }

    companion object {
        const val FINISH_DELAY_MILLIS = 200L
    }
}
