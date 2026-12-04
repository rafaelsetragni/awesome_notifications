import Foundation
import IosAwnCore
import UserNotifications

/// Airship in a Notification Service Extension: each Airship push becomes a
/// notification of the core, rebuilt through its builder chain (channels,
/// layouts, buttons, translations…).
public enum AwesomeAirshipExtension {
    static let provider = AirshipRemoteModelProvider()

    /// Registers Airship's push parser. Call it from `registerAddOns()`
    /// (`AwesomeAirshipServiceExtension` does it for you).
    public static func register() {
        RemoteModelProviderRegistry.shared.register(provider)
    }
}

/// Turns an Airship push into the core's model (nil for any other push).
public final class AirshipRemoteModelProvider: RemoteModelProvider {
    private let parser = AirshipPushParser()
    private let categoryOf: (String) -> UNNotificationCategory?
    private let defaults: UserDefaults?
    private let clock: () -> Date

    public init(
        categoryOf: @escaping (String) -> UNNotificationCategory? = { AirshipCategories.registered($0) },
        defaults: UserDefaults? = nil,
        clock: @escaping () -> Date = Date.init
    ) {
        self.categoryOf = categoryOf
        self.defaults = defaults
        self.clock = clock
    }

    public func model(from request: UNNotificationRequest) -> [String: Any]? {
        let userInfo = Self.userInfo(of: request.content)
        guard AirshipPushParser.isAirship(userInfo),
              parser.isDisplayable(request.content, userInfo) else { return nil }
        // Airship's buttons: those of the category the push asks for, as the
        // app registered it (Airship registers its own when the app starts).
        let buttons = AirshipPushParser.categoryIdentifier(userInfo)
            .map { AirshipPushParser.buttons(of: categoryOf($0)) } ?? []
        var model = parser.buildModel(
            content: request.content,
            userInfo: userInfo,
            notificationId: AirshipPushParser.notificationId(for: request.identifier),
            buttons: buttons,
            createdDate: AirshipPushParser.nowUtc(clock()),
            // An extension never knows the app's state: as the FCM add-on,
            // the push was received with the app considered terminated.
            lifeCycle: .terminated)
        // Airship's keys stay in the shown notification: Airship recognizes its
        // push when the user opens it (analytics, actions, its plugin's events).
        model[NotificationBuilder.pushUserInfoKey] = userInfo
        if AirshipIdempotency.isDuplicate(parser.idempotencyKey(userInfo), defaults: defaults) {
            model[AwesomeServiceExtension.repeatedPushKey] = true
        }
        return model
    }

    public static func userInfo(of content: UNNotificationContent) -> [String: Any] {
        var userInfo: [String: Any] = [:]
        for (key, value) in content.userInfo {
            if let key = key as? String { userInfo[key] = value }
        }
        return userInfo
    }
}

/// What the shown notification keeps from the push as Airship's extension
/// left it: its media attachments, its subtitle and its sound, when the core's
/// notification has none of its own.
public enum AirshipContentMerger {
    public static func merge(
        built: UNNotificationContent,
        push: UNNotificationContent
    ) -> UNNotificationContent {
        // Not rebuilt by the core: the push as it is.
        if built === push { return push }
        guard built.userInfo[Definitions.NOTIFICATION_JSON] != nil,
              let merged = built.mutableCopy() as? UNMutableNotificationContent else { return built }
        if merged.attachments.isEmpty && !push.attachments.isEmpty {
            merged.attachments = push.attachments
        }
        if merged.subtitle.isEmpty && !push.subtitle.isEmpty {
            merged.subtitle = push.subtitle
        }
        let userInfo = AirshipRemoteModelProvider.userInfo(of: push)
        if AirshipPushParser().keepsPushSound(userInfo) {
            merged.sound = push.sound
        }
        return merged
    }
}
