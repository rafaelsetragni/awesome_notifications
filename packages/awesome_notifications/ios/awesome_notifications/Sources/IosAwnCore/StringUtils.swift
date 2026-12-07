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

    private static let entities: [(String, String)] = [
        ("&amp;", "&"), ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""),
        ("&apos;", "'"), ("&#39;", "'"), ("&nbsp;", " ")
    ]

    /// The text as the user sees it, without its HTML: `<br>` and `</p>`
    /// become line breaks, the other tags go, and the basic entities are read
    /// (`&amp;` → `&`). A `<` that doesn't open a tag stays as text. The
    /// system shows notification texts as plain text, so only what is
    /// displayed goes through here; the model sent to the app keeps the
    /// original text.
    public func plainText(fromHtml html: String) -> String {
        let chars = Array(html)
        var out = ""
        var i = 0
        while i < chars.count {
            if opensTag(chars, i), let close = chars[(i + 1)...].firstIndex(of: ">") {
                let name = tagName(String(chars[(i + 1)..<close]))
                if name == "br" || name == "/p" { out.append("\n") }
                i = close + 1
            } else {
                out.append(chars[i])
                i += 1
            }
        }
        return decodeEntities(out)
    }

    /// A `<` opens a tag only when a name (or `/` / `!`) follows.
    private func opensTag(_ chars: [Character], _ i: Int) -> Bool {
        guard chars[i] == "<", i + 1 < chars.count else { return false }
        let next = chars[i + 1]
        return (next.isASCII && next.isLetter) || next == "/" || next == "!"
    }

    /// A tag's lowercase name ("b", "/b", "br") from the text between < and >.
    private func tagName(_ inner: String) -> String {
        if inner.hasPrefix("/") {
            return "/" + inner.dropFirst().prefix(while: { $0.isLetter || $0.isNumber }).lowercased()
        }
        return inner.prefix(while: { !$0.isWhitespace && $0 != "/" }).lowercased()
    }

    /// Reads the basic entities in one pass, so "&amp;lt;" reads as "&lt;".
    private func decodeEntities(_ text: String) -> String {
        var out = ""
        var rest = Substring(text)
        while let amp = rest.firstIndex(of: "&") {
            out += rest[..<amp]
            rest = rest[amp...]
            if let (entity, char) = StringUtils.entities.first(where: { rest.hasPrefix($0.0) }) {
                out += char
                rest = rest.dropFirst(entity.count)
            } else {
                out += "&"
                rest = rest.dropFirst()
            }
        }
        return out + rest
    }
}
