import Foundation
import IosAwnCore
import UserNotifications

/// FCM in a Notification Service Extension: turns an FCM push into the core's
/// notification model, so the extension rebuilds it through the builder chain
/// (images, buttons, translations, chat messages…).
public enum AwesomeFcmExtension {
    private static let provider = FcmRemoteModelProvider()

    /// Registers the FCM push parser. Call it from `registerAddOns()`.
    public static func register() {
        RemoteModelProviderRegistry.shared.register(provider)
    }
}

/// The 0.12 name of the FCM service extension: subclass it and FCM pushes are
/// handled (override `registerAddOns` to add other add-ons, calling super).
open class DartAwesomeServiceExtension: AwesomeServiceExtension {
    open override func registerAddOns() {
        AwesomeFcmExtension.register()
    }
}

final class FcmRemoteModelProvider: RemoteModelProvider {
    private let parser = FcmMessageParser()

    func model(from request: UNNotificationRequest) -> [String: Any]? {
        var userInfo: [String: Any] = [:]
        for (key, value) in request.content.userInfo {
            if let key = key as? String { userInfo[key] = value }
        }
        guard parser.isDisplayable(userInfo) else { return nil }
        // 0.12.1: the app's lifecycle, which the extension reads from the
        // App Group (Terminated when the app never saved one).
        var model = parser.buildAwesomeMap(
            notificationId: Self.notificationId(userInfo),
            userInfo: userInfo,
            lifeCycle: AppLifeCycle.current)
        // The push's own keys stay in the shown notification (other delegates,
        // e.g. firebase_messaging, recognize their push by them).
        model[NotificationBuilder.pushUserInfoKey] = userInfo
        // Idempotency: iOS shows a push whatever the extension does (dropping
        // one needs the filtering entitlement), but a repeated one emits no
        // event again.
        if FcmIdempotency.isDuplicate(
            FcmIdempotency.key(of: userInfo), scope: FcmIdempotency.extensionScope) {
            model[AwesomeServiceExtension.repeatedPushKey] = true
        }
        return model
    }

    /// The content's id, or one derived from the time (like the plugin does).
    private static func notificationId(_ userInfo: [String: Any]) -> Int {
        if let content = FcmJson.parseObject(userInfo[FcmDefinitions.MODEL_CONTENT]),
           let id = content[Definitions.NOTIFICATION_ID] as? Int {
            return id
        }
        if let text = userInfo[FcmDefinitions.MODEL_CONTENT + ".id"] as? String, let id = Int(text) {
            return id
        }
        return Int(Date().timeIntervalSince1970 * 1000) & 0x7fffffff
    }
}
