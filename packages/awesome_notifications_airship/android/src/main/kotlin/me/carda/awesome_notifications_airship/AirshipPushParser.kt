package me.carda.awesome_notifications_airship

import me.carda.awesome_notifications_airship.AirshipDefinitions as Defs

/**
 * Turns the data of an Airship push (the FCM data map the Airship SDK reads,
 * see `com.urbanairship.push.PushMessage`) into the core's notification model:
 * `{content: {...}, actionButtons?, schedule?, localizations?, ...}`.
 *
 * Airship's own keys are mapped first (alert, title, summary, style, icon,
 * color, sound, visibility, category, channel, interactive buttons); the
 * awesome sections the push may also carry (`content`, `actionButtons`, … as
 * JSON strings or dot-flattened keys, as in the FCM package) take priority.
 * Free of Android and Airship types, so it runs on the plain JVM.
 */
class AirshipPushParser {

    /** A button of the push's Airship action group, as the SDK registered it. */
    data class Button(
        val id: String,
        val label: String,
        val foreground: Boolean,
        val requiresInput: Boolean
    )

    /** True when the push comes from Airship (as `PushMessage.isAirshipPush`). */
    fun isAirshipPush(data: Map<String, String>): Boolean =
        data.containsKey(Defs.SEND_ID) || data.containsKey(Defs.CANONICAL_ID) ||
            data.containsKey(Defs.METADATA)

    /** True when there is something to show: an alert, or an awesome `content`. */
    fun isDisplayable(data: Map<String, String>): Boolean =
        !data[Defs.ALERT].isNullOrEmpty() || data.containsKey(Defs.MODEL_CONTENT) ||
            data.keys.any { it.startsWith(Defs.MODEL_CONTENT + ".") }

    /** The push's idempotency key: your server's, else Airship's send id. */
    fun idempotencyKey(data: Map<String, String>): String? =
        data[Defs.IDEMPOTENCY_KEY]?.takeIf { it.isNotBlank() }
            ?: data[Defs.SEND_ID]?.takeIf { it.isNotBlank() }

    /**
     * The notification id: a tagged push replaces the one with its tag (as
     * Airship does); any other gets [fallback].
     */
    fun notificationId(data: Map<String, String>, fallback: Int): Int =
        data[Defs.NOTIFICATION_TAG]?.takeIf { it.isNotEmpty() }
            ?.let { it.hashCode() and 0x7fffffff } ?: fallback

    /**
     * The core's model of the push. [channelKey] is the core channel to show
     * it in, [buttons] the push's Airship action group (null: none).
     */
    @Suppress("UNCHECKED_CAST")
    fun buildModel(
        data: Map<String, String>,
        notificationId: Int,
        channelKey: String?,
        buttons: List<Button>?,
        createdDate: String,
        lifeCycle: String
    ): Map<String, Any?> {
        val content = airshipContent(data, notificationId, channelKey)
        var model: MutableMap<String, Any?> = mutableMapOf(Defs.MODEL_CONTENT to content)
        if (!buttons.isNullOrEmpty()) model[Defs.MODEL_BUTTONS] = buttons.map(::buttonModel)

        // The awesome sections: structured JSON strings, or dot-flattened keys.
        val sections: Map<String, Any?> = if (data.containsKey(Defs.MODEL_CONTENT)) {
            structuredSections(data)
        } else {
            JsonFlattener.decode(data.filterKeys { isAwesomeKey(it) })
        }
        model = deepMerge(model, sections.filterKeys { it != Defs.MODEL_ANDROID && it != Defs.MODEL_IOS })
        (sections[Defs.MODEL_ANDROID] as? Map<String, Any?>)?.let { model = deepMerge(model, it) }

        val merged = (model[Defs.MODEL_CONTENT] as? Map<String, Any?>)?.toMutableMap() ?: mutableMapOf()
        merged[ID] = idOf(merged[ID]) ?: notificationId
        if (merged[CREATED_DATE] == null) {
            merged[CREATED_DATE] = createdDate
            // The core has no Airship source: as on iOS, where the pushes
            // come through APNs, not Firebase.
            merged[CREATED_SOURCE] = SOURCE_LOCAL
            merged[CREATED_LIFECYCLE] = lifeCycle
        }
        model[Defs.MODEL_CONTENT] = merged
        return model
    }

    // MARK: - Airship's keys

    private fun airshipContent(
        data: Map<String, String>,
        notificationId: Int,
        channelKey: String?
    ): MutableMap<String, Any?> {
        val content = mutableMapOf<String, Any?>(ID to notificationId)
        channelKey?.let { content[CHANNEL_KEY] = it }
        data[Defs.TITLE]?.takeIf { it.isNotEmpty() }?.let { content[TITLE] = it }
        data[Defs.ALERT]?.takeIf { it.isNotEmpty() }?.let { content[BODY] = it }
        data[Defs.SUMMARY]?.takeIf { it.isNotEmpty() }?.let { content[SUMMARY] = it }
        applyStyle(data[Defs.STYLE], content)
        data[Defs.ICON]?.takeIf { it.isNotEmpty() }?.let { content[ICON] = "resource://drawable/$it" }
        parseColor(data[Defs.ICON_COLOR])?.let { content[COLOR] = it }
        data[Defs.SOUND]?.takeIf { it.isNotEmpty() && it != DEFAULT_SOUND }
            ?.let { content[CUSTOM_SOUND] = "resource://raw/$it" }
        privacyOf(data[Defs.VISIBILITY])?.let { content[PRIVACY] = it }
        CATEGORIES[data[Defs.CATEGORY]]?.let { content[CATEGORY] = it }
        content[AUTO_DISMISSIBLE] = true

        // Every key of the push travels in the payload: Airship's (send id,
        // metadata, actions) report the user's response back to Airship.
        val payload = data.filterKeys { !isAwesomeKey(it) }
        if (payload.isNotEmpty()) content[PAYLOAD] = HashMap(payload)
        return content
    }

    /** Airship's notification styles, as the core's layouts. */
    private fun applyStyle(raw: String?, content: MutableMap<String, Any?>) {
        val style = AirshipJson.parseObjectOrNull(raw) ?: return
        val title = style[Defs.STYLE_TITLE] as? String
        val summary = style[Defs.STYLE_SUMMARY] as? String
        when (style[Defs.STYLE_TYPE]) {
            Defs.STYLE_BIG_TEXT -> {
                content[LAYOUT] = LAYOUT_BIG_TEXT
                (style[Defs.STYLE_BIG_TEXT] as? String)?.takeIf { it.isNotEmpty() }
                    ?.let { content[BODY] = it }
            }
            Defs.STYLE_BIG_PICTURE -> {
                val url = (style[Defs.STYLE_BIG_PICTURE] as? String)?.takeIf { it.isNotEmpty() }
                    ?: return
                content[LAYOUT] = LAYOUT_BIG_PICTURE
                content[BIG_PICTURE] = url
            }
            Defs.STYLE_INBOX -> {
                val lines = (style[Defs.STYLE_LINES] as? List<*>)
                    ?.mapNotNull { (it as? String)?.takeIf(String::isNotEmpty) }.orEmpty()
                content[LAYOUT] = LAYOUT_INBOX
                if (lines.isNotEmpty()) content[BODY] = lines.joinToString("\n")
            }
            else -> return
        }
        if (title != null && !content.containsKey(TITLE)) content[TITLE] = title
        if (summary != null && !content.containsKey(SUMMARY)) content[SUMMARY] = summary
    }

    private fun buttonModel(button: Button): Map<String, Any?> = mapOf(
        BUTTON_KEY to button.id,
        BUTTON_LABEL to button.label,
        // A background button of Airship runs without opening the app.
        ACTION_TYPE to if (button.foreground) ACTION_DEFAULT else ACTION_SILENT,
        REQUIRE_INPUT_TEXT to button.requiresInput
    )

    // MARK: - Awesome sections

    private fun isAwesomeKey(key: String): Boolean = key.substringBefore('.') in SECTIONS

    private fun structuredSections(data: Map<String, String>): Map<String, Any?> {
        val sections = mutableMapOf<String, Any?>()
        for (section in SECTIONS) {
            val value = if (section == Defs.MODEL_BUTTONS) AirshipJson.parseListOrNull(data[section])
            else AirshipJson.parseObjectOrNull(data[section])
            value?.let { sections[section] = it }
        }
        return sections
    }

    private fun idOf(value: Any?): Int? = (value as? Number)?.toInt() ?: (value as? String)?.toIntOrNull()

    companion object {
        // The core's model keys (me.carda.android_awn_core.Definitions).
        const val ID = "id"
        const val CHANNEL_KEY = "channelKey"
        const val TITLE = "title"
        const val BODY = "body"
        const val SUMMARY = "summary"
        const val ICON = "icon"
        const val COLOR = "color"
        const val CUSTOM_SOUND = "customSound"
        const val PRIVACY = "privacy"
        const val CATEGORY = "category"
        const val LAYOUT = "notificationLayout"
        const val BIG_PICTURE = "bigPicture"
        const val PAYLOAD = "payload"
        const val AUTO_DISMISSIBLE = "autoDismissible"
        const val CREATED_DATE = "createdDate"
        const val CREATED_SOURCE = "createdSource"
        const val CREATED_LIFECYCLE = "createdLifeCycle"
        const val BUTTON_KEY = "key"
        const val BUTTON_LABEL = "label"
        const val ACTION_TYPE = "actionType"
        const val REQUIRE_INPUT_TEXT = "requireInputText"

        const val LAYOUT_BIG_TEXT = "BigText"
        const val LAYOUT_BIG_PICTURE = "BigPicture"
        const val LAYOUT_INBOX = "Inbox"
        const val ACTION_DEFAULT = "Default"
        const val ACTION_SILENT = "SilentAction"
        const val SOURCE_LOCAL = "Local"
        private const val DEFAULT_SOUND = "default"

        private val SECTIONS = listOf(
            Defs.MODEL_CONTENT, Defs.MODEL_BUTTONS, Defs.MODEL_SCHEDULE,
            Defs.MODEL_LOCALIZATIONS, Defs.MODEL_CONVERSATION, Defs.MODEL_CALL,
            Defs.MODEL_ANDROID, Defs.MODEL_IOS
        )

        /** Android's notification categories, as the core's NotificationCategory. */
        val CATEGORIES = mapOf(
            "alarm" to "Alarm", "call" to "Call", "email" to "Email", "err" to "Error",
            "event" to "Event", "location_sharing" to "LocalSharing", "msg" to "Message",
            "missed_call" to "MissedCall", "navigation" to "Navigation",
            "progress" to "Progress", "promo" to "Promo",
            "recommendation" to "Recommendation", "reminder" to "Reminder",
            "service" to "Service", "social" to "Social", "status" to "Status",
            "stopwatch" to "StopWatch", "transport" to "Transport", "workout" to "Workout"
        )

        /** Airship's visibility (-1 secret, 0 private, 1 public), clamped as Airship does. */
        fun privacyOf(raw: String?): String? {
            val value = raw?.trim()?.toIntOrNull() ?: return null
            return when (value.coerceIn(-1, 1)) {
                -1 -> "Secret"
                0 -> "Private"
                else -> "Public"
            }
        }

        /** `#RRGGBB` or `#AARRGGBB` as an ARGB int; null when it is neither. */
        fun parseColor(raw: String?): Int? {
            val hex = raw?.trim()?.removePrefix("#") ?: return null
            val value = hex.toLongOrNull(16) ?: return null
            return when (hex.length) {
                6 -> (value or 0xFF000000).toInt()
                8 -> value.toInt()
                else -> null
            }
        }

        /** Recursive map merge; values from [override] win, nested maps merge. */
        @Suppress("UNCHECKED_CAST")
        fun deepMerge(base: Map<String, Any?>, override: Map<String, Any?>): MutableMap<String, Any?> {
            val result = base.toMutableMap()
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
