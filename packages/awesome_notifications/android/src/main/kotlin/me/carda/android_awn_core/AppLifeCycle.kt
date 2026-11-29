package me.carda.android_awn_core

import android.app.ActivityManager
import android.content.Context

/**
 * The app's lifecycle when a notification event happens (0.12 `LifeCycleManager`):
 *  - no app listening (its main isolate never initialized the plugin, e.g. a push
 *    received with the app killed) -> Terminated,
 *  - a visible app -> Foreground,
 *  - otherwise -> Background.
 */
object AppLifeCycle {
    fun current(context: Context): NotificationLifeCycle {
        if (!AwesomeEventsReceiver.hasListeners()) return NotificationLifeCycle.Terminated
        val am = context.getSystemService(Context.ACTIVITY_SERVICE) as? ActivityManager
            ?: return NotificationLifeCycle.Background
        val myPid = android.os.Process.myPid()
        val process = am.runningAppProcesses?.firstOrNull { it.pid == myPid }
            ?: return NotificationLifeCycle.Background
        return when (process.importance) {
            ActivityManager.RunningAppProcessInfo.IMPORTANCE_FOREGROUND,
            ActivityManager.RunningAppProcessInfo.IMPORTANCE_VISIBLE ->
                NotificationLifeCycle.Foreground
            else -> NotificationLifeCycle.Background
        }
    }
}
