package me.carda.android_awn_core

import android.app.Activity
import android.app.ActivityManager
import android.app.Application
import android.content.Context
import android.os.Bundle

/**
 * The app's lifecycle when a notification event happens (0.12 `LifeCycleManager`):
 *  - no app in this process (no activity was ever shown and its main isolate never
 *    initialized the plugin, e.g. a push received with the app killed) -> Terminated,
 *  - a visible app -> Foreground,
 *  - otherwise -> Background (also with the activity finished, while the process lives).
 */
object AppLifeCycle {
    @Volatile private var activityShown = false

    /** Watches the app's activities from the process start. */
    fun watch(application: Application) {
        application.registerActivityLifecycleCallbacks(object : Application.ActivityLifecycleCallbacks {
            override fun onActivityResumed(activity: Activity) { activityShown = true }
            override fun onActivityCreated(activity: Activity, savedInstanceState: Bundle?) {}
            override fun onActivityStarted(activity: Activity) {}
            override fun onActivityPaused(activity: Activity) {}
            override fun onActivityStopped(activity: Activity) {}
            override fun onActivitySaveInstanceState(activity: Activity, outState: Bundle) {}
            override fun onActivityDestroyed(activity: Activity) {}
        })
    }

    /** Test-only: a new process. */
    internal fun resetForTest() { activityShown = false }

    fun current(context: Context): NotificationLifeCycle {
        if (!activityShown && !AwesomeEventsReceiver.hasListeners()) return NotificationLifeCycle.Terminated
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
