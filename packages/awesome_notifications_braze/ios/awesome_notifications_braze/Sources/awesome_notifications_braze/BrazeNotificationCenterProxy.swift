import Foundation
import UserNotifications

/// What the proxy needs from the Braze SDK (BrazeKit's `Braze.Notifications`),
/// so the forwarding is testable without it.
public protocol BrazeNotificationHandling: AnyObject {
    func isBrazeNotification(_ userInfo: [AnyHashable: Any]) -> Bool
    /// `handleForegroundNotification(notification:)`: the received push event.
    func handleForeground(_ notification: UNNotification)
    /// `handleUserNotification(response:withCompletionHandler:)`: the open (or
    /// button click), the opened push event, and Braze's deep link.
    func handleResponse(_ response: UNNotificationResponse)
}

/// The notification-center delegate in front of the core's: Braze sees the
/// Braze pushes presented in the foreground and every response to them (tap,
/// button), then the core gets the same callbacks, unchanged, and decides
/// (presentation, action / dismissed events, initial action).
///
/// The core also forwards some callbacks to the delegate it replaced (this
/// one, when the core claims the center again): those come back while being
/// forwarded and are completed without handling them twice.
public final class BrazeNotificationCenterProxy: NSObject, UNUserNotificationCenterDelegate {

    /// The delegate it stands in front of (the core's), kept alive here.
    public private(set) var inner: UNUserNotificationCenterDelegate?
    private var braze: BrazeNotificationHandling?
    /// Responses that arrived before Braze started (a tap that launched the app).
    private var pending: [UNNotificationResponse] = []
    private var forwarding: Set<String> = []
    private let lock = NSLock()

    static let maxPending = 8
    static let defaultPresentation: UNNotificationPresentationOptions = {
        if #available(iOS 14.0, macOS 11.0, *) { return [.banner, .list, .sound, .badge] }
        return [.alert, .sound, .badge]
    }()

    /// Stands in front of the center's current delegate (once).
    public func install(on center: UNUserNotificationCenter) {
        install(current: center.delegate) { center.delegate = $0 }
    }

    /// [current] is the center's delegate; [assign] makes this one the center's.
    func install(current: UNUserNotificationCenterDelegate?, assign: (UNUserNotificationCenterDelegate) -> Void) {
        if current === self { return }
        inner = current
        assign(self)
    }

    /// The Braze SDK, once it started; the responses kept until then reach it.
    public func attach(_ handling: BrazeNotificationHandling) {
        lock.lock()
        braze = handling
        let kept = pending
        pending = []
        lock.unlock()
        for response in kept { handling.handleResponse(response) }
    }

    var keptResponses: Int { lock.lock(); defer { lock.unlock() }; return pending.count }

    // MARK: - Decisions (testable without notifications)

    /// Begins forwarding [key]; false when it is already being forwarded
    /// (the callback came back).
    func begin(_ key: String) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return forwarding.insert(key).inserted
    }

    func end(_ key: String) {
        lock.lock(); defer { lock.unlock() }
        forwarding.remove(key)
    }

    /// Hands [response] to Braze, or keeps it until Braze starts.
    func report(_ response: UNNotificationResponse, userInfo: [AnyHashable: Any], isBraze: (BrazeNotificationHandling?) -> Bool) {
        lock.lock()
        let current = braze
        if current == nil {
            if BrazePushParserCheck.looksLikeBraze(userInfo) && pending.count < Self.maxPending {
                pending.append(response)
            }
            lock.unlock()
            return
        }
        lock.unlock()
        if isBraze(current) { current?.handleResponse(response) }
    }

    // MARK: - UNUserNotificationCenterDelegate

    public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        let key = "willPresent:" + notification.request.identifier
        guard begin(key) else {
            completionHandler([])
            return
        }
        defer { end(key) }
        let userInfo = notification.request.content.userInfo
        lock.lock(); let current = braze; lock.unlock()
        if let current = current, current.isBrazeNotification(userInfo) {
            current.handleForeground(notification)
        }
        if let inner = inner, inner.responds(to: #selector(
            UNUserNotificationCenterDelegate.userNotificationCenter(_:willPresent:withCompletionHandler:))) {
            inner.userNotificationCenter?(center, willPresent: notification, withCompletionHandler: completionHandler)
        } else {
            completionHandler(Self.defaultPresentation)
        }
    }

    public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let key = "didReceive:" + response.notification.request.identifier + ":" + response.actionIdentifier
        guard begin(key) else {
            completionHandler()
            return
        }
        defer { end(key) }
        let userInfo = response.notification.request.content.userInfo
        report(response, userInfo: userInfo) { $0?.isBrazeNotification(userInfo) ?? false }
        if let inner = inner, inner.responds(to: #selector(
            UNUserNotificationCenterDelegate.userNotificationCenter(_:didReceive:withCompletionHandler:))) {
            inner.userNotificationCenter?(center, didReceive: response, withCompletionHandler: completionHandler)
        } else {
            completionHandler()
        }
    }

    public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        openSettingsFor notification: UNNotification?
    ) {
        guard begin("openSettings") else { return }
        defer { end("openSettings") }
        inner?.userNotificationCenter?(center, openSettingsFor: notification)
    }
}

/// Braze's own check needs the SDK; before it starts, a Braze push is one with
/// the `ab` dictionary.
enum BrazePushParserCheck {
    static func looksLikeBraze(_ userInfo: [AnyHashable: Any]) -> Bool {
        return userInfo["ab"] is [String: Any]
    }
}
