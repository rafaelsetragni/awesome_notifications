import Foundation
import IosAwnCore
import UserNotifications

/// Braze in a Notification Service Extension: each Braze push is rebuilt by the
/// core (its channels, layouts, images, buttons and events), keeping the push's
/// own keys in its `userInfo` so Braze still recognizes it when it is opened.
public enum AwesomeBrazeExtension {
    static let provider = BrazeRemoteModelProvider()

    /// Registers the Braze push parser. Call it from `registerAddOns()`.
    public static func register() {
        RemoteModelProviderRegistry.shared.register(provider)
    }
}

/// The Notification Service Extension of an app with Braze pushes: subclass it
/// (override `registerAddOns` to add other add-ons, calling super).
open class AwesomeBrazeServiceExtension: AwesomeServiceExtension {

    open override func registerAddOns() {
        AwesomeBrazeExtension.register()
    }
}

final class BrazeRemoteModelProvider: RemoteModelProvider {
    private let parser = BrazePushParser()

    func model(from request: UNNotificationRequest) -> [String: Any]? {
        let userInfo = request.content.userInfo
        guard parser.isSupported(userInfo) else { return nil }
        guard let channel = channel(for: userInfo) else {
            NSLog("[AwesomeNotificationsBraze] No channel for a Braze push: set a default one with initialize(defaultChannelKey:). It was shown as it arrived.")
            return nil
        }
        var model = parser.model(userInfo: userInfo, identifier: request.identifier, channelKey: channel)
        // The push's own keys stay in the notification's userInfo: Braze reads
        // them when the notification is opened.
        var pushUserInfo: [String: Any] = [:]
        for (key, value) in userInfo {
            if let key = key as? String { pushUserInfo[key] = value }
        }
        model[NotificationBuilder.pushUserInfoKey] = pushUserInfo
        return model
    }

    /// The awesome `content.channelKey`, else the app's default (when it exists).
    func channel(for userInfo: [AnyHashable: Any]) -> String? {
        for key in [parser.sectionChannel(userInfo), BrazeSettings.defaultChannelKey] {
            if let key = key, ChannelManager.shared.channel(forKey: key) != nil { return key }
        }
        return nil
    }
}
