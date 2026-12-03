import Foundation
import IosAwnCore

/// Idempotency of the pushes: a push already received (the same idempotency
/// key) creates no notification and emits no event again. Push services
/// deliver at least once: the same message may arrive twice.
///
/// The key is the payload's `idempotencyKey` (set by your server), or the
/// message id Firebase gives every message. The last [capacity] keys of each
/// scope are kept in the App Group, across restarts. The app and its
/// Notification Service Extension keep their own scope: each sees a push once.
public enum FcmIdempotency {
    /// The payload key your server sets.
    public static let payloadKey = "idempotencyKey"
    public static let capacity = 100

    /// The scope of the app's own deliveries.
    public static let appScope = "app"
    /// The scope of the Notification Service Extension.
    public static let extensionScope = "extension"

    private static let lock = NSLock()

    /// The key of a push: the payload's, else Firebase's message id.
    public static func key(of userInfo: [String: Any]) -> String? {
        if let key = userInfo[payloadKey] as? String,
           !key.trimmingCharacters(in: .whitespaces).isEmpty {
            return key
        }
        if let id = userInfo[FcmDefinitions.GCM_MESSAGE_ID] as? String, !id.isEmpty {
            return id
        }
        return nil
    }

    /// True when [key] was already received in [scope] (it is remembered
    /// otherwise).
    public static func isDuplicate(
        _ key: String?,
        scope: String,
        defaults: UserDefaults? = nil
    ) -> Bool {
        guard let key = key, !key.isEmpty else { return false }
        let store = defaults ?? UserDefaults(suiteName: AwesomeAppGroup.shared.name) ?? .standard
        let storageKey = storageKey(scope)
        lock.lock(); defer { lock.unlock() }
        var recent = store.stringArray(forKey: storageKey) ?? []
        if recent.contains(key) { return true }
        recent.append(key)
        if recent.count > capacity { recent.removeFirst(recent.count - capacity) }
        store.set(recent, forKey: storageKey)
        return false
    }

    /// Forgets the keys of [scope] (tests).
    static func forgetAll(scope: String, defaults: UserDefaults? = nil) {
        let store = defaults ?? UserDefaults(suiteName: AwesomeAppGroup.shared.name) ?? .standard
        store.removeObject(forKey: storageKey(scope))
    }

    private static func storageKey(_ scope: String) -> String {
        "awn.fcm.recentIdempotencyKeys.\(scope)"
    }
}
