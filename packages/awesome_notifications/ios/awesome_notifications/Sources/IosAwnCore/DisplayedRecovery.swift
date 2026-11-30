import Foundation

/// The displays the system made by itself, with no app to tell about them (0.12.1
/// `DisplayedManager`): Apple never reports them, so they are computed when the
/// app comes back. A decorator that hands notifications to the system for later
/// (scheduling) registers what it expects to have been shown.
public final class DisplayedRecoveryRegistry {
    public static let shared = DisplayedRecoveryRegistry()
    private init() {}

    /// The contents shown after `from` and until `to`, each with its date.
    public typealias Provider = (_ from: Date, _ to: Date) -> [(date: Date, content: [String: Any])]

    private var providers: [Provider] = []
    private let lock = NSLock()

    public func register(provider: @escaping Provider) {
        lock.lock(); defer { lock.unlock() }
        providers.append(provider)
    }

    func clearForTest() {
        lock.lock(); defer { lock.unlock() }
        providers = []
    }

    // MARK: - Last displayed date

    private static let lastDateKey = "awn.lastDisplayedDate"

    /// 0.12.1 `DefaultsManager.lastDisplayedDate`: what was shown until it is known.
    var lastDate: Date? {
        get {
            (AwesomeAppGroup.shared.value(forKey: Self.lastDateKey) as? [Double])?.first
                .map { Date(timeIntervalSince1970: $0) }
        }
        set {
            guard let value = newValue else {
                AwesomeAppGroup.shared.remove(forKey: Self.lastDateKey)
                return
            }
            AwesomeAppGroup.shared.set([value.timeIntervalSince1970], forKey: Self.lastDateKey)
        }
    }

    /// What was shown since the last known display, oldest first; from now on
    /// it's known.
    func takeDisplayed(until now: Date = Date()) -> [(date: Date, content: [String: Any])] {
        let last = lastDate
        lastDate = now
        guard let last = last else { return [] }
        lock.lock()
        let current = providers
        lock.unlock()
        return current.flatMap { $0(last, now) }.sorted { $0.date < $1.date }
    }
}
