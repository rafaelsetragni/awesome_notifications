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
    /** The started activities: a set, so a repeated onStart counts once. */
    private val started = java.util.Collections.newSetFromMap(java.util.WeakHashMap<Activity, Boolean>())
    /** The lifecycle the activities' events gave (0.12.1 `LifeCycleManager`). */
    @Volatile private var observed: NotificationLifeCycle? = null

    /** Watches the app's activities from the process start. */
    fun watch(application: Application) {
        application.registerActivityLifecycleCallbacks(object : Application.ActivityLifecycleCallbacks {
            override fun onActivityStarted(activity: Activity) {
                // 0.12.1 ON_START: not visible yet.
                if (started.isEmpty() && started.add(activity)) {
                    observed = if (activityShown) NotificationLifeCycle.Background
                    else NotificationLifeCycle.Terminated
                } else started.add(activity)
            }
            override fun onActivityResumed(activity: Activity) {
                activityShown = true
                observed = NotificationLifeCycle.Foreground
            }
            // 0.12.1 ON_PAUSE: still foreground.
            override fun onActivityPaused(activity: Activity) {}
            override fun onActivityStopped(activity: Activity) {
                if (started.remove(activity) && started.isEmpty()) observed = NotificationLifeCycle.Background
            }
            override fun onActivityCreated(activity: Activity, savedInstanceState: Bundle?) {}
            override fun onActivitySaveInstanceState(activity: Activity, outState: Bundle) {}
            override fun onActivityDestroyed(activity: Activity) {}
        })
    }

    /** Test-only: a new process. */
    internal fun resetForTest() {
        activityShown = false
        started.clear()
        observed = null
    }

    /**
     * 0.12.1: the state the activities' events left, so a tap that brings the
     * app back from the background is a background action (it arrives before
     * the activity resumes). Without any activity event yet, the process's
     * importance.
     */
    fun current(context: Context): NotificationLifeCycle {
        if (!activityShown && !AwesomeEventsReceiver.hasListeners()) return NotificationLifeCycle.Terminated
        observed?.let { return it }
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
