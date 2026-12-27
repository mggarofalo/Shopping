#if DEBUG
import ShoppingCore
import ShoppingFixtures
import ShoppingStore

/// Homes in the two states that only another member's change can cause, for previews.
/// They are built with the same commands sync will deliver, run here as Alex.
@MainActor
enum CartPreview {
    /// `Milk` is in my cart and Alex has checked it out: my entry shows the notice.
    static var alreadyPurchased: HomeState {
        HomeState(home: build { home in
            let milk = try milkID(in: home)
            home = try home.applying(.cart(item: milk)).home
            home = try home.applying(.cart(item: milk), by: Fixture.alexID).home
            home = try home.applying(.checkout, by: Fixture.alexID).home
        })
    }

    /// I set `Milk` to quantity 3 and Alex's later change to 1 has arrived.
    static var overwritten: HomeState { HomeState(home: quantityOverwrite.home) }

    static var overwrites: [Overwrite] { quantityOverwrite.overwrites }

    private static var quantityOverwrite: (home: Home, overwrites: [Overwrite]) {
        var found: [Overwrite] = []
        let home = build { home in
            let milk = try milkID(in: home)
            let mine = try home.applying(.editListing(item: milk, ListingEdit(quantity: 3)))
            let theirs = try mine.home.applying(.editListing(item: milk, ListingEdit(quantity: 1)), by: Fixture.alexID)
            found = mine.home.overwrites(of: mine.undo.map { [$0] } ?? [], by: theirs.home)
            home = theirs.home
        }
        return (home, found)
    }

    private static func milkID(in home: Home) throws(Refusal) -> String {
        guard let id = home.catalogID(named: "Milk") else { throw .notFound }
        return id
    }

    private static func build(_ change: (inout Home) throws -> Void) -> Home {
        var home = Fixture.typical.home
        do {
            try change(&home)
        } catch {
            preconditionFailure("The preview Home could not be built: \(error)")
        }
        return home
    }
}
#endif
