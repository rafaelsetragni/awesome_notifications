package me.carda.awesome_notifications_airship

/** The method channel's names, and the push keys this package reads. */
object AirshipDefinitions {
    const val CHANNEL = "awesome_notifications_airship"
    const val TAG = "AwnAirship"

    // Dart -> native
    const val METHOD_IS_ACTIVE = "isActive"

    // The keys of an Airship push (com.urbanairship.push.PushMessage).
    const val ALERT = "com.urbanairship.push.ALERT"
    const val SEND_ID = "com.urbanairship.push.PUSH_ID"
    const val CANONICAL_ID = "com.urbanairship.push.CANONICAL_PUSH_ID"
    const val METADATA = "com.urbanairship.metadata"
    const val TITLE = "com.urbanairship.title"
    const val SUMMARY = "com.urbanairship.summary"
    const val STYLE = "com.urbanairship.style"
    const val ICON = "com.urbanairship.icon"
    const val ICON_COLOR = "com.urbanairship.icon_color"
    const val SOUND = "com.urbanairship.sound"
    const val VISIBILITY = "com.urbanairship.visibility"
    const val CATEGORY = "com.urbanairship.category"
    const val NOTIFICATION_TAG = "com.urbanairship.notification_tag"
    const val NOTIFICATION_CHANNEL = "com.urbanairship.notification_channel"
    const val INTERACTIVE_TYPE = "com.urbanairship.interactive_type"
    const val INTERACTIVE_ACTIONS = "com.urbanairship.interactive_actions"

    // The keys of the style payload (StyleNotificationExtender).
    const val STYLE_TYPE = "type"
    const val STYLE_TITLE = "title"
    const val STYLE_SUMMARY = "summary"
    const val STYLE_BIG_TEXT = "big_text"
    const val STYLE_BIG_PICTURE = "big_picture"
    const val STYLE_INBOX = "inbox"
    const val STYLE_LINES = "lines"

    // The awesome sections a push may carry (as with the FCM package).
    const val MODEL_CONTENT = "content"
    const val MODEL_BUTTONS = "actionButtons"
    const val MODEL_SCHEDULE = "schedule"
    const val MODEL_LOCALIZATIONS = "localizations"
    const val MODEL_CONVERSATION = "conversation"
    const val MODEL_CALL = "call"
    const val MODEL_ANDROID = "android"
    const val MODEL_IOS = "ios"

    /** The idempotency key your server may set. */
    const val IDEMPOTENCY_KEY = "idempotencyKey"
}
