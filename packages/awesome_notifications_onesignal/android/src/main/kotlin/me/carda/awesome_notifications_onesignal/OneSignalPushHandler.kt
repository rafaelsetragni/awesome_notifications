package me.carda.awesome_notifications_onesignal

import android.util.Log
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executor
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean
import me.carda.android_awn_core.Definitions
import me.carda.android_awn_core.NotificationBuilder
import me.carda.android_awn_core.NotificationLifeCycle

/** A push the OneSignal SDK received: what the handler reads and decides. */
interface ReceivedPush {
    /** The push as the SDK has it (`INotification.rawPayload`). */
    val rawPayload: String

    /** The SDK is showing again a notification it already displayed. */
    val restoring: Boolean

    /** Stops the SDK from showing the push ([discard]: for good). */
    fun preventDefault(discard: Boolean)

    /**
     * Asks the SDK's foreground listeners (`addForegroundLifecycleListener`,
     * onesignal_flutter's `addForegroundWillDisplayListener`) whether to show
     * the push, as the SDK does for a push received in foreground: true to
     * show. Blocking, up to [timeoutMs].
     */
    fun willDisplay(timeoutMs: Long): Boolean
}

/**
 * What happens with each OneSignal push, kept apart from the SDK so it is
 * testable: the push is built by the core ([create]) and the SDK is told not to
 * show it.
 *
 * - App in background or closed: the core's answer is awaited; when the core
 *   can't show it (no channel, a bad payload), the SDK shows it as usual, so no
 *   push is lost.
 * - App in foreground: the SDK's foreground listeners decide first (they may
 *   hide it, or show it later), as for the SDK's own notifications; then the
 *   core shows it.
 *
 * The push is kept ([OneSignalStore]) for [OneSignalClickForwarder], which
 * hands its taps to the SDK.
 */
class OneSignalPushHandler(
    private val store: OneSignalStore,
    private val parser: OneSignalPushParser,
    private val lifeCycle: () -> NotificationLifeCycle,
    private val create: (Map<String, Any?>, (Boolean) -> Unit) -> Unit,
    /** False on the main thread, where the core's answer can't be awaited. */
    private val canWait: () -> Boolean,
    private val background: Executor = foregroundWork,
    private val timeoutMs: Long = TIMEOUT_MS
) {

    /** True when the core took the push (the SDK won't show it). */
    fun handle(push: ReceivedPush): Boolean {
        // Only a notification the SDK displayed itself (a fallback) is
        // restored: the core's ones were discarded. Left to the SDK.
        if (push.restoring) return false
        val state = lifeCycle()
        val parsed = parser.parse(push.rawPayload, store.defaultChannelKey, state)
            ?: return false // Nothing to show: the SDK decides (it shows no empty push).
        // The push's own keys stay in the notification and in its tap's intent.
        val model = parsed + (NotificationBuilder.PUSH_EXTRAS to pushExtras(push.rawPayload))

        // Kept for the tap: OneSignal then receives it as its own push's.
        oneSignalIdOf(model)?.let { store.rememberPush(it, push.rawPayload) }

        if (state == NotificationLifeCycle.Foreground) {
            // The SDK gives its extension 30 seconds, and its foreground
            // listeners 30 more: they run after this returns, on our thread
            // (the app is open, its process alive).
            push.preventDefault(true)
            background.execute {
                if (push.willDisplay(WILL_DISPLAY_TIMEOUT_MS)) {
                    create(model) { created -> if (!created) log(NOT_SHOWN) }
                }
            }
            return true
        }

        if (!canWait()) {
            create(model) { created -> if (!created) log(NOT_SHOWN) }
            push.preventDefault(true)
            return true
        }
        val done = CountDownLatch(1)
        val created = AtomicBoolean(false)
        create(model) {
            created.set(it)
            done.countDown()
        }
        // The images take the most of it.
        val answered = done.await(timeoutMs, TimeUnit.MILLISECONDS)
        // No answer yet: the core may still show it, so the SDK must not.
        if (created.get() || !answered) {
            push.preventDefault(true)
            return true
        }
        log("$NOT_SHOWN OneSignal shows it instead.")
        return false
    }

    @Suppress("UNCHECKED_CAST")
    private fun oneSignalIdOf(model: Map<String, Any?>): String? =
        ((model[OneSignalDefinitions.MODEL_CONTENT] as? Map<String, Any?>)
            ?.get(Definitions.NOTIFICATION_PAYLOAD) as? Map<String, Any?>)
            ?.get(OneSignalDefinitions.PAYLOAD_ID) as? String

    private fun log(message: String) {
        try {
            Log.w(OneSignalDefinitions.TAG, message)
        } catch (_: RuntimeException) {
            // Plain JVM tests: no Log.
        }
    }

    companion object {
        /** The keys of OneSignal's raw payload, as text (objects as JSON). */
        fun pushExtras(rawPayload: String): Map<String, String> {
            val push = OneSignalJson.objectOf(rawPayload) ?: return emptyMap()
            val extras = LinkedHashMap<String, String>()
            for ((key, value) in push) OneSignalJson.text(value)?.let { extras[key] = it }
            return extras
        }

        const val TIMEOUT_MS = 25_000L
        /** The SDK's own wait for its foreground listeners. */
        const val WILL_DISPLAY_TIMEOUT_MS = 30_000L
        private const val NOT_SHOWN = "The core couldn't show a OneSignal push (see its log)."
        private val foregroundWork: Executor = Executors.newSingleThreadExecutor()
    }
}
