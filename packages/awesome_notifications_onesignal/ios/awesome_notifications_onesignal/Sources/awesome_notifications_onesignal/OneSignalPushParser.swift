import Foundation
import IosAwnCore

/// Turns a OneSignal push (its APNs userInfo) into the core's notification
/// model: `{content, actionButtons?, schedule?, localizations?, …}`.
///
/// The push's own fields (title, body, image, thread, buttons) make the base;
/// awesome sections in its additional data (`content`, `actionButtons`, … as
/// JSON objects or JSON strings, like the FCM payload) win over them. The rest
/// of the additional data becomes the payload, with OneSignal's notification
/// id and launch URL. The same mapping as on Android.
public final class OneSignalPushParser {
    typealias Defs = OneSignalDefinitions

    public init() {}

    /// OneSignal's notification id of the push, or nil when it isn't one.
    public static func oneSignalId(_ userInfo: [AnyHashable: Any]) -> String? {
        let block = (userInfo[Defs.custom] as? [String: Any]) ?? (userInfo[Defs.osData] as? [String: Any])
        guard let id = block?[Defs.id] as? String, !id.isEmpty else { return nil }
        return id
    }

    /// The model, or nil when the push has nothing to show (or isn't OneSignal's).
    public func model(
        userInfo: [AnyHashable: Any],
        defaultChannelKey: String?,
        lifeCycle: NotificationLifeCycle
    ) -> [String: Any]? {
        guard let oneSignalId = Self.oneSignalId(userInfo) else { return nil }
        let osData = userInfo[Defs.osData] as? [String: Any]
        let block = (userInfo[Defs.custom] as? [String: Any]) ?? osData ?? [:]

        var data: [String: Any] = [:]
        if osData != nil {
            for (key, value) in userInfo {
                guard let key = key as? String, key != Defs.aps, key != Defs.osData else { continue }
                data[key] = value
            }
        } else if let additional = Self.object(block[Defs.additionalData]) {
            data = additional
        }

        var sections: [String: Any] = [:]
        for name in Defs.sections {
            guard let value = data.removeValue(forKey: name) else { continue }
            let section: Any? = name == Defs.actionButtons ? Self.list(value) : Self.object(value)
            if let section = section { sections[name] = section }
        }
        let iosOverrides = Self.object(data.removeValue(forKey: Defs.ios))
        data.removeValue(forKey: Defs.android)

        let aps = userInfo[Defs.aps] as? [String: Any] ?? [:]
        var title: String?
        var body: String?
        if let alert = aps[Defs.alert] as? [String: Any] {
            title = Self.text(alert[Defs.title])
            body = Self.text(alert[Defs.body])
        } else {
            body = Self.text(aps[Defs.alert])
        }
        let awesomeContent = sections[Defs.content] as? [String: Any]
        if awesomeContent == nil && title == nil && body == nil { return nil }

        var content: [String: Any] = [:]
        if let title = title { content[Definitions.NOTIFICATION_TITLE] = title }
        if let body = body { content[Definitions.NOTIFICATION_BODY] = body }
        if let channel = defaultChannelKey, !channel.trimmingCharacters(in: .whitespaces).isEmpty {
            content[Definitions.NOTIFICATION_CHANNEL_KEY] = channel
        }
        let media = Self.object(userInfo[Defs.attachments]) ?? Self.object(osData?[Defs.attachments])
        if let image = media?.keys.sorted().compactMap({ Self.url(media?[$0]) }).first {
            content[Definitions.NOTIFICATION_BIG_PICTURE] = image
            content[Definitions.NOTIFICATION_LAYOUT] = "BigPicture"
        }
        if let thread = Self.text(aps[Defs.threadId]) {
            content[Definitions.NOTIFICATION_GROUP_KEY] = thread
        }
        var payload: [String: Any] = [:]
        for (key, value) in data { payload[key] = Self.string(value) }
        if let url = Self.text(block[Defs.launchUrl]) { payload[Defs.payloadLaunchUrl] = url }
        content[Definitions.NOTIFICATION_PAYLOAD] = payload

        var model = sections
        model[Defs.content] = Self.deepMerge(content, awesomeContent ?? [:])
        if model[Defs.actionButtons] == nil,
           let buttons = Self.oneSignalButtons(userInfo[Defs.buttons] ?? osData?[Defs.buttons]) {
            model[Defs.actionButtons] = buttons
        }
        if let overrides = iosOverrides { model = Self.deepMerge(model, overrides) }

        var merged = model[Defs.content] as? [String: Any] ?? [:]
        merged[Definitions.NOTIFICATION_ID] = Self.id(merged[Definitions.NOTIFICATION_ID], oneSignalId)
        var finalPayload: [String: Any] = [:]
        for (key, value) in merged[Definitions.NOTIFICATION_PAYLOAD] as? [String: Any] ?? [:] {
            finalPayload[key] = Self.string(value)
        }
        finalPayload[Defs.payloadId] = oneSignalId
        merged[Definitions.NOTIFICATION_PAYLOAD] = finalPayload
        if merged[Definitions.NOTIFICATION_CREATED_DATE] == nil {
            merged[Definitions.NOTIFICATION_CREATED_DATE] = Self.nowUtc()
            merged[Definitions.NOTIFICATION_CREATED_SOURCE] = NotificationSource.oneSignal.rawValue
            merged[Definitions.NOTIFICATION_CREATED_LIFECYCLE] = lifeCycle.rawValue
        }
        model[Defs.content] = merged
        return model
    }

    // MARK: - Helpers

    /// OneSignal's buttons (`{i, n}`) as awesome ones.
    static func oneSignalButtons(_ raw: Any?) -> [[String: Any]]? {
        var list = raw as? [Any]
        if list == nil, let wrapped = raw as? [String: Any] { list = wrapped["o"] as? [Any] }
        let buttons = (list ?? []).compactMap { $0 as? [String: Any] }.compactMap { button -> [String: Any]? in
            guard let label = text(button[Defs.buttonText]) else { return nil }
            return [
                Definitions.NOTIFICATION_BUTTON_KEY: text(button[Defs.buttonId]) ?? label,
                Definitions.NOTIFICATION_BUTTON_LABEL: label,
            ]
        }
        return buttons.isEmpty ? nil : buttons
    }

    /// The content's own id, else a stable one from OneSignal's id (the same
    /// as on Android: Java's `String.hashCode`, positive).
    static func id(_ raw: Any?, _ oneSignalId: String) -> Int {
        if let number = raw as? Int { return number }
        if let number = raw as? NSNumber { return number.intValue }
        if let text = raw as? String, let number = Int(text) { return number }
        var hash: Int32 = 0
        for unit in oneSignalId.utf16 { hash = hash &* 31 &+ Int32(unit) }
        return Int(hash & 0x7fffffff)
    }

    static func object(_ raw: Any?) -> [String: Any]? {
        if let dict = raw as? [String: Any] { return dict }
        guard let text = raw as? String, let data = text.data(using: .utf8) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    static func list(_ raw: Any?) -> [Any]? {
        if let list = raw as? [Any] { return list }
        guard let text = raw as? String, let data = text.data(using: .utf8) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [Any]
    }

    static func text(_ raw: Any?) -> String? {
        guard let text = raw as? String, !text.trimmingCharacters(in: .whitespaces).isEmpty else {
            return nil
        }
        return text
    }

    private static func url(_ raw: Any?) -> String? {
        guard let text = text(raw), text.hasPrefix("http://") || text.hasPrefix("https://") else {
            return nil
        }
        return text
    }

    /// A value as text, for the core's string payload.
    static func string(_ value: Any) -> String {
        if let text = value as? String { return text }
        if JSONSerialization.isValidJSONObject(value),
           let data = try? JSONSerialization.data(withJSONObject: value, options: [.sortedKeys]),
           let text = String(data: data, encoding: .utf8) {
            return text
        }
        return "\(value)"
    }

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

    private static func nowUtc() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: Definitions.UTC_TIMEZONE)
        return formatter.string(from: Date())
    }
}
