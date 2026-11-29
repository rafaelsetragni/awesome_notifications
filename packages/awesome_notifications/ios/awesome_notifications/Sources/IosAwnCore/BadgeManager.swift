import Foundation

/// 0.12.1 `BadgeManager`: the app icon's badge, mirrored in the App Group so the
/// Notification Service Extension counts from the same value.
///
/// The icon belongs to UIKit / AppKit, which this core doesn't link: the plugin
/// bridges set [readIcon] and [writeIcon]. Without a reader (an extension, or
/// macOS, which can't read it back) the stored value is the counter.
public final class BadgeManager {

    public static let shared = BadgeManager()
    private init() {}

    static let key = "badgeCount"

    /// The icon's current badge (main thread only).
    public var readIcon: (() -> Int)?
    /// Sets the icon's badge (main thread only).
    public var writeIcon: ((Int) -> Void)?

    private let lock = NSRecursiveLock()

    /// The stored value is the counter: no icon to read it from.
    var keepsCountInStorage: Bool {
        AwesomeAppGroup.shared.isExtension || readIcon == nil
    }

    public var count: Int {
        get {
            lock.lock(); defer { lock.unlock() }
            if Thread.isMainThread, !AwesomeAppGroup.shared.isExtension, let readIcon = readIcon {
                return readIcon()
            }
            return AwesomeAppGroup.shared.defaults.integer(forKey: Self.key)
        }
        set {
            lock.lock(); defer { lock.unlock() }
            if Thread.isMainThread, !AwesomeAppGroup.shared.isExtension {
                writeIcon?(newValue)
            }
            store(newValue)
        }
    }

    public func store(_ value: Int) {
        AwesomeAppGroup.shared.defaults.set(value, forKey: Self.key)
    }

    /// The user or the system may have changed the icon: the stored value follows it.
    public func sync() {
        store(count)
    }

    public func reset() { count = 0 }

    public func increment() -> Int {
        lock.lock(); defer { lock.unlock() }
        let value = count + 1
        count = value
        return value
    }

    public func decrement() -> Int {
        lock.lock(); defer { lock.unlock() }
        let value = max(count - 1, 0)
        count = value
        return value
    }
}
