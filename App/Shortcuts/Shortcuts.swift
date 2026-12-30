import AppIntents

/// Offers both actions in Shortcuts and Spotlight with no setup. A phrase names an action
/// and nothing else: the system asks for an item's name, and the app uses it whole.
struct Shortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: AddItemIntent(),
            phrases: ["Add an item to \(.applicationName)", "Add to \(.applicationName)"],
            shortTitle: "Add item", systemImageName: "plus"
        )
        AppShortcut(
            intent: SearchCatalogIntent(),
            phrases: ["Search \(.applicationName)", "Search the \(.applicationName) catalog"],
            shortTitle: "Search catalog", systemImageName: "magnifyingglass"
        )
    }
}
