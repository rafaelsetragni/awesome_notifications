package me.carda.awesome_notifications_braze

import android.util.Log
import me.carda.android_awn_core.Definitions
import me.carda.android_awn_core.NotificationBuilder

/** Shows a model through the core: true when shown, false when refused, null without an answer in time. */
fun interface NotificationPoster {
    fun post(model: Map<String, Any?>): Boolean?
}

/**
 * Decides what happens with each Braze push the SDK is about to show, kept
 * apart from the Braze factory so it is testable: the core shows it, or Braze
 * keeps showing it (its own layouts, or no channel to show it in).
 */
class BrazePushHandler(
    private val parser: BrazePushParser,
    private val defaultChannelKey: () -> String?,
    private val channelExists: (String) -> Boolean,
    private val firstChannel: () -> String?,
    private val poster: NotificationPoster
) {
    enum class Outcome {
        /** The core showed it. */
        Shown,
        /** Not for the core: Braze shows it as before. */
        ShownByBraze,
        /** The core refused it (no permission, a disabled channel…), or didn't answer. */
        NotShown
    }

    /** [beforePost] gets the id of the notification about to be shown. */
    fun handle(
        raw: Map<String, String>,
        extras: Map<String, String>,
        beforePost: (Int) -> Unit = {}
    ): Outcome {
        if (!parser.isSupported(raw)) return Outcome.ShownByBraze
        val channel = channelOf(raw, extras)
        if (channel == null) {
            log("No channel to show a Braze push in: set a default one with initialize(defaultChannelKey:). Braze showed it.")
            return Outcome.ShownByBraze
        }
        // The push's own keys stay in the notification and in its tap's intent.
        val model = parser.toModel(raw, extras, channel) + (NotificationBuilder.PUSH_EXTRAS to raw)
        @Suppress("UNCHECKED_CAST")
        beforePost((model[BrazeDefinitions.MODEL_CONTENT] as Map<String, Any?>)[Definitions.NOTIFICATION_ID] as Int)
        return when (poster.post(model)) {
            true -> Outcome.Shown
            else -> Outcome.NotShown
        }
    }

    /**
     * The first existing channel among: the awesome `content.channelKey`, the
     * one Braze asked for (`ab_nc`), the app's default, the first one created.
     */
    fun channelOf(raw: Map<String, String>, extras: Map<String, String>): String? =
        sequenceOf(
            { parser.sectionChannel(extras) },
            { parser.requestedChannel(raw) },
            defaultChannelKey,
            firstChannel
        ).mapNotNull { it() }.firstOrNull { it.isNotBlank() && channelExists(it) }

    private fun log(message: String) {
        try {
            Log.w(BrazeDefinitions.TAG, message)
        } catch (_: RuntimeException) {
            // Plain JVM tests: no Log.
        }
    }
}
