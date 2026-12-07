package me.carda.awesome_notifications_braze

import me.carda.android_awn_core.ActionType
import me.carda.android_awn_core.Definitions
import me.carda.android_awn_core.NotificationLayout
import me.carda.android_awn_core.NotificationPrivacy
import me.carda.awesome_notifications_braze.BrazeDefinitions as Braze

/**
 * Turns a Braze push (the FCM data the Braze SDK received, and the campaign's
 * key-value pairs) into the notification model of the core:
 * `{content, actionButtons?, schedule?, localizations?, …}`.
 *
 * The Braze fields are mapped first (title, body, image, buttons…); awesome
 * sections in the key-value pairs (`content`, `actionButtons`, … as JSON
 * strings, or dot-flattened keys such as `content.title`) take priority, as in
 * an FCM push. Kept free of Braze and Android types, so it is testable on the
 * plain JVM.
 */
class BrazePushParser {

    /**
     * Whether the core can show [raw]: a Braze push that isn't one of Braze's
     * own layouts (push stories, conversational pushes), which Braze keeps
     * showing itself.
     */
    fun isSupported(raw: Map<String, String>): Boolean =
        raw[Braze.BRAZE].equals("true", ignoreCase = true) &&
            !raw.containsKey(Braze.PUSH_STORY) &&
            !raw.containsKey(Braze.CONVERSATIONAL)

    /** The channel Braze asked for (`ab_nc`), unless it's Braze's default one. */
    fun requestedChannel(raw: Map<String, String>): String? =
        raw[Braze.CHANNEL_ID]?.takeIf { it.isNotBlank() && it != Braze.DEFAULT_CHANNEL_ID }

    /** The channel the awesome sections of [extras] name, if any. */
    fun sectionChannel(extras: Map<String, String>): String? =
        (sections(extras)[Braze.MODEL_CONTENT] as? Map<*, *>)
            ?.get(Definitions.NOTIFICATION_CHANNEL_KEY) as? String

    /** As the Braze SDK: the push's `n`, else a hash of its title and body. */
    fun notificationId(raw: Map<String, String>): Int =
        raw[Braze.CUSTOM_NOTIFICATION_ID]?.trim()?.toIntOrNull()
            ?: (((raw[Braze.TITLE] ?: "") + (raw[Braze.BODY] ?: "")).hashCode() and Int.MAX_VALUE)

    fun toModel(
        raw: Map<String, String>,
        extras: Map<String, String>,
        channelKey: String?
    ): Map<String, Any?> {
        val id = notificationId(raw)
        val model = mutableMapOf<String, Any?>(
            Braze.MODEL_CONTENT to content(id, raw, extras, channelKey)
        )
        buttons(raw).takeIf { it.isNotEmpty() }?.let { model[Braze.MODEL_BUTTONS] = it }

        val sections = sections(extras)
        val androidOverrides = sections.remove(Braze.MODEL_ANDROID) as? Map<*, *>
        sections.remove(Braze.MODEL_IOS)
        var merged = deepMerge(model, sections)
        @Suppress("UNCHECKED_CAST")
        androidOverrides?.let { merged = deepMerge(merged, it as Map<String, Any?>) }

        // An id in the sections may come as text: the core needs a number.
        @Suppress("UNCHECKED_CAST")
        val content = merged[Braze.MODEL_CONTENT] as MutableMap<String, Any?>
        content[Definitions.NOTIFICATION_ID] = when (val value = content[Definitions.NOTIFICATION_ID]) {
            is Number -> value.toInt()
            is String -> value.trim().toIntOrNull() ?: id
            else -> id
        }
        return merged
    }

    // MARK: - Content

    private fun content(
        id: Int,
        raw: Map<String, String>,
        extras: Map<String, String>,
        channelKey: String?
    ): MutableMap<String, Any?> {
        val content = mutableMapOf<String, Any?>(Definitions.NOTIFICATION_ID to id)
        channelKey?.let { content[Definitions.NOTIFICATION_CHANNEL_KEY] = it }
        raw[Braze.TITLE]?.takeIf { it.isNotBlank() }?.let { content[Definitions.NOTIFICATION_TITLE] = it }
        raw[Braze.BODY]?.takeIf { it.isNotBlank() }?.let { content[Definitions.NOTIFICATION_BODY] = it }
        raw[Braze.SUMMARY]?.takeIf { it.isNotBlank() }?.let { content[Definitions.NOTIFICATION_SUMMARY] = it }
        raw[Braze.LARGE_ICON]?.takeIf { it.isNotBlank() }?.let { content[Definitions.NOTIFICATION_LARGE_ICON] = it }
        raw[Braze.ACCENT_COLOR]?.trim()?.toLongOrNull()?.let { content[Definitions.NOTIFICATION_COLOR] = it.toInt() }
        raw[Braze.BADGE]?.trim()?.toIntOrNull()?.let { content[Definitions.NOTIFICATION_BADGE] = it }
        raw[Braze.DURATION_MILLIS]?.trim()?.toLongOrNull()?.let { millis ->
            val seconds = (millis / 1000).toInt()
            if (seconds >= 1) content[Definitions.NOTIFICATION_TIMEOUT_AFTER] = seconds
        }
        privacy(raw[Braze.VISIBILITY])?.let { content[Definitions.NOTIFICATION_PRIVACY] = it.name }

        val image = raw[Braze.IMAGE]?.takeIf { it.isNotBlank() }
            ?: extras[Braze.IMAGE_IN_EXTRAS]?.takeIf { it.isNotBlank() }
        if (image != null) {
            content[Definitions.NOTIFICATION_BIG_PICTURE] = image
            content[Definitions.NOTIFICATION_LAYOUT] = NotificationLayout.BigPicture.name
        } else {
            // Braze expands its text by default.
            content[Definitions.NOTIFICATION_LAYOUT] = NotificationLayout.BigText.name
        }
        content[Definitions.NOTIFICATION_PAYLOAD] = payload(raw, extras)
        return content
    }

    /** Braze's `ab_vs`: -1 secret, 0 private, 1 public. */
    private fun privacy(value: String?): NotificationPrivacy? = when (value?.trim()) {
        "-1" -> NotificationPrivacy.Secret
        "0" -> NotificationPrivacy.Private
        "1" -> NotificationPrivacy.Public
        else -> null
    }

    /**
     * The campaign's key-value pairs (without the awesome sections), the Braze
     * marker, and what reporting the push to Braze needs: the campaign, the
     * deep link and the buttons.
     */
    private fun payload(raw: Map<String, String>, extras: Map<String, String>): Map<String, String?> {
        val payload = LinkedHashMap<String, String?>()
        for ((key, value) in extras) {
            if (!isSectionKey(key) && key != Braze.IMAGE_IN_EXTRAS) payload[key] = value
        }
        payload[Braze.BRAZE] = "true"
        for ((key, value) in raw) {
            if (key == Braze.CAMPAIGN_ID || key == Braze.DEEP_LINK || key == Braze.USE_WEBVIEW ||
                isButtonKey(key)
            ) payload[key] = value
        }
        return payload
    }

    // MARK: - Buttons

    /**
     * Braze's buttons (`ab_a0_t`…): the key is the button's Braze id (as
     * reported back to Braze), a "close" button (`ab_none`) dismisses the
     * notification without opening the app.
     */
    private fun buttons(raw: Map<String, String>): List<Map<String, Any?>> {
        val buttons = mutableListOf<Map<String, Any?>>()
        for (index in 0 until Braze.MAX_BUTTONS) {
            val label = raw[buttonField(index, Braze.BUTTON_TEXT)]?.takeIf { it.isNotBlank() } ?: continue
            val type = raw[buttonField(index, Braze.BUTTON_TYPE)]
            val silent = type == Braze.BUTTON_TYPE_NONE
            buttons.add(
                mapOf(
                    Definitions.NOTIFICATION_BUTTON_KEY to buttonKey(raw, index),
                    Definitions.NOTIFICATION_BUTTON_LABEL to label,
                    Definitions.NOTIFICATION_ACTION_TYPE to
                        (if (silent) ActionType.SilentAction else ActionType.Default).name,
                    Definitions.NOTIFICATION_AUTO_DISMISSIBLE to true
                )
            )
        }
        return buttons
    }

    private fun isButtonKey(key: String): Boolean =
        key.startsWith(Braze.BUTTON_PREFIX) && key.length > Braze.BUTTON_PREFIX.length &&
            key[Braze.BUTTON_PREFIX.length].isDigit()

    // MARK: - Awesome sections

    private fun isSectionKey(key: String): Boolean = key.substringBefore('.') in Braze.SECTIONS

    /** The awesome sections: whole (JSON strings), or dot-flattened. */
    private fun sections(extras: Map<String, String>): MutableMap<String, Any?> {
        val sectionKeys = extras.filterKeys { isSectionKey(it) }
        if (sectionKeys.isEmpty()) return mutableMapOf()
        val structured = Braze.SECTIONS.any { extras.containsKey(it) }
        if (!structured) return JsonFlattener.decode(sectionKeys)
        val out = mutableMapOf<String, Any?>()
        for (section in Braze.SECTIONS) {
            val raw = extras[section] ?: continue
            val value: Any? = if (section == Braze.MODEL_BUTTONS) BrazeJson.parseListOrNull(raw)
            else BrazeJson.parseObjectOrNull(raw)
            if (value != null) out[section] = value
        }
        return out
    }

    companion object {
        fun buttonField(index: Int, suffix: String): String = "${Braze.BUTTON_PREFIX}$index$suffix"

        /** The core's key of the Braze button at [index]: its Braze id, else a made-up one. */
        fun buttonKey(fields: Map<String, String?>, index: Int): String =
            fields[buttonField(index, Braze.BUTTON_ID)]?.takeIf { it.isNotBlank() }
                ?: "${Braze.BUTTON_KEY_PREFIX}$index"

        /** Recursive map merge; values from [override] win, nested maps are merged. */
        @Suppress("UNCHECKED_CAST")
        fun deepMerge(base: Map<String, Any?>, override: Map<String, Any?>): MutableMap<String, Any?> {
            val result = LinkedHashMap(base)
            for ((key, value) in override) {
                val existing = result[key]
                result[key] = if (existing is Map<*, *> && value is Map<*, *>) {
                    deepMerge(existing as Map<String, Any?>, value as Map<String, Any?>)
                } else {
                    value
                }
            }
            return result
        }
    }
}
