import Foundation
import IosAwnCore

/// Turns a Braze push (its APNs payload) into the notification model of the
/// core: `{content, actionButtons?, schedule?, localizations?, …}`.
///
/// The Braze fields are mapped first (the alert, the badge, the rich media
/// image, the buttons of Braze's categories); awesome sections in the
/// campaign's key-value pairs (`content`, `actionButtons`, … as JSON strings or
/// objects, or dot-flattened keys such as `content.title`) take priority, as in
/// an FCM push. The keys are BrazeKit's (`ab`, `ab.att`, `ab_uri`, the
/// `ab_cat_*` categories).
public final class BrazePushParser {

    public static let brazeKey = "ab"
    public static let markerKey = "_ab"
    static let aps = "aps"
    static let attachment = "att"
    static let attachmentUrl = "url"
    static let attachmentType = "type"
    static let pushStoryCategory = "ab_cat_push_story_v2"
    static let sections = ["content", "schedule", "actionButtons", "localizations",
                           "conversation", "call", "Android", "iOS"]
    static let imageTypes: Set<String> = ["jpg", "jpeg", "png", "gif", "heic", "webp"]

    /// The buttons of Braze's predefined categories: their identifiers (as
    /// Braze reports them) and labels (BrazeKit's English ones). The positive
    /// one opens the app; the other one doesn't.
    static let categories: [String: [(key: String, label: String, opensApp: Bool)]] = [
        "ab_cat_accept_decline": [("ab_pb_accept", "Accept", true), ("ab_pb_decline", "Decline", false)],
        "ab_cat_yes_no": [("ab_pb_yes", "Yes", true), ("ab_pb_no", "No", false)],
        "ab_cat_confirm_cancel": [("ab_pb_confirm", "Confirm", true), ("ab_pb_cancel", "Cancel", false)],
        "ab_cat_more": [("ab_pb_more", "More", true)],
    ]

    public init() {}

    /// A push from Braze (it carries the `ab` dictionary).
    public func isBrazePush(_ userInfo: [AnyHashable: Any]) -> Bool {
        return userInfo[Self.brazeKey] is [String: Any]
    }

    /// A Braze push the core can show: one with an alert, and not a push
    /// story (Braze's content extension draws those).
    public func isSupported(_ userInfo: [AnyHashable: Any]) -> Bool {
        guard isBrazePush(userInfo), let aps = userInfo[Self.aps] as? [String: Any],
              aps["alert"] != nil else { return false }
        return aps["category"] as? String != Self.pushStoryCategory
    }

    /// The channel the awesome sections name, if any.
    public func sectionChannel(_ userInfo: [AnyHashable: Any]) -> String? {
        let content = sections(of: stringKeyed(userInfo))["content"] as? [String: Any]
        return content?[Definitions.NOTIFICATION_CHANNEL_KEY] as? String
    }

    /// A stable id for the push: the request's identifier, hashed.
    public func notificationId(identifier: String) -> Int {
        var hash: UInt32 = 5381
        for byte in identifier.utf8 { hash = (hash &* 33) &+ UInt32(byte) }
        return Int(hash & 0x7fff_ffff)
    }

    public func model(
        userInfo: [AnyHashable: Any],
        identifier: String,
        channelKey: String?
    ) -> [String: Any] {
        let data = stringKeyed(userInfo)
        let id = notificationId(identifier: identifier)
        var content: [String: Any] = [Definitions.NOTIFICATION_ID: id]
        if let channelKey = channelKey { content[Definitions.NOTIFICATION_CHANNEL_KEY] = channelKey }

        let aps = data[Self.aps] as? [String: Any] ?? [:]
        if let alert = aps["alert"] as? [String: Any] {
            if let title = alert["title"] as? String, !title.isEmpty { content[Definitions.NOTIFICATION_TITLE] = title }
            if let body = alert["body"] as? String, !body.isEmpty { content[Definitions.NOTIFICATION_BODY] = body }
        } else if let alert = aps["alert"] as? String, !alert.isEmpty {
            content[Definitions.NOTIFICATION_BODY] = alert
        }
        if let badge = aps["badge"] as? Int { content[Definitions.NOTIFICATION_BADGE] = badge }
        if let image = image(data) {
            content[Definitions.NOTIFICATION_BIG_PICTURE] = image
            content[Definitions.NOTIFICATION_LAYOUT] = "BigPicture"
        }
        content[Definitions.NOTIFICATION_PAYLOAD] = payload(data)

        var model: [String: Any] = [Definitions.NOTIFICATION_CONTENT: content]
        if let category = aps["category"] as? String, let buttons = Self.categories[category] {
            model[Definitions.NOTIFICATION_BUTTONS] = buttons.map { button -> [String: Any] in
                [Definitions.NOTIFICATION_BUTTON_KEY: button.key,
                 Definitions.NOTIFICATION_BUTTON_LABEL: button.label,
                 Definitions.NOTIFICATION_ACTION_TYPE: button.opensApp ? "Default" : "SilentAction",
                 Definitions.NOTIFICATION_AUTO_DISMISSIBLE: true]
            }
        }

        var sections = sections(of: data)
        let iosOverrides = sections.removeValue(forKey: "iOS") as? [String: Any]
        sections.removeValue(forKey: "Android")
        model = Self.deepMerge(model, sections)
        if let iosOverrides = iosOverrides { model = Self.deepMerge(model, iosOverrides) }

        // An id in the sections may come as text: the core needs a number.
        var merged = model[Definitions.NOTIFICATION_CONTENT] as? [String: Any] ?? [:]
        switch merged[Definitions.NOTIFICATION_ID] {
        case let number as Int: merged[Definitions.NOTIFICATION_ID] = number
        case let number as Double: merged[Definitions.NOTIFICATION_ID] = Int(number)
        case let text as String: merged[Definitions.NOTIFICATION_ID] = Int(text.trimmingCharacters(in: .whitespaces)) ?? id
        default: merged[Definitions.NOTIFICATION_ID] = id
        }
        model[Definitions.NOTIFICATION_CONTENT] = merged
        return model
    }

    // MARK: - Helpers

    /// Braze's rich media (`ab.att`), when it is an image.
    private func image(_ data: [String: Any]) -> String? {
        guard let ab = data[Self.brazeKey] as? [String: Any],
              let attachment = ab[Self.attachment] as? [String: Any],
              let url = attachment[Self.attachmentUrl] as? String, !url.isEmpty else { return nil }
        let type = (attachment[Self.attachmentType] as? String)?.lowercased()
            ?? URL(string: url)?.pathExtension.lowercased() ?? ""
        return Self.imageTypes.contains(type) ? url : nil
    }

    /// The campaign's key-value pairs (top-level strings that aren't APNs's,
    /// Braze's or an awesome section), the Braze marker and the deep link.
    private func payload(_ data: [String: Any]) -> [String: String] {
        var payload: [String: String] = [:]
        for (key, value) in data {
            guard let text = value as? String, !isSectionKey(key), key != Self.aps,
                  key != Self.brazeKey else { continue }
            payload[key] = text
        }
        payload[Self.markerKey] = "true"
        return payload
    }

    private func isSectionKey(_ key: String) -> Bool {
        let root = key.split(separator: ".", maxSplits: 1).first.map(String.init) ?? key
        return Self.sections.contains(root)
    }

    /// The awesome sections: whole (JSON strings or objects), or dot-flattened.
    private func sections(of data: [String: Any]) -> [String: Any] {
        if Self.sections.contains(where: { data[$0] != nil }) {
            var out: [String: Any] = [:]
            for section in Self.sections {
                let value: Any? = section == "actionButtons"
                    ? BrazeJson.parseList(data[section]) : BrazeJson.parseObject(data[section])
                if let value = value { out[section] = value }
            }
            return out
        }
        var flat: [String: String] = [:]
        for (key, value) in data where isSectionKey(key) {
            if let text = value as? String { flat[key] = text }
        }
        return flat.isEmpty ? [:] : JsonFlattener.decode(flat)
    }

    private func stringKeyed(_ userInfo: [AnyHashable: Any]) -> [String: Any] {
        var out: [String: Any] = [:]
        for (key, value) in userInfo {
            if let key = key as? String { out[key] = value }
        }
        return out
    }

    /// Recursive map merge; values from `override` win, nested maps merge.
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
}
