import Foundation
import IosAwnCore
import UserNotifications

/// Turns an Airship push (its APNs content and payload) into the core's
/// notification model. Mirrors the Android `AirshipPushParser`: Airship's keys
/// give the baseline, and the awesome sections in the payload (`content`,
/// `actionButtons`…, as objects, JSON strings or dot-flattened keys) take
/// priority over them.
public final class AirshipPushParser {

    public init() {}

    /// Whether Airship sent the push (as Airship's own service extension
    /// decides: its send id, metadata or media attachment).
    public static func isAirship(_ userInfo: [String: Any]) -> Bool {
        userInfo[AirshipDefinitions.SEND_ID] != nil ||
            userInfo[AirshipDefinitions.METADATA] != nil ||
            userInfo[AirshipDefinitions.MEDIA_ATTACHMENT] != nil
    }

    /// True when the push has something to show (not only data).
    public func isDisplayable(_ content: UNNotificationContent, _ userInfo: [String: Any]) -> Bool {
        if !content.title.isEmpty || !content.body.isEmpty { return true }
        if userInfo[AirshipDefinitions.MODEL_CONTENT] != nil { return true }
        return userInfo.keys.contains { $0.hasPrefix(AirshipDefinitions.MODEL_CONTENT + ".") }
    }

    /// The key a repeated push is recognized by: your server's
    /// `idempotencyKey`, else Airship's send id.
    public func idempotencyKey(_ userInfo: [String: Any]) -> String? {
        for key in [AirshipDefinitions.IDEMPOTENCY_KEY, AirshipDefinitions.SEND_ID] {
            if let value = userInfo[key] as? String,
               !value.trimmingCharacters(in: .whitespaces).isEmpty {
                return value
            }
        }
        return nil
    }

    /// A stable notification id for a push (FNV-1a of its request id), so the
    /// same push always gets the same id.
    public static func notificationId(for identifier: String) -> Int {
        var hash: UInt32 = 2_166_136_261
        for byte in identifier.utf8 {
            hash ^= UInt32(byte)
            hash = hash &* 16_777_619
        }
        return Int(hash & 0x7fffffff)
    }

    /// The category the push asks for (`aps.category`).
    public static func categoryIdentifier(_ userInfo: [String: Any]) -> String? {
        let aps = userInfo[AirshipDefinitions.APS] as? [String: Any]
        guard let id = aps?[AirshipDefinitions.APS_CATEGORY] as? String, !id.isEmpty else {
            return nil
        }
        return id
    }

    /// The buttons of one of Airship's categories, as the core's buttons: the
    /// same ids, titles and options.
    public static func buttons(of category: UNNotificationCategory?) -> [[String: Any]] {
        guard let category = category else { return [] }
        return category.actions.map { action in
            var button: [String: Any] = [
                Definitions.NOTIFICATION_BUTTON_KEY: action.identifier,
                Definitions.NOTIFICATION_BUTTON_LABEL: action.title,
                Definitions.NOTIFICATION_ACTION_TYPE: action.options.contains(.foreground)
                    ? ActionType.default.rawValue : ActionType.silentAction.rawValue
            ]
            if action.options.contains(.destructive) {
                button[Definitions.NOTIFICATION_IS_DANGEROUS_OPTION] = true
            }
            if action.options.contains(.authenticationRequired) {
                button[Definitions.NOTIFICATION_AUTHENTICATION_REQUIRED] = true
            }
            if action is UNTextInputNotificationAction {
                button[Definitions.NOTIFICATION_REQUIRE_INPUT_TEXT] = true
            }
            return button
        }
    }

    /// Whether the shown notification keeps the push's own sound (the awesome
    /// sections set none).
    public func keepsPushSound(_ userInfo: [String: Any]) -> Bool {
        let aps = userInfo[AirshipDefinitions.APS] as? [String: Any]
        guard aps?[AirshipDefinitions.APS_SOUND] != nil else { return false }
        let content = sections(userInfo)[AirshipDefinitions.MODEL_CONTENT] as? [String: Any]
        return content?[Definitions.NOTIFICATION_CUSTOM_SOUND] == nil &&
            content?[Definitions.NOTIFICATION_PLAY_SOUND] == nil
    }

    /// The model of the push. [content] is what iOS would show (Airship's
    /// service extension may have changed its texts); [userInfo] its payload.
    public func buildModel(
        content: UNNotificationContent,
        userInfo: [String: Any],
        notificationId: Int,
        buttons: [[String: Any]],
        createdDate: String,
        lifeCycle: NotificationLifeCycle
    ) -> [String: Any] {
        var model: [String: Any] = [
            AirshipDefinitions.MODEL_CONTENT: airshipContent(content, userInfo, notificationId)
        ]
        if !buttons.isEmpty { model[AirshipDefinitions.MODEL_BUTTONS] = buttons }

        let sections = sections(userInfo)
        var shared = sections
        shared.removeValue(forKey: AirshipDefinitions.MODEL_ANDROID)
        shared.removeValue(forKey: AirshipDefinitions.MODEL_IOS)
        model = Self.deepMerge(model, shared)
        if let ios = sections[AirshipDefinitions.MODEL_IOS] as? [String: Any] {
            model = Self.deepMerge(model, ios)
        }

        var merged = model[AirshipDefinitions.MODEL_CONTENT] as? [String: Any] ?? [:]
        merged[Definitions.NOTIFICATION_ID] = Self.id(merged[Definitions.NOTIFICATION_ID])
            ?? notificationId
        let date = merged[Definitions.NOTIFICATION_CREATED_DATE]
        if date == nil || date is NSNull {
            merged[Definitions.NOTIFICATION_CREATED_DATE] = createdDate
            // The core has no Airship source.
            merged[Definitions.NOTIFICATION_CREATED_SOURCE] = NotificationSource.local.rawValue
            merged[Definitions.NOTIFICATION_CREATED_LIFECYCLE] = lifeCycle.rawValue
        }
        model[AirshipDefinitions.MODEL_CONTENT] = merged
        return model
    }

    // MARK: - Airship's keys

    private func airshipContent(
        _ content: UNNotificationContent,
        _ userInfo: [String: Any],
        _ notificationId: Int
    ) -> [String: Any] {
        var result: [String: Any] = [Definitions.NOTIFICATION_ID: notificationId]
        if !content.title.isEmpty { result[Definitions.NOTIFICATION_TITLE] = content.title }
        if !content.body.isEmpty { result[Definitions.NOTIFICATION_BODY] = content.body }
        if !content.subtitle.isEmpty { result[AirshipDefinitions.SUMMARY] = content.subtitle }
        if !content.threadIdentifier.isEmpty {
            result[Definitions.NOTIFICATION_GROUP_KEY] = content.threadIdentifier
        }
        let aps = userInfo[AirshipDefinitions.APS] as? [String: Any] ?? [:]
        if let badge = Self.id(aps[AirshipDefinitions.APS_BADGE]) {
            result[Definitions.NOTIFICATION_BADGE] = badge
        }
        if aps[AirshipDefinitions.APS_INTERRUPTION_LEVEL] as? String == AirshipDefinitions.TIME_SENSITIVE {
            result[Definitions.NOTIFICATION_WAKE_UP_SCREEN] = true
        }
        result[Definitions.NOTIFICATION_PAYLOAD] = payload(userInfo)
        return result
    }

    /// The payload's keys as texts (other values as JSON), without `aps` and
    /// the awesome sections: Airship's keys stay readable in every event.
    func payload(_ userInfo: [String: Any]) -> [String: String] {
        var payload: [String: String] = [:]
        for (key, value) in userInfo where !isReserved(key) {
            if let text = value as? String {
                payload[key] = text
            } else if let json = Self.json(value) {
                payload[key] = json
            }
        }
        return payload
    }

    private func isReserved(_ key: String) -> Bool {
        if key == AirshipDefinitions.APS { return true }
        let root = key.split(separator: ".", maxSplits: 1).first.map(String.init) ?? key
        return AirshipDefinitions.SECTIONS.contains(root) ||
            root == AirshipDefinitions.MODEL_ANDROID || root == AirshipDefinitions.MODEL_IOS
    }

    // MARK: - Awesome sections

    /// The awesome sections: whole (objects or JSON strings), else dot-flattened.
    func sections(_ userInfo: [String: Any]) -> [String: Any] {
        let all = AirshipDefinitions.SECTIONS + [AirshipDefinitions.MODEL_ANDROID, AirshipDefinitions.MODEL_IOS]
        if userInfo[AirshipDefinitions.MODEL_CONTENT] != nil {
            var sections: [String: Any] = [:]
            for section in all {
                if let value = Self.structured(userInfo[section]) { sections[section] = value }
            }
            return sections
        }
        var flat: [String: String] = [:]
        for (key, value) in userInfo {
            let root = key.split(separator: ".", maxSplits: 1).first.map(String.init) ?? key
            if key.contains("."), all.contains(root), let text = value as? String { flat[key] = text }
        }
        return JsonFlattener.decode(flat)
    }

    /// An object or a list, sent as such or as a JSON string.
    static func structured(_ value: Any?) -> Any? {
        if let map = value as? [String: Any] { return map }
        if let list = value as? [Any] { return list }
        guard let text = value as? String, let data = text.data(using: .utf8),
              let parsed = try? JSONSerialization.jsonObject(with: data) else { return nil }
        return (parsed is [String: Any] || parsed is [Any]) ? parsed : nil
    }

    static func json(_ value: Any) -> String? {
        if let number = value as? NSNumber { return number.stringValue }
        guard JSONSerialization.isValidJSONObject(value),
              let data = try? JSONSerialization.data(
                withJSONObject: value, options: [.sortedKeys, .withoutEscapingSlashes])
        else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func id(_ value: Any?) -> Int? {
        if let number = value as? Int { return number }
        if let text = value as? String { return Int(text) }
        return nil
    }

    /// Recursive map merge: [override] wins, nested maps merge.
    static func deepMerge(_ base: [String: Any], _ override: [String: Any]) -> [String: Any] {
        var result = base
        for (key, value) in override {
            if let existing = result[key] as? [String: Any], let child = value as? [String: Any] {
                result[key] = deepMerge(existing, child)
            } else {
                result[key] = value
            }
        }
        return result
    }

    /// UTC, formatted as the core's dates.
    public static func nowUtc(_ date: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter.string(from: date)
    }
}
