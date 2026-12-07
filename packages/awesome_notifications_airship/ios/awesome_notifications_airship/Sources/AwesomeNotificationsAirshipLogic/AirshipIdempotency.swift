import Foundation
import IosAwnCore

/// Idempotency of Airship's pushes: a push already received (the same key)
/// is still shown (iOS shows every push), but emits no event again. The last
/// [capacity] keys are kept in the App Group, across restarts.
public enum AirshipIdempotency {
    public static let capacity = 100
    static let storageKey = "awn.airship.recentIdempotencyKeys"

    private static let lock = NSLock()

    static func store(_ defaults: UserDefaults?) -> UserDefaults {
        defaults ?? UserDefaults(suiteName: AwesomeAppGroup.shared.name) ?? .standard
    }

    /// True when [key] was already received (it is remembered otherwise).
    public static func isDuplicate(_ key: String?, defaults: UserDefaults? = nil) -> Bool {
        guard let key = key, !key.isEmpty else { return false }
        let store = store(defaults)
        lock.lock(); defer { lock.unlock() }
        var recent = store.stringArray(forKey: storageKey) ?? []
        if recent.contains(key) { return true }
        recent.append(key)
        if recent.count > capacity { recent.removeFirst(recent.count - capacity) }
        store.set(recent, forKey: storageKey)
        return false
    }

    /// Forgets every key (tests).
    static func forgetAll(defaults: UserDefaults? = nil) {
        store(defaults).removeObject(forKey: storageKey)
    }
}
