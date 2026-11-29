import Foundation

/// The events emitted where no app could deliver them (0.12
/// `LostEventsManager`): those the Notification Service Extension emits for a push
/// it rebuilt, and those the app emits before setting its listeners (a launch
/// tap, for instance). Kept in the App Group until the listeners are set, and then
/// delivered to them in order.
public final class LostEventsManager {

    public static let shared = LostEventsManager()
    private init() {}

    private static let key = "awn.lostEvents"
    private static let event = "event"
    private static let content = "content"

    /// The most kept, so an app that never sets listeners doesn't grow them.
    static let limit = 100

    private let lock = NSLock()

    /// Keeps [content] of [eventType] for the app.
    public func save(eventType: String, content: [String: Any]) {
        lock.lock(); defer { lock.unlock() }
        var events = read()
        events.append([Self.event: eventType, Self.content: content])
        if events.count > Self.limit { events.removeFirst(events.count - Self.limit) }
        AwesomeAppGroup.shared.set(events, forKey: Self.key)
    }

    /// Forgets the kept events [matches] returns true for.
    public func remove(where matches: (String, [String: Any]) -> Bool) {
        lock.lock(); defer { lock.unlock() }
        let kept = read().filter { entry in
            guard let type = entry[Self.event] as? String,
                  let content = entry[Self.content] as? [String: Any] else { return false }
            return !matches(type, content)
        }
        AwesomeAppGroup.shared.set(kept, forKey: Self.key)
    }

    /// The kept events, oldest first, removing them.
    public func takeAll() -> [(eventType: String, content: [String: Any])] {
        lock.lock(); defer { lock.unlock() }
        let events = read()
        AwesomeAppGroup.shared.remove(forKey: Self.key)
        return events.compactMap { entry in
            guard let type = entry[Self.event] as? String,
                  let content = entry[Self.content] as? [String: Any] else { return nil }
            return (type, content)
        }
    }

    private func read() -> [[String: Any]] {
        AwesomeAppGroup.shared.value(forKey: Self.key) as? [[String: Any]] ?? []
    }
}
