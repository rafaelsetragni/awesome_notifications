import Foundation
import UserNotifications

/// What 0.12.1 checked before creating a notification, with its codes, messages
/// and detailed codes.
enum NotificationValidator {

    private typealias Failure = AwesomeNotificationsException

    static func notificationsDisabled() -> AwesomeNotificationsException {
        return AwesomeNotificationsException(
            code: "INSUFFICIENT_PERMISSIONS",
            message: "Notifications are disabled",
            detailedCode: "insufficientPermissions.global")
    }

    /// The failure of creating [model], or nil when it can be created.
    static func failure(of model: [String: Any]) -> AwesomeNotificationsException? {
        let mapUtils = MapUtils.shared
        guard let content = model[Definitions.NOTIFICATION_CONTENT] as? [String: Any] else {
            return invalid("Notification content is invalid",
                           Failure.DETAILED_REQUIRED_ARGUMENTS + ".notificationModel.data")
        }
        guard mapUtils.getInt(content[Definitions.NOTIFICATION_ID]) != nil else {
            return Failure(
                code: Failure.CODE_MISSING_ARGUMENTS,
                message: "Notification id is required",
                detailedCode: Failure.DETAILED_REQUIRED_ARGUMENTS + ".notificationContent.id")
        }
        guard let key = mapUtils.getString(content[Definitions.NOTIFICATION_CHANNEL_KEY]) else {
            return invalid("channelKey cannot be null or empty",
                           Failure.DETAILED_INVALID_ARGUMENTS + ".notificationContent.channelKey")
        }
        guard let channel = ChannelManager.shared.channel(forKey: key) else {
            return invalid("Notification channel '\(key)' does not exist.",
                           Failure.DETAILED_INVALID_ARGUMENTS + ".notificationContent.\(key)")
        }
        let buttons = model[Definitions.NOTIFICATION_BUTTONS] as? [[String: Any]] ?? []
        for button in buttons {
            if StringUtils.shared.isNullOrEmpty(button[Definitions.NOTIFICATION_BUTTON_KEY] as? String) {
                return invalid("Button key is required",
                               Failure.DETAILED_INVALID_ARGUMENTS + ".button.actionKey")
            }
            if StringUtils.shared.isNullOrEmpty(button[Definitions.NOTIFICATION_BUTTON_LABEL] as? String) {
                return invalid("Button label is required",
                               Failure.DETAILED_INVALID_ARGUMENTS + ".button.label")
            }
        }
        if NotificationImportance.from(channel[Definitions.NOTIFICATION_IMPORTANCE]) == .none {
            return Failure(
                code: "INSUFFICIENT_PERMISSIONS",
                message: "Channel '\(key)' is disabled",
                detailedCode: "insufficientPermissions.channel.disabled.\(key)")
        }
        return nil
    }

    private static func invalid(_ message: String, _ details: String) -> AwesomeNotificationsException {
        return AwesomeNotificationsException(
            code: Failure.CODE_INVALID_ARGUMENTS, message: message, detailedCode: details)
    }
}
