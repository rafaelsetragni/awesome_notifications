package me.carda.awesome_notifications_braze

import android.content.Context
import me.carda.android_awn_core.BuildOutcome
import me.carda.android_awn_core.Definitions
import me.carda.android_awn_core.NotificationBuilder

/**
 * The core's builder decorator for the notifications built from Braze pushes:
 * once the core built one, its tap, swipe and Braze buttons also reach Braze
 * (see [BrazeIntents]). Every other notification is left as built.
 */
class BrazeTapDecorator(inner: NotificationBuilder) : NotificationBuilder(inner) {

    override fun build(context: Context, model: Map<String, Any?>): BuildOutcome {
        val outcome = next(context, model)
        if (outcome !is BuildOutcome.Post) return outcome
        val payload = contentMap(outcome.model)[Definitions.NOTIFICATION_PAYLOAD] as? Map<*, *>
            ?: return outcome
        if (payload[BrazeDefinitions.BRAZE] != "true") return outcome
        @Suppress("UNCHECKED_CAST")
        val braze = BrazeRawExtras.take(outcome.id)
            ?: BrazeIntents.extrasFrom(payload as Map<String, Any?>)
        BrazeIntents.wrap(context, outcome.id, outcome.model, outcome.notification, braze)
        return outcome
    }

    companion object {
        /** Outermost: it sees the notification every other decorator built. */
        const val PRIORITY = 10_000
    }
}
