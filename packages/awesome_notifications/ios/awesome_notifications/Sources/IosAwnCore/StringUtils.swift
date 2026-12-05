import Foundation

/// Instance-based string helpers (singleton, instance methods — no static
/// utilities), mirroring the original IosAwnCore `StringUtils`.
public final class StringUtils {
    public static let shared = StringUtils()
    private init() {}

    public func isNullOrEmpty(_ value: String?) -> Bool {
        guard let value = value else { return true }
        return value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// The text without HTML tags: the system shows notification text as
    /// plain text, so only what is displayed is stripped. The model sent to
    /// the app keeps the original text.
    public func withoutHtmlTags(_ value: String) -> String {
        return value.replacingOccurrences(
            of: "<[^>]+>", with: "", options: .regularExpression)
    }
}
