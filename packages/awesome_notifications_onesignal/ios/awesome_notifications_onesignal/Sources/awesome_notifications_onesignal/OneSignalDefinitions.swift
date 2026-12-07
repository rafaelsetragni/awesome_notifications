import Foundation

/// The constants of the package (the Dart and Android sides use the same names).
public enum OneSignalDefinitions {
    public static let channel = "awesome_notifications_onesignal"
    public static let methodInitialize = "initialize"
    public static let argDefaultChannelKey = "defaultChannelKey"

    /// Payload keys of every notification this package shows.
    public static let payloadId = "onesignalId"
    public static let payloadLaunchUrl = "onesignalLaunchUrl"

    // The OneSignal push on iOS (OneSignal iOS SDK 5, `OSNotification`): the
    // APNs `aps`, and `custom` (`i` id, `u` launch URL, `a` additional data),
    // `att` (media) and `buttons` (`i` id, `n` text); or the newer `os_data`
    // block, with the additional data at the top level.
    static let aps = "aps"
    static let alert = "alert"
    static let title = "title"
    static let body = "body"
    static let threadId = "thread-id"
    static let custom = "custom"
    static let osData = "os_data"
    static let id = "i"
    static let launchUrl = "u"
    static let additionalData = "a"
    static let attachments = "att"
    static let buttons = "buttons"
    static let buttonId = "i"
    static let buttonText = "n"

    // The awesome sections a push may carry in its additional data (JSON
    // objects, or JSON strings), as in the FCM payload.
    static let content = "content"
    static let actionButtons = "actionButtons"
    static let sections = [
        "content", "actionButtons", "schedule", "localizations", "conversation", "call",
    ]
    static let android = "Android"
    static let ios = "iOS"
}
