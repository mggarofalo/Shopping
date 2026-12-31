import XCTest

extension XCUIApplication {
    /// Launches the Debug app on a fixture Home: `small`, `typical`, `items-500`, `items-1000`,
    /// or `unreadable`. Every launch starts from a fresh copy.
    @MainActor
    static func launched(fixture: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", fixture]
        app.launch()
        return app
    }

    /// Selects a store in the filter menu of the list and In my cart. `All stores` clears it.
    @MainActor
    func chooseStore(_ name: String) {
        buttons["Filters"].tap()
        _ = store(name).waitForExistence(timeout: 5)
        store(name).tap()
    }

    /// A store's row in the open filter menu. Its label is the name, then what is still to buy there.
    @MainActor
    func store(_ name: String) -> XCUIElement {
        buttons.matching(NSPredicate(format: "label == %@ OR label BEGINSWITH %@", name, name + ", ")).firstMatch
    }

    /// Sets the category filter in the same menu. `All categories` clears it.
    @MainActor
    func chooseCategory(_ name: String) {
        buttons["Filters"].tap()
        buttons["Category"].tap()
        // The submenu takes a moment to open on a slow simulator.
        _ = buttons[name].waitForExistence(timeout: 5)
        buttons[name].tap()
    }

    /// A list, cart or catalog row, found by the item's name.
    @MainActor
    func row(_ name: String) -> XCUIElement {
        descendants(matching: .any).matching(NSPredicate(format: "label == %@", name)).firstMatch
    }
}
