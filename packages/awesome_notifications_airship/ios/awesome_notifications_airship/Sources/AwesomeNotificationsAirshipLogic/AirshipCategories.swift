import Foundation
import IosAwnCore
import UserNotifications

/// The button categories of the notifications the core shows, kept alive
/// beside Airship's.
///
/// iOS keeps one set of categories per app, and Airship replaces the whole set
/// with its own (`setNotificationCategories`) when the app starts: the buttons
/// of notifications the core showed would disappear, and Airship would not
/// know the buttons a user pressed. The service extension remembers each
/// category the core registers; the app hands them, and the ones registered,
/// to Airship as custom categories, so Airship registers them with its own and
/// recognizes their buttons.
public enum AirshipCategories {
    public static let capacity = 50
    static let storageKey = "awn.airship.categories"

    private static let lock = NSLock()

    static func store(_ defaults: UserDefaults?) -> UserDefaults {
        defaults ?? UserDefaults(suiteName: AwesomeAppGroup.shared.name) ?? .standard
    }

    /// The registered category [identifier], or nil (waits up to [timeout]).
    public static func registered(
        _ identifier: String,
        timeout: TimeInterval = 2
    ) -> UNNotificationCategory? {
        registeredAll(timeout: timeout).first { $0.identifier == identifier }
    }

    /// Every registered category (waits up to [timeout]).
    public static func registeredAll(timeout: TimeInterval = 2) -> Set<UNNotificationCategory> {
        let box = Box()
        let done = DispatchSemaphore(value: 0)
        UNUserNotificationCenter.current().getNotificationCategories { categories in
            box.set(categories)
            done.signal()
        }
        _ = done.wait(timeout: .now() + timeout)
        return box.get()
    }

    /// Remembers the core's category [identifier], as registered now.
    public static func remember(_ identifier: String, defaults: UserDefaults? = nil) {
        guard identifier != Definitions.DEFAULT_CATEGORY_IDENTIFIER,
              let category = registered(identifier) else { return }
        remember(category, defaults: defaults)
    }

    /// Remembers [category] (the last [capacity] are kept).
    public static func remember(_ category: UNNotificationCategory, defaults: UserDefaults? = nil) {
        let store = store(defaults)
        lock.lock(); defer { lock.unlock() }
        var kept = decode(store.data(forKey: storageKey)).filter { $0.identifier != category.identifier }
        kept.append(category)
        if kept.count > capacity { kept.removeFirst(kept.count - capacity) }
        if let data = try? NSKeyedArchiver.archivedData(
            withRootObject: kept as NSArray, requiringSecureCoding: true) {
            store.set(data, forKey: storageKey)
        }
    }

    /// The categories remembered.
    public static func remembered(defaults: UserDefaults? = nil) -> [UNNotificationCategory] {
        let store = store(defaults)
        lock.lock(); defer { lock.unlock() }
        return decode(store.data(forKey: storageKey))
    }

    static func decode(_ data: Data?) -> [UNNotificationCategory] {
        guard let data = data else { return [] }
        // A category holds lists of its own (actions, intents): every class
        // the archive contains.
        let classes: [AnyClass] = [
            NSArray.self, NSSet.self, NSOrderedSet.self, NSString.self, NSNumber.self,
            UNNotificationCategory.self, UNNotificationAction.self, UNTextInputNotificationAction.self
        ]
        let decoded = try? NSKeyedUnarchiver.unarchivedObject(ofClasses: classes, from: data)
        return decoded as? [UNNotificationCategory] ?? []
    }

    /// The categories to hand to Airship: those registered or remembered that
    /// Airship doesn't have (by identifier; a registered one wins).
    public static func toAdopt(
        registered: Set<UNNotificationCategory>,
        remembered: [UNNotificationCategory],
        airship: Set<UNNotificationCategory>
    ) -> Set<UNNotificationCategory> {
        let known = Set(airship.map { $0.identifier })
        var byId: [String: UNNotificationCategory] = [:]
        for category in remembered { byId[category.identifier] = category }
        for category in registered { byId[category.identifier] = category }
        return Set(byId.values.filter { !known.contains($0.identifier) })
    }

    /// [custom] with [adopted] in place of the categories of the same ids.
    public static func merging(
        _ custom: Set<UNNotificationCategory>,
        _ adopted: Set<UNNotificationCategory>
    ) -> Set<UNNotificationCategory> {
        let ids = Set(adopted.map { $0.identifier })
        return custom.filter { !ids.contains($0.identifier) }.union(adopted)
    }

    /// Forgets every category (tests).
    static func forgetAll(defaults: UserDefaults? = nil) {
        store(defaults).removeObject(forKey: storageKey)
    }

    private final class Box: @unchecked Sendable {
        private let lock = NSLock()
        private var value: Set<UNNotificationCategory> = []
        func set(_ value: Set<UNNotificationCategory>) { lock.lock(); self.value = value; lock.unlock() }
        func get() -> Set<UNNotificationCategory> { lock.lock(); defer { lock.unlock() }; return value }
    }
}
