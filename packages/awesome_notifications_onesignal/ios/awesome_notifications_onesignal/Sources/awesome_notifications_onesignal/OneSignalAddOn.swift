import Foundation
import IosAwnCore
import UserNotifications

/// The OneSignal add-on of the core: its push parser, for the Notification
/// Service Extension (and the app).
public enum OneSignalAddOn {
    static let provider = OneSignalRemoteModelProvider()

    /// Registers the OneSignal push parser.
    public static func register() {
        RemoteModelProviderRegistry.shared.register(provider)
    }
}

final class OneSignalRemoteModelProvider: RemoteModelProvider {
    private let parser = OneSignalPushParser()
    var defaults: UserDefaults?

    func model(from request: UNNotificationRequest) -> [String: Any]? {
        let userInfo = request.content.userInfo
        // An extension never knows the app's state: as the other push
        // packages, the push was received with the app considered killed.
        guard var model = parser.model(
            userInfo: userInfo,
            defaultChannelKey: OneSignalSettings.defaultChannel(defaults),
            lifeCycle: .terminated
        ) else { return nil }
        if let id = OneSignalPushParser.oneSignalId(userInfo),
           OneSignalIdempotency.isDuplicate(id, defaults: defaults) {
            model[AwesomeServiceExtension.repeatedPushKey] = true
        }
        return model
    }
}

/// The content the core built, handed to the OneSignal SDK's extension work
/// (badges, confirmed delivery, its session): the core's content (layout,
/// images, buttons, the awesome model) with the push's OneSignal data kept in
/// its userInfo, so the SDK, in the app, still recognizes the notification as
/// its own: its foreground and click listeners and its open statistics.
/// Without OneSignal's media and buttons, so the SDK adds none of its own.
public enum OneSignalContent {
    public static func forOneSignal(
        rendered: UNNotificationContent, original: UNNotificationContent
    ) -> UNMutableNotificationContent {
        guard rendered.userInfo[Definitions.NOTIFICATION_JSON] != nil,
              let content = rendered.mutableCopy() as? UNMutableNotificationContent
        else {
            // Not built by the core: the SDK handles it as its own, entirely.
            return (original.mutableCopy() as? UNMutableNotificationContent) ?? UNMutableNotificationContent()
        }
        var userInfo = content.userInfo
        for (key, value) in original.userInfo where userInfo[key] == nil {
            userInfo[key] = value
        }
        userInfo.removeValue(forKey: OneSignalDefinitions.attachments)
        userInfo.removeValue(forKey: OneSignalDefinitions.buttons)
        if var osData = userInfo[OneSignalDefinitions.osData] as? [String: Any] {
            osData.removeValue(forKey: OneSignalDefinitions.attachments)
            osData.removeValue(forKey: OneSignalDefinitions.buttons)
            userInfo[OneSignalDefinitions.osData] = osData
        }
        content.userInfo = userInfo
        return content
    }
}

/// The OneSignal SDK's Notification Service Extension work (the
/// `OneSignalExtension` helpers), behind a protocol so the flow is testable.
public protocol OneSignalExtensionWork {
    /// `OneSignalExtension.didReceiveNotificationExtensionRequest`: calls
    /// [handler] with [content], then blocks until the delivery receipt is sent.
    func didReceive(
        _ request: UNNotificationRequest,
        content: UNMutableNotificationContent,
        handler: @escaping (UNNotificationContent) -> Void)

    /// `OneSignalExtension.serviceExtensionTimeWillExpireRequest`.
    func willExpire(
        _ request: UNNotificationRequest, content: UNMutableNotificationContent
    ) -> UNMutableNotificationContent
}

/// One push in the extension: the core renders it, then the OneSignal SDK does
/// its own work on the result and delivers it. Delivers once, also when the
/// time runs out.
public final class OneSignalServiceFlow {
    private let request: UNNotificationRequest
    private let work: OneSignalExtensionWork
    private let queue: DispatchQueue
    private let lock = NSLock()
    private var deliver: ((UNNotificationContent) -> Void)?
    private var expired = false
    private var pending: UNNotificationContent?

    public init(
        request: UNNotificationRequest,
        work: OneSignalExtensionWork,
        queue: DispatchQueue = .global(qos: .userInitiated),
        deliver: @escaping (UNNotificationContent) -> Void
    ) {
        self.request = request
        self.work = work
        self.queue = queue
        self.deliver = deliver
    }

    /// Whether the push is OneSignal's (other pushes skip the SDK's work).
    public var isOneSignal: Bool {
        OneSignalPushParser.oneSignalId(request.content.userInfo) != nil
    }

    /// The content the core rendered (or the push's own, when it couldn't).
    public func rendered(_ content: UNNotificationContent) {
        lock.lock()
        let late = expired
        lock.unlock()
        if late || !isOneSignal {
            finish(late ? expiring(content) : content)
            return
        }
        let replacement = OneSignalContent.forOneSignal(rendered: content, original: request.content)
        lock.lock()
        pending = replacement
        lock.unlock()
        queue.async { [self] in
            work.didReceive(request, content: replacement) { [self] final in finish(final) }
        }
    }

    /// The system's time is up: delivers what there is.
    public func expire() {
        lock.lock()
        expired = true
        let content = pending
        lock.unlock()
        if let content = content { finish(content) }
    }

    private func expiring(_ content: UNNotificationContent) -> UNNotificationContent {
        guard isOneSignal, let mutable = content.mutableCopy() as? UNMutableNotificationContent else {
            return content
        }
        return work.willExpire(request, content: mutable)
    }

    private func finish(_ content: UNNotificationContent) {
        lock.lock()
        let handler = deliver
        deliver = nil
        lock.unlock()
        handler?(content)
    }
}
