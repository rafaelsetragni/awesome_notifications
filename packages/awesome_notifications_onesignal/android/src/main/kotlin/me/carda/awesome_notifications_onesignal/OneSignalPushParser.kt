package me.carda.awesome_notifications_onesignal

import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import me.carda.android_awn_core.Definitions
import me.carda.android_awn_core.NotificationLayout
import me.carda.android_awn_core.NotificationLifeCycle
import me.carda.android_awn_core.NotificationSource
import me.carda.awesome_notifications_onesignal.OneSignalDefinitions as Defs

/**
 * Turns a OneSignal push (the SDK's `rawPayload`) into the core's notification
 * model: `{content, actionButtons?, schedule?, localizations?, …}`.
 *
 * The push's own fields (title, body, images, group, buttons, channel) make
 * the base; awesome sections in its additional data (`content`,
 * `actionButtons`, … as JSON objects or JSON strings, like the FCM payload)
 * win over them. The rest of the additional data becomes the payload, with
 * OneSignal's notification id and launch URL.
 *
 * [channelExists] says whether a channel key is known (the push's Android
 * channel is used only then).
 */
class OneSignalPushParser(private val channelExists: (String) -> Boolean) {

    /** The model, or null when the push has nothing to show (or isn't OneSignal's). */
    @Suppress("UNCHECKED_CAST")
    fun parse(
        rawPayload: String,
        defaultChannelKey: String?,
        lifeCycle: NotificationLifeCycle
    ): Map<String, Any?>? {
        val push = OneSignalJson.objectOf(rawPayload) ?: return null
        val custom = OneSignalJson.objectOf(push[Defs.OS_CUSTOM]) ?: return null
        val oneSignalId = (custom[Defs.OS_ID] as? String)?.takeIf { it.isNotBlank() } ?: return null
        val data = OneSignalJson.objectOf(custom[Defs.OS_ADDITIONAL_DATA])?.toMutableMap()
            ?: mutableMapOf()

        // OneSignal's own buttons ({id, text}) sit where an awesome
        // `actionButtons` would: told apart by their keys.
        val oneSignalButtons = oneSignalButtons(data[Defs.OS_BUTTONS])
        if (oneSignalButtons != null) {
            data.remove(Defs.OS_BUTTONS)
            data.remove(Defs.OS_ACTION_ID)
        }

        val sections = LinkedHashMap<String, Any?>()
        for (name in Defs.SECTIONS) {
            val value = data.remove(name) ?: continue
            val section = if (name == Defs.MODEL_BUTTONS) {
                OneSignalJson.listOf(value)
            } else {
                OneSignalJson.objectOf(value)
            }
            if (section != null) sections[name] = section
        }
        val androidOverrides = OneSignalJson.objectOf(data.remove(Defs.MODEL_ANDROID))
        data.remove(Defs.MODEL_IOS)

        val awesomeContent = sections[Defs.MODEL_CONTENT] as? Map<String, Any?>
        val title = text(push[Defs.OS_TITLE])
        val body = text(push[Defs.OS_BODY])
        if (awesomeContent == null && title == null && body == null) return null

        var model: MutableMap<String, Any?> = LinkedHashMap(sections)
        model[Defs.MODEL_CONTENT] = deepMerge(
            standardContent(push, custom, oneSignalId, title, body, data, defaultChannelKey),
            awesomeContent ?: emptyMap()
        )
        if (!model.containsKey(Defs.MODEL_BUTTONS) && !oneSignalButtons.isNullOrEmpty()) {
            model[Defs.MODEL_BUTTONS] = oneSignalButtons
        }
        androidOverrides?.let { model = deepMerge(model, it) }

        val content = (model[Defs.MODEL_CONTENT] as Map<String, Any?>).toMutableMap()
        content[Definitions.NOTIFICATION_ID] = idOf(content[Definitions.NOTIFICATION_ID], oneSignalId)
        // OneSignal's id stays in the payload, whatever the push's own payload.
        val payload = (content[Definitions.NOTIFICATION_PAYLOAD] as? Map<String, Any?>)
            ?.mapValues { OneSignalJson.text(it.value) }?.toMutableMap() ?: mutableMapOf()
        payload[Defs.PAYLOAD_ID] = oneSignalId
        content[Definitions.NOTIFICATION_PAYLOAD] = payload
        if (content[Definitions.NOTIFICATION_CREATED_DATE] == null) {
            content[Definitions.NOTIFICATION_CREATED_DATE] = nowUtc()
            content[Definitions.NOTIFICATION_CREATED_SOURCE] = NotificationSource.OneSignal.name
            content[Definitions.NOTIFICATION_CREATED_LIFECYCLE] = lifeCycle.name
        }
        model[Defs.MODEL_CONTENT] = content
        return model
    }

    private fun standardContent(
        push: Map<String, Any?>,
        custom: Map<String, Any?>,
        oneSignalId: String,
        title: String?,
        body: String?,
        data: Map<String, Any?>,
        defaultChannelKey: String?
    ): Map<String, Any?> {
        val content = LinkedHashMap<String, Any?>()
        title?.let { content[Definitions.NOTIFICATION_TITLE] = it }
        body?.let { content[Definitions.NOTIFICATION_BODY] = it }
        val channel = text(push[Defs.OS_CHANNEL])?.takeIf(channelExists)
            ?: defaultChannelKey?.takeIf { it.isNotBlank() }
        channel?.let { content[Definitions.NOTIFICATION_CHANNEL_KEY] = it }
        text(push[Defs.OS_BIG_PICTURE])?.let {
            content[Definitions.NOTIFICATION_BIG_PICTURE] = it
            content[Definitions.NOTIFICATION_LAYOUT] = NotificationLayout.BigPicture.name
        }
        text(push[Defs.OS_LARGE_ICON])?.takeIf(::isUrl)
            ?.let { content[Definitions.NOTIFICATION_LARGE_ICON] = it }
        // OneSignal's small icon is a drawable name of the app.
        text(push[Defs.OS_SMALL_ICON])?.takeIf { !isUrl(it) }
            ?.let { content[Definitions.NOTIFICATION_ICON] = "resource://drawable/$it" }
        text(push[Defs.OS_GROUP])?.let { content[Definitions.NOTIFICATION_GROUP_KEY] = it }

        val payload = LinkedHashMap<String, String?>()
        for ((key, value) in data) payload[key] = OneSignalJson.text(value)
        payload[Defs.PAYLOAD_ID] = oneSignalId
        text(custom[Defs.OS_LAUNCH_URL])?.let { payload[Defs.PAYLOAD_LAUNCH_URL] = it }
        content[Definitions.NOTIFICATION_PAYLOAD] = payload
        return content
    }

    /** OneSignal's buttons as awesome ones, or null when [raw] isn't them. */
    private fun oneSignalButtons(raw: Any?): List<Map<String, Any?>>? {
        val list = OneSignalJson.listOf(raw) ?: return null
        val buttons = list.mapNotNull { OneSignalJson.objectOf(it) }
        if (buttons.isEmpty() || buttons.size != list.size) return null
        if (buttons.any { it.containsKey(Definitions.NOTIFICATION_BUTTON_KEY) }) return null
        if (buttons.any { !it.containsKey(Defs.OS_BUTTON_TEXT) }) return null
        return buttons.map {
            val label = text(it[Defs.OS_BUTTON_TEXT]) ?: ""
            mapOf(
                Definitions.NOTIFICATION_BUTTON_KEY to (text(it[Defs.OS_BUTTON_ID]) ?: label),
                Definitions.NOTIFICATION_BUTTON_LABEL to label
            )
        }
    }

    companion object {
        /** The content's own id, else a stable one from OneSignal's id. */
        fun idOf(raw: Any?, oneSignalId: String): Int =
            (raw as? Number)?.toInt()
                ?: (raw as? String)?.toIntOrNull()
                ?: (oneSignalId.hashCode() and 0x7fffffff)

        private fun text(value: Any?): String? =
            (value as? String)?.takeIf { it.isNotBlank() }

        private fun isUrl(value: String): Boolean =
            value.startsWith("http://") || value.startsWith("https://")

        private fun nowUtc(): String {
            val formatter = SimpleDateFormat("yyyy-MM-dd HH:mm:ss", Locale.US)
            formatter.timeZone = TimeZone.getTimeZone(Definitions.UTC_TIMEZONE)
            return formatter.format(Date())
        }

        /** Recursive merge; values of [override] win, nested maps merge. */
        @Suppress("UNCHECKED_CAST")
        fun deepMerge(
            base: Map<String, Any?>,
            override: Map<String, Any?>
        ): MutableMap<String, Any?> {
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
