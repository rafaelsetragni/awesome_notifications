import Foundation

/// The channels the app registered (iOS and macOS have no system channels):
/// their configuration (importance, sound, critical alerts, …) is honored per
/// `channelKey` while building, as the 0.12 `ChannelManager` did. Thread safe:
/// notifications are built off the main thread.
public final class ChannelManager {

    public static let shared = ChannelManager()
    private init() {}

    private let lock = NSLock()
    private var channels: [String: [String: Any]] = [:]
    private var loaded = false
    private static let key = "awn.channels"

    /// Registers (or replaces) a channel by its `channelKey`. Kept in the App
    /// Group, so the Notification Service Extension builds a push with it too.
    public func setChannel(_ channel: [String: Any]) {
        guard let key = channel[Definitions.NOTIFICATION_CHANNEL_KEY] as? String else { return }
        // Flutter sends `vibrationPattern` (a Dart `Int64List`) as typed data,
        // which isn't JSON: kept, it would stop every channel from being saved.
        // The Apple engine reads no such value, so it is dropped.
        let storable = channel.filter { JSONSerialization.isValidJSONObject([$0.value]) }
        lock.lock(); defer { lock.unlock() }
        loadIfNeeded()
        channels[key] = storable
        AwesomeAppGroup.shared.set(channels, forKey: Self.key)
    }

    /// Forgets the channel. 0.12.1 answers true even when it wasn't registered,
    /// and false for an empty key.
    public func removeChannel(_ key: String) -> Bool {
        lock.lock(); defer { lock.unlock() }
        loadIfNeeded()
        if key.isEmpty { return false }
        channels.removeValue(forKey: key)
        AwesomeAppGroup.shared.set(channels, forKey: Self.key)
        return true
    }

    /// The channel registered with [key], or nil.
    public func channel(forKey key: String?) -> [String: Any]? {
        guard let key = key else { return nil }
        lock.lock(); defer { lock.unlock() }
        loadIfNeeded()
        return channels[key]
    }

    /// The channels the app stored (another process, e.g. the extension, sees
    /// them only there).
    private func loadIfNeeded() {
        // An extension rereads them: the app may have changed them meanwhile.
        if loaded && !AwesomeAppGroup.shared.isExtension { return }
        loaded = true
        let stored = AwesomeAppGroup.shared.value(forKey: Self.key) as? [String: [String: Any]] ?? [:]
        if AwesomeAppGroup.shared.isExtension {
            channels = stored
        } else {
            channels.merge(stored) { current, _ in current }
        }
    }

    /// Test-only: forgets every channel.
    func clearForTest() {
        lock.lock(); defer { lock.unlock() }
        channels.removeAll()
        loaded = false
        AwesomeAppGroup.shared.remove(forKey: Self.key)
    }
}
