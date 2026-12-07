import Foundation
import IosAwnCore

/// The settings Dart gives at `initialize`, kept in the App Group, where the
/// Notification Service Extension reads them.
public enum OneSignalSettings {
    private static let defaultChannelKey = "awn.onesignal.defaultChannelKey"

    static func store(_ defaults: UserDefaults?) -> UserDefaults {
        defaults ?? UserDefaults(suiteName: AwesomeAppGroup.shared.name) ?? .standard
    }

    public static func defaultChannel(_ defaults: UserDefaults? = nil) -> String? {
        store(defaults).string(forKey: defaultChannelKey)
    }

    public static func setDefaultChannel(_ key: String?, _ defaults: UserDefaults? = nil) {
        if let key = key, !key.trimmingCharacters(in: .whitespaces).isEmpty {
            store(defaults).set(key, forKey: defaultChannelKey)
        } else {
            store(defaults).removeObject(forKey: defaultChannelKey)
        }
    }
}

/// The calls of Dart (kept apart from Flutter, so they are testable).
public enum OneSignalMethods {
    /// The answer of [method], or nil when it isn't one of the package's.
    public static func handle(
        method: String, arguments: Any?, defaults: UserDefaults? = nil
    ) -> Any? {
        guard method == OneSignalDefinitions.methodInitialize else { return nil }
        let arguments = arguments as? [String: Any]
        OneSignalSettings.setDefaultChannel(
            arguments?[OneSignalDefinitions.argDefaultChannelKey] as? String, defaults)
        return true
    }
}

/// Idempotency of the extension: iOS shows every push that reaches it, but a
/// repeated one (the same OneSignal id) emits no event again. The last
/// [capacity] ids are kept in the App Group.
public enum OneSignalIdempotency {
    public static let capacity = 100
    private static let key = "awn.onesignal.recentIds"
    private static let lock = NSLock()

    /// True when [id] was already received (it is remembered otherwise).
    public static func isDuplicate(_ id: String, defaults: UserDefaults? = nil) -> Bool {
        let store = OneSignalSettings.store(defaults)
        lock.lock(); defer { lock.unlock() }
        var recent = store.stringArray(forKey: key) ?? []
        if recent.contains(id) { return true }
        recent.append(id)
        if recent.count > capacity { recent.removeFirst(recent.count - capacity) }
        store.set(recent, forKey: key)
        return false
    }
}
