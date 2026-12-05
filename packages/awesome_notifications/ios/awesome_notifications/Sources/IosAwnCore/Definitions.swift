import Foundation

/// Map keys and constants shared with the Dart side. The names mirror the
/// original IosAwnCore `Definitions` (which in turn mirror `definitions.dart`),
/// to keep the migration consistent.
public enum Definitions {
    // Notification model sections
    public static let NOTIFICATION_CONTENT = "content"
    public static let NOTIFICATION_BUTTONS = "actionButtons"

    // Content fields
    public static let NOTIFICATION_ID = "id"
    public static let NOTIFICATION_TITLE = "title"
    public static let NOTIFICATION_BODY = "body"
    public static let NOTIFICATION_SUMMARY = "summary"
    public static let NOTIFICATION_PAYLOAD = "payload"
    public static let NOTIFICATION_AUTO_DISMISSIBLE = "autoDismissible"
    public static let NOTIFICATION_LAYOUT = "notificationLayout"
    public static let NOTIFICATION_LARGE_ICON = "largeIcon"
    public static let NOTIFICATION_BIG_PICTURE = "bigPicture"
    public static let NOTIFICATION_WAKE_UP_SCREEN = "wakeUpScreen"
    public static let NOTIFICATION_CATEGORY = "category"
    public static let NOTIFICATION_FULL_SCREEN_INTENT = "fullScreenIntent"
    public static let NOTIFICATION_PLAY_SOUND = "playSound"
    public static let NOTIFICATION_CUSTOM_SOUND = "customSound"

    // Action button fields
    public static let NOTIFICATION_BUTTON_KEY = "key"
    public static let NOTIFICATION_BUTTON_LABEL = "label"
    public static let NOTIFICATION_BUTTON_ENABLED = "enabled"
    public static let NOTIFICATION_REQUIRE_INPUT_TEXT = "requireInputText"
    public static let NOTIFICATION_IS_DANGEROUS_OPTION = "isDangerousOption"
    public static let NOTIFICATION_AUTHENTICATION_REQUIRED = "isAuthenticationRequired"
    public static let NOTIFICATION_BUTTON_KEY_PRESSED = "buttonKeyPressed"
    public static let NOTIFICATION_BUTTON_KEY_INPUT = "buttonKeyInput"

    // Permissions
    public static let NOTIFICATION_PERMISSIONS = "permissions"

    // Channel fields
    public static let NOTIFICATION_CHANNEL_KEY = "channelKey"
    public static let NOTIFICATION_GROUP_KEY = "groupKey"
    public static let NOTIFICATION_CHANNEL_NAME = "channelName"
    public static let NOTIFICATION_IMPORTANCE = "importance"
    public static let NOTIFICATION_SOUND_SOURCE = "soundSource"
    public static let NOTIFICATION_ENABLE_VIBRATION = "enableVibration"
    public static let NOTIFICATION_ENABLE_LIGHTS = "enableLights"
    public static let NOTIFICATION_CHANNEL_SHOW_BADGE = "channelShowBadge"
    public static let NOTIFICATION_BADGE = "badge"
    public static let NOTIFICATION_DISPLAY_ON_FOREGROUND = "displayOnForeground"
    public static let NOTIFICATION_DISPLAY_ON_BACKGROUND = "displayOnBackground"
    /// The only switch of a critical alert (0.12.1): a `criticalAlert` key in
    /// the content is not read.
    public static let NOTIFICATION_CHANNEL_CRITICAL_ALERTS = "criticalAlerts"
    public static let NOTIFICATION_OPEN_SETTINGS_WHEN_DENIED = "openSettingsWhenDenied"

    // Initialize payload
    public static let INITIALIZE_CHANNELS = "initializeChannels"
    public static let INITIALIZE_DEFAULT_ICON = "defaultIcon"
    public static let INITIALIZE_DEBUG_MODE = "debug"

    // Lifecycle / action metadata (native -> Dart)
    public static let NOTIFICATION_CREATED_SOURCE = "createdSource"
    public static let NOTIFICATION_CREATED_LIFECYCLE = "createdLifeCycle"
    public static let NOTIFICATION_DISPLAYED_LIFECYCLE = "displayedLifeCycle"
    public static let NOTIFICATION_ACTION_TYPE = "actionType"
    public static let NOTIFICATION_ACTION_LIFECYCLE = "actionLifeCycle"
    public static let NOTIFICATION_CREATED_DATE = "createdDate"
    public static let NOTIFICATION_DISPLAYED_DATE = "displayedDate"
    public static let NOTIFICATION_ACTION_DATE = "actionDate"
    public static let NOTIFICATION_DISMISSED_DATE = "dismissedDate"
    public static let NOTIFICATION_DISMISSED_LIFECYCLE = "dismissedLifeCycle"

    // The full serialized NotificationModel, injected into the delivered
    // notification (userInfo) so it can be recovered on display/tap/dismiss.
    public static let NOTIFICATION_JSON = "notificationJson"

    // Event method names sent back to Dart.
    public static let EVENT_NOTIFICATION_CREATED = "notificationCreated"
    public static let EVENT_NOTIFICATION_DISPLAYED = "notificationDisplayed"
    public static let EVENT_NOTIFICATION_DISMISSED = "notificationDismissed"
    public static let EVENT_DEFAULT_ACTION = "defaultAction"

    // iOS category whose `.customDismissAction` lets us capture dismiss events.
    public static let DEFAULT_CATEGORY_IDENTIFIER = "DEFAULT"

    // The reference time zone all lifecycle dates are serialized in.
    public static let UTC_TIMEZONE = "UTC"
}
