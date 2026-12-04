import Foundation

/// Firebase Messaging's delegate for this plugin, sharing it with the delegate
/// it replaces (e.g. firebase_messaging's): both get every token.
///
/// Firebase has a single delegate. The relay keeps the one it replaced and
/// forwards it everything (the token, and any callback the relay doesn't
/// know). If another one replaces the relay later, the token still arrives
/// here through Firebase's token-refreshed notification.
///
/// Flutter-free and Firebase-free (callbacks go by selector), so it is unit
/// tested; the plugin makes it the `MessagingDelegate`.
final class FcmMessagingRelay: NSObject {

    static let tokenSelector = NSSelectorFromString("messaging:didReceiveRegistrationToken:")

    /// The delegate replaced by the relay.
    private(set) weak var previous: NSObject?
    private let onToken: (String?) -> Void

    init(onToken: @escaping (String?) -> Void) {
        self.onToken = onToken
    }

    /// Becomes the delegate in place of [current]; answers what to set.
    func replacing(_ current: AnyObject?) -> FcmMessagingRelay {
        if let current = current as? NSObject, current !== self {
            previous = current
        }
        return self
    }

    @objc(messaging:didReceiveRegistrationToken:)
    func messaging(_ messaging: AnyObject, didReceiveRegistrationToken fcmToken: String?) {
        onToken(fcmToken)
        if let previous = previous, previous.responds(to: Self.tokenSelector) {
            _ = previous.perform(Self.tokenSelector, with: messaging, with: fcmToken)
        }
    }

    /// Firebase's token-refreshed notification: the token reaches the plugin
    /// here only when the relay is no longer the delegate (as the delegate it
    /// already had it).
    func tokenRefreshed(_ token: String?, currentDelegate: AnyObject?) {
        guard currentDelegate !== self else { return }
        onToken(token)
    }

    // The callbacks the relay doesn't implement go to the replaced delegate.

    override func responds(to aSelector: Selector!) -> Bool {
        if super.responds(to: aSelector) { return true }
        return previous?.responds(to: aSelector) ?? false
    }

    override func forwardingTarget(for aSelector: Selector!) -> Any? {
        if let previous = previous, previous.responds(to: aSelector) { return previous }
        return super.forwardingTarget(for: aSelector)
    }
}
