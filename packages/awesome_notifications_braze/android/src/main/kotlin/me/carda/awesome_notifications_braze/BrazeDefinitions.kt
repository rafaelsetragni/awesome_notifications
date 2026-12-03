package me.carda.awesome_notifications_braze

/**
 * The keys of a Braze push on Android (`com.braze.Constants` of the Braze
 * Android SDK 45), the awesome sections a push may carry in its key-value
 * pairs, and the plugin's channel.
 */
object BrazeDefinitions {
    const val TAG = "AwnBraze"
    const val CHANNEL = "awesome_notifications_braze"

    // MARK: - Braze push keys (FCM data)

    /** `"true"` on every Braze push. */
    const val BRAZE = "_ab"
    const val TITLE = "t"
    const val BODY = "a"
    const val CAMPAIGN_ID = "cid"
    const val DEEP_LINK = "uri"
    const val USE_WEBVIEW = "ab_use_webview"
    /** The key-value pairs set on the campaign, as a JSON object string. */
    const val EXTRAS = "extra"
    const val SUMMARY = "s"
    const val ACCENT_COLOR = "ac"
    const val LARGE_ICON = "ab_li"
    const val IMAGE = "ab_iu"
    /** The image's legacy key, in the key-value pairs. */
    const val IMAGE_IN_EXTRAS = "appboy_image_url"
    const val CUSTOM_NOTIFICATION_ID = "n"
    const val DURATION_MILLIS = "nd"
    const val VISIBILITY = "ab_vs"
    const val BADGE = "ab_bc"
    const val CHANNEL_ID = "ab_nc"
    const val PUSH_STORY = "ab_c"
    const val CONVERSATIONAL = "ab_cp"
    const val DEFAULT_CHANNEL_ID = "com_appboy_default_notification_channel"

    /** Action buttons: `ab_a{index}_{suffix}`. */
    const val BUTTON_PREFIX = "ab_a"
    const val BUTTON_TEXT = "_t"
    const val BUTTON_TYPE = "_a"
    const val BUTTON_ID = "_id"
    const val BUTTON_URI = "_uri"
    const val BUTTON_TYPE_URI = "ab_uri"
    const val BUTTON_TYPE_NONE = "ab_none"
    const val BUTTON_TYPE_OPEN = "ab_open"
    /** The key of a button without an id of its own. */
    const val BUTTON_KEY_PREFIX = "braze_button_"
    const val MAX_BUTTONS = 3

    // MARK: - Awesome sections (as the FCM payload)

    const val MODEL_CONTENT = "content"
    const val MODEL_SCHEDULE = "schedule"
    const val MODEL_BUTTONS = "actionButtons"
    const val MODEL_LOCALIZATIONS = "localizations"
    const val MODEL_CONVERSATION = "conversation"
    const val MODEL_CALL = "call"
    const val MODEL_ANDROID = "Android"
    const val MODEL_IOS = "iOS"

    val SECTIONS = setOf(
        MODEL_CONTENT, MODEL_SCHEDULE, MODEL_BUTTONS, MODEL_LOCALIZATIONS,
        MODEL_CONVERSATION, MODEL_CALL, MODEL_ANDROID, MODEL_IOS
    )

    // MARK: - Plugin channel

    const val METHOD_INITIALIZE = "initialize"
    const val METHOD_REPORT_ACTION = "reportAction"
    const val ARG_DEFAULT_CHANNEL_KEY = "defaultChannelKey"
    const val ARG_PAYLOAD = "payload"
    const val ARG_BUTTON_KEY_PRESSED = "buttonKeyPressed"
}
