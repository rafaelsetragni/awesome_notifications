import Foundation

/// Tolerant JSON decoding for the awesome sections of a push (nil on
/// malformed input, so a bad section is skipped, not the whole push).
enum BrazeJson {
    static func parseObject(_ raw: Any?) -> [String: Any]? {
        if let dict = raw as? [String: Any] { return dict }
        guard let string = raw as? String, let data = string.data(using: .utf8) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    static func parseList(_ raw: Any?) -> [Any]? {
        if let list = raw as? [Any] { return list }
        guard let string = raw as? String, let data = string.data(using: .utf8) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [Any]
    }
}
