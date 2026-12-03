package me.carda.awesome_notifications_braze

import android.content.Context
import android.os.Looper
import android.util.Log
import me.carda.android_awn_core.AwesomeNotifications
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicReference

/**
 * Shows the model through the core's Flutter-free engine (also with the app
 * terminated) and waits for its answer: Braze calls the factory on a
 * background thread, and reports the push as received only once it's shown.
 */
class CorePoster(
    private val context: Context,
    private val timeoutMillis: Long = TIMEOUT_MILLIS
) : NotificationPoster {

    override fun post(model: Map<String, Any?>): Boolean? {
        val latch = CountDownLatch(1)
        val answer = AtomicReference<Boolean?>(null)
        AwesomeNotifications(context).createNotification(
            model,
            onError = { code, message, _ ->
                Log.w(BrazeDefinitions.TAG, "The core refused a Braze push: $message ($code)")
                answer.set(false)
                latch.countDown()
            }
        ) { created ->
            answer.set(created)
            latch.countDown()
        }
        // The core answers on the main thread: never wait on it.
        if (Looper.myLooper() == Looper.getMainLooper()) return null
        return if (latch.await(timeoutMillis, TimeUnit.MILLISECONDS)) answer.get() else null
    }

    companion object {
        const val TIMEOUT_MILLIS = 20_000L
    }
}
