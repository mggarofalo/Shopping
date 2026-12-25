import Foundation

/// How names are cleaned, compared, searched and turned into record names.
public enum Names {
    /// The name as stored: surrounding spaces removed.
    public static func display(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Two names are the same name when their keys match: case and surrounding spaces are ignored.
    public static func key(_ name: String) -> String {
        display(name).lowercased()
    }

    /// The form search compares: case, accents and repeated spaces are ignored.
    public static func searchKey(_ name: String) -> String {
        name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }

    private static let recordNameCharacters = CharacterSet(
        charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789"
    )

    /// A record name two devices derive identically from the same name: ASCII, at most 200
    /// characters after the prefix.
    static func recordName(_ prefix: String, _ name: String) -> String {
        let encoded = key(name).addingPercentEncoding(withAllowedCharacters: recordNameCharacters) ?? ""
        return "\(prefix)-\(encoded.prefix(200))"
    }
}
