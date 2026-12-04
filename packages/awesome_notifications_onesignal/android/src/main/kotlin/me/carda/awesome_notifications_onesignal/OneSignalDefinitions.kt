package me.carda.awesome_notifications_onesignal

/** The constants of the package (the Dart side uses the same names). */
object OneSignalDefinitions {
    const val TAG = "AwnOneSignal"
    const val CHANNEL = "awesome_notifications_onesignal"

    const val METHOD_INITIALIZE = "initialize"

    const val ARG_DEFAULT_CHANNEL_KEY = "defaultChannelKey"

    /** Payload keys of every notification this package shows. */
    const val PAYLOAD_ID = "onesignalId"
    const val PAYLOAD_LAUNCH_URL = "onesignalLaunchUrl"

    // The OneSignal push, as the SDK hands it to the extension
    // (`INotification.rawPayload`: the FCM data, OneSignal's buttons already
    // moved into `custom.a.actionButtons`).
    const val OS_TITLE = "title"
    const val OS_BODY = "alert"
    const val OS_BIG_PICTURE = "bicon"
    const val OS_LARGE_ICON = "licon"
    const val OS_SMALL_ICON = "sicon"
    const val OS_GROUP = "grp"
    const val OS_CHANNEL = "oth_chnl"
    const val OS_CUSTOM = "custom"
    const val OS_ID = "i"
    const val OS_LAUNCH_URL = "u"
    const val OS_ADDITIONAL_DATA = "a"
    const val OS_BUTTONS = "actionButtons"
    const val OS_BUTTON_ID = "id"
    const val OS_BUTTON_TEXT = "text"
    /** The SDK adds it next to the buttons it moved. */
    const val OS_ACTION_ID = "actionId"

    // The awesome sections a push may carry in its additional data (JSON
    // objects, or JSON strings), as in the FCM payload.
    const val MODEL_CONTENT = "content"
    const val MODEL_BUTTONS = "actionButtons"
    const val MODEL_SCHEDULE = "schedule"
    const val MODEL_LOCALIZATIONS = "localizations"
    const val MODEL_CONVERSATION = "conversation"
    const val MODEL_CALL = "call"
    const val MODEL_ANDROID = "Android"
    const val MODEL_IOS = "iOS"

    val SECTIONS = listOf(
        MODEL_CONTENT, MODEL_BUTTONS, MODEL_SCHEDULE, MODEL_LOCALIZATIONS,
        MODEL_CONVERSATION, MODEL_CALL
    )

    // The SDK's click entry (OneSignal Android SDK 5,
    // `IntentGeneratorForAttachingToNotifications`): the invisible activity its
    // own notifications open, which reports the open, fires the click
    // listeners and opens the app (or the launch URL).
    const val OPENED_ACTIVITY = "com.onesignal.notifications.activities.NotificationOpenedActivity"
    /** `NotificationConstants.BUNDLE_KEY_ONESIGNAL_DATA`: the push's JSON. */
    const val EXTRA_ONESIGNAL_DATA = "onesignalData"
    /** `NotificationConstants.BUNDLE_KEY_ANDROID_NOTIFICATION_ID`. */
    const val EXTRA_ANDROID_NOTIFICATION_ID = "androidNotificationId"
    const val EXTRA_GROUP = "grp"
}
