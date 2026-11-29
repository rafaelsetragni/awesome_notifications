package me.carda.android_awn_core

import android.content.Context

/**
 * Static broadcaster the engine (and the dismiss BroadcastReceiver, which lives
 * outside the plugin instance) use to deliver lifecycle events to subscribers
 * (the Flutter plugin). Mirrors the original AndroidAwnCore `AwesomeEventsReceiver`.
 */
object AwesomeEventsReceiver {
    private val listeners = mutableListOf<AwesomeEventListener>()

    fun subscribe(listener: AwesomeEventListener) {
        synchronized(listeners) { if (!listeners.contains(listener)) listeners.add(listener) }
    }

    fun unsubscribe(listener: AwesomeEventListener) {
        synchronized(listeners) { listeners.remove(listener) }
    }

    /** Whether an app is listening (its main isolate initialized the plugin). */
    fun hasListeners(): Boolean = synchronized(listeners) { listeners.isNotEmpty() }

    /**
     * Delivers the event to the listeners. With none (the app is killed or not
     * listening yet), a created / displayed / dismissed event is kept by
     * [LostEventsManager] when [context] is given, as 0.12 did.
     */
    fun notifyAwesomeEvent(
        eventType: String,
        content: Map<String, Any?>,
        context: Context? = null
    ) {
        val current = synchronized(listeners) { ArrayList(listeners) }
        if (current.isEmpty()) {
            if (context != null && LostEventsManager.isRecoverable(eventType)) {
                LostEventsManager.save(context, eventType, content)
            }
            return
        }
        for (listener in current) {
            listener.onNewAwesomeEvent(eventType, content)
        }
    }

    /** Delivers the events kept while nobody listened (0.12 lost events). */
    fun recoverLostEvents(context: Context) {
        for ((eventType, content) in LostEventsManager.takeAll(context)) {
            notifyAwesomeEvent(eventType, content)
        }
    }
}
