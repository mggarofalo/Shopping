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

    /// A list, cart or catalog row, found by the item's name.
    @MainActor
    func row(_ name: String) -> XCUIElement {
        descendants(matching: .any).matching(NSPredicate(format: "label == %@", name)).firstMatch
    }
}
