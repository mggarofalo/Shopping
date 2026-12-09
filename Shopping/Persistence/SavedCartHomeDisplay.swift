import Foundation

/// A saved cart carries its own home label, independent of the app's selection.
struct SavedCartHomeDisplay: Equatable, Sendable {
    let scope: PersonalCartScopeSnapshot
    let name: String
    let context: String?

    init(scope: PersonalCartScopeSnapshot, name: String, context: String? = nil) {
        self.scope = scope
        self.name = name
        self.context = context
    }

    var displayName: String { HomePresentationName(name: name, context: context).title }

    static func unknown(_ scope: PersonalCartScopeSnapshot) -> Self {
        Self(scope: scope, name: "Saved Home")
    }
}

/// One `Saved carts` row: the home's label and a summary of up to three entry titles.
struct SavedCartRow: Identifiable, Equatable, Sendable {
    let home: SavedCartHomeDisplay
    let summary: String
    var id: PersonalCartScopeSnapshot { home.scope }

    /// Label in Finder order, then home and list ID, so rows keep their order between launches.
    static func displayOrder(_ lhs: Self, _ rhs: Self) -> Bool {
        let comparison = lhs.home.displayName.localizedStandardCompare(rhs.home.displayName)
        guard comparison == .orderedSame else { return comparison == .orderedAscending }
        return (lhs.id.householdID.uuidString, lhs.id.listID.uuidString)
            < (rhs.id.householdID.uuidString, rhs.id.listID.uuidString)
    }
}
