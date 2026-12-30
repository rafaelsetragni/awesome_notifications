import CryptoKit
import Foundation

/// The App Group the app and its Notification Service Extension share (0.12):
/// the channels the app registered, read while the extension builds a push,
/// and the events the extension emits with no app to deliver them to.
///
/// Its name is the Info.plist `AwnAppGroupName`, or the one 0.12 generated:
/// `group.awn.` + the first 8 hex digits of the app bundle id's MD5. Both
/// targets must have the App Groups capability with that name.
public final class AwesomeAppGroup {

    public static let shared = AwesomeAppGroup()

    public let name: String

    /// Whether this process is an app extension (e.g. the Notification Service
    /// Extension), whose data the app may change at any time.
    public let isExtension = Bundle.main.bundlePath.hasSuffix(".appex")

    /// The shared defaults (the app's own when the group isn't configured).
    var defaults: UserDefaults

    private init() {
        name = Self.groupName(
            infoDictionary: Bundle.main.infoDictionary,
            bundleIdentifier: Bundle.main.bundleIdentifier,
            bundlePath: Bundle.main.bundlePath)
        defaults = UserDefaults(suiteName: name) ?? .standard
    }

    /// The App Group name, as 0.12 resolved it.
    static func groupName(
        infoDictionary: [String: Any]?,
        bundleIdentifier: String?,
        bundlePath: String
    ) -> String {
        if let fixed = infoDictionary?["AwnAppGroupName"] as? String, !fixed.isEmpty {
            return fixed
        }
        var bundleId = bundleIdentifier ?? "unknow"
        // An extension's bundle id is the app's plus one component.
        if bundlePath.hasSuffix(".appex"), let dot = bundleId.lastIndex(of: ".") {
            bundleId = String(bundleId[..<dot])
        }
        let digest = Insecure.MD5.hash(data: Data(bundleId.utf8))
        let hex = digest.map { String(format: "%02x", $0) }.joined()
        return "group.awn." + hex.prefix(8)
    }

    // MARK: - Values (JSON, so null fields survive)

    func set(_ value: Any, forKey key: String) {
        guard JSONSerialization.isValidJSONObject(value),
              let data = try? JSONSerialization.data(withJSONObject: value) else {
            NSLog("[AwesomeNotifications] '%@' not saved in the App Group: it isn't JSON", key)
            return
        }
        defaults.set(data, forKey: key)
    }

    func value(forKey key: String) -> Any? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONSerialization.jsonObject(with: data)
    }

    func remove(forKey key: String) {
        defaults.removeObject(forKey: key)
    }

    /// Test-only: a private store instead of the App Group.
    func useForTest(_ defaults: UserDefaults) {
        self.defaults = defaults
    }
}
