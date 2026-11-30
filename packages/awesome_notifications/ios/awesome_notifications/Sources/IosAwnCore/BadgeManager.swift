import Foundation

/// 0.12.1 `BadgeManager`: the app icon's badge, mirrored in the App Group so the
/// Notification Service Extension counts from the same value.
///
/// The icon belongs to UIKit / AppKit, which this core doesn't link: the plugin
/// bridges set [readIcon] and [writeIcon]. The working value is in memory first
/// and reaches the icon afterwards: the system takes a while to apply it, and
/// until then the icon still answers the old one (reading it back, or counting
/// from it, lost changes in 0.12.0 and 0.12.1). Without a reader (an extension, or
/// macOS, which can't read it back) the stored value is the counter.
public final class BadgeManager {

    public static let shared = BadgeManager()
    private init() {}

    static let key = "badgeCount"

    /// The icon's current badge (main thread only).
    public var readIcon: (() -> Int)?
    /// Sets the icon's badge (main thread only); calls the closure once the
    /// system confirmed it.
    public var writeIcon: ((Int, @escaping () -> Void) -> Void)?

    /// The value just written, until the system confirms this write and the icon
    /// shows it.
    private struct Working {
        let value: Int
        let write: Int
        var confirmed = false
        var since: Date
    }
    private var working: Working?
    private var writes = 0
    /// Without the confirmation, or with another value in the icon after it (a
    /// push, a refused write), the system's value is the count after this time.
    static let settleTime: TimeInterval = 2
    var now: () -> Date = { Date() }

    private func confirm(_ write: Int) {
        lock.lock(); defer { lock.unlock() }
        guard working?.write == write else { return } // an older write
        working?.confirmed = true
        working?.since = now()
    }

    /// The icon's badge, or the value on its way to it.
    private func current(_ icon: Int) -> Int {
        guard let pending = working else { return icon }
        let settled = pending.confirmed && icon == pending.value
        if settled || now().timeIntervalSince(pending.since) >= Self.settleTime {
            working = nil
            return icon
        }
        return pending.value
    }

    private let lock = NSRecursiveLock()

    /// The stored value is the counter: no icon to read it from.
    var keepsCountInStorage: Bool {
        AwesomeAppGroup.shared.isExtension || readIcon == nil
    }

    public var count: Int {
        get {
            lock.lock(); defer { lock.unlock() }
            if Thread.isMainThread, !AwesomeAppGroup.shared.isExtension, let readIcon = readIcon {
                return current(readIcon())
            }
            return AwesomeAppGroup.shared.defaults.integer(forKey: Self.key)
        }
        set {
            lock.lock(); defer { lock.unlock() }
            // Off the main thread (a notification being built) it's the
            // notification that takes it to the icon.
            writes += 1
            let write = writes
            working = Working(value: newValue, write: write, since: now())
            if Thread.isMainThread, !AwesomeAppGroup.shared.isExtension {
                writeIcon?(newValue) { [weak self] in self?.confirm(write) }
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

    /// Test-only: no value in memory.
    func forgetWorkingForTest() {
        working = nil
        now = { Date() }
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
