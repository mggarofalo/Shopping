import Foundation

/// Names the records of one kind for the new app's export. The import compares names
/// ignoring case and surrounding spaces and refuses a blank name or a repeated catalog
/// name, while this app lets records share a name. The first record keeps its name and
/// later ones are numbered: `Milk`, `Milk (2)`, `Milk (3)`.
struct NewAppExportNames {
    private var taken: Set<String>
    private var given: Set<String> = []

    /// `names` are all the names that will be asked for, so a number never collides with
    /// a name a later record already has.
    init(reserving names: [String]) {
        taken = Set(names.map(Self.key))
    }

    /// The name as the import stores it.
    static func display(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Two names are the same to the import when their keys match.
    static func key(_ name: String) -> String {
        display(name).lowercased()
    }

    /// The exported name for the next record called `name`, or nil when the name is blank.
    mutating func unique(_ name: String) -> String? {
        let display = Self.display(name)
        guard !display.isEmpty else { return nil }
        if given.insert(Self.key(display)).inserted { return display }
        var number = 2
        while true {
            let candidate = "\(display) (\(number))"
            if taken.insert(Self.key(candidate)).inserted {
                given.insert(Self.key(candidate))
                return candidate
            }
            number += 1
        }
    }
}
