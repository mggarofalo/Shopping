import Observation
import ShoppingStore

/// Where a Home Screen quick action or a Shortcuts action sends the app. The views keep
/// their own state for the tab, list or cart, and search; each takes an arrival in the
/// update it is announced in, so the screen changes in one step, before the next frame:
/// nothing is presented and nothing waits.
@MainActor @Observable
final class Navigation {
    enum Destination {
        /// The list, with the cursor in the add field.
        case addField
        /// The catalog, with the cursor in its search field.
        case catalogSearch
        /// The catalog, showing what matches the search already set.
        case catalogMatches
    }

    /// Where the last way in led. Read it when `arrivals` changes.
    private(set) var destination: Destination?
    /// Goes up with each way in, so the same destination twice is still a change.
    private(set) var arrivals = 0
    /// Goes up each time the add field is asked to take the keyboard.
    private(set) var addFieldFocus = 0
    /// The last of those a field took. A field made afterwards, as when the list comes back
    /// from the cart, does not take it again.
    @ObservationIgnored var addFieldFocusTaken = 0

    func showAddField() {
        addFieldFocus += 1
        arrive(.addField)
    }

    func showCatalogSearch() {
        arrive(.catalogSearch)
    }

    /// The catalog, showing what matches `text`.
    func showCatalog(matching text: String, in state: HomeState) {
        state.catalogSearch = text
        arrive(.catalogMatches)
    }

    private func arrive(_ destination: Destination) {
        self.destination = destination
        arrivals += 1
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
