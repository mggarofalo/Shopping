import Foundation

/// How names are cleaned, compared, searched and turned into record names.
public enum Names {
    /// The name as stored: surrounding spaces removed.
    public static func display(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Two names are the same name when their keys match: case and surrounding spaces are
    /// ignored. The key is in one Unicode form, so a name typed and the same name pasted
    /// give the same key byte for byte.
    public static func key(_ name: String) -> String {
        display(name).lowercased().precomposedStringWithCanonicalMapping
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
    /// characters after the prefix. A longer name is cut and ends with a hash of the whole
    /// name, so two long names that differ only at the end keep different record names.
    static func recordName(_ prefix: String, _ name: String) -> String {
        let encoded = key(name).addingPercentEncoding(withAllowedCharacters: recordNameCharacters) ?? ""
        guard encoded.count > 200 else { return "\(prefix)-\(encoded)" }
        return "\(prefix)-\(encoded.prefix(183))-\(hash(encoded))"
    }

    /// FNV-1a: the same on every device and every launch, unlike `Hasher`.
    static func hash(_ text: String) -> String {
        String(text.utf8.reduce(14_695_981_039_346_656_037 as UInt64) { ($0 ^ UInt64($1)) &* 1_099_511_628_211 }, radix: 16)
    }
}
