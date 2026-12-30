import Observation
import ShoppingStore

/// Which screen the app is on, held outside the views so that a Home Screen quick action or
/// a Shortcuts action can choose it. Each of the three ways in sets everything in one step,
/// before the next frame: nothing is presented and nothing waits.
@MainActor @Observable
final class Navigation {
    enum Tab: Hashable {
        case groceries, catalog, settings
    }

    var tab = Tab.groceries
    /// Whether Groceries shows In my cart instead of the list.
    var showsCart = false
    /// Whether the catalog's search field has the keyboard.
    var searchesCatalog = false
    /// Goes up each time the add field is asked to take the keyboard.
    private(set) var addFieldFocus = 0
    /// The last of those a field took. A field made afterwards, as when the list comes back
    /// from the cart, does not take it again.
    @ObservationIgnored var addFieldFocusTaken = 0

    /// The list, with the cursor in the add field.
    func showAddField() {
        tab = .groceries
        showsCart = false
        addFieldFocus += 1
    }

    /// The catalog, with the cursor in its search field.
    func showCatalogSearch() {
        tab = .catalog
        searchesCatalog = true
    }

    /// The catalog, showing what matches `text`.
    func showCatalog(matching text: String, in state: HomeState) {
        state.catalogSearch = text
        tab = .catalog
        searchesCatalog = false
    }
}

/// The app icon's quick actions, as `Config/App-Info.plist` lists them: the raw value is the
/// item's `UIApplicationShortcutItemType`.
enum QuickAction: String {
    case addItem = "add"
    case searchCatalog = "search"
}

extension Navigation {
    func perform(_ action: QuickAction) {
        switch action {
        case .addItem: showAddField()
        case .searchCatalog: showCatalogSearch()
        }
    }
}
