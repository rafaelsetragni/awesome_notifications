import Foundation
import IosAwnCore

/// The bridge's settings, in the App Group the app shares with its
/// Notification Service Extension: the app writes them, the extension reads
/// them while it builds a push.
enum BrazeSettings {
    static let defaultChannelKeyName = "awn.braze.defaultChannelKey"

    /// The shared defaults (the process's own when the group isn't configured).
    static var defaults: UserDefaults = UserDefaults(suiteName: AwesomeAppGroup.shared.name) ?? .standard

    /// The channel a push uses when it names none.
    static var defaultChannelKey: String? {
        get {
            let value = defaults.string(forKey: defaultChannelKeyName)
            return value?.trimmingCharacters(in: .whitespaces).isEmpty == false ? value : nil
        }
        set {
            if let value = newValue, !value.trimmingCharacters(in: .whitespaces).isEmpty {
                defaults.set(value, forKey: defaultChannelKeyName)
            } else {
                defaults.removeObject(forKey: defaultChannelKeyName)
            }
        }
    }
}
