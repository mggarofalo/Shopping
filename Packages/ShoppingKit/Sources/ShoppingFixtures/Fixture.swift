import Foundation
import ShoppingCore

/// Sample Homes for previews, UI tests and package tests. Each is an export file in
/// `Resources`, in the format of `docs/import-format.md`.
public enum Fixture: String, CaseIterable, Sendable {
    /// 6 items, 3 listed.
    case small
    /// A household's worth: 60 catalog items, 14 listed, with a second member's cart.
    case typical
    case items500 = "items-500"
    case items1000 = "items-1000"

    public var data: Data {
        guard let url = Bundle.module.url(forResource: rawValue, withExtension: "json"),
              let data = try? Data(contentsOf: url) else {
            preconditionFailure("The fixture \(rawValue).json is missing from ShoppingFixtures.")
        }
        return data
    }

    public var file: ExportFile {
        do { return try ExportFile.decode(data) } catch { preconditionFailure("\(rawValue).json: \(error.message)") }
    }

    /// The fixture as a Home named `Our house`. `typical` also has Alex, with the first two
    /// listed items in Alex's cart and the third in mine.
    public var home: Home {
        do {
            var home = try Home(name: "Our house").importing(file)
            guard self == .typical else { return home }
            home = home.addingMember(id: Self.alexID, name: "Alex")
            let rows = home.listContent().sections.flatMap(\.rows)
            for row in rows.prefix(2) { home = try home.applying(.cart(item: row.id), by: Self.alexID).home }
            for row in rows.dropFirst(2).prefix(1) { home = try home.applying(.cart(item: row.id)).home }
            return home
        } catch {
            preconditionFailure("\(rawValue).json cannot be imported: \(error)")
        }
    }

    public static let alexID = "member-alex"
}
