import XCTest

/// openspec/specs/quick-actions-and-shortcuts: the ways into the app from outside it.
@MainActor
final class ShortcutsTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// Add item opens the add field · From a cold start. The launch argument stands in for the
    /// press on the icon: with its menu open the Home Screen never goes idle for XCTest, which
    /// costs a minute a step.
    func testAddItemQuickActionPutsTheCursorInTheAddField() {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "small", "-quick-action", "add"]
        app.launch()

        XCTAssertTrue(app.row("Milk").waitForExistence(timeout: 10))
        // Typed with no tap: the keys go to the add field only if it already has the cursor.
        app.typeText("Leeks\n")
        XCTAssertTrue(app.row("Leeks").waitForExistence(timeout: 5))
        XCTAssertEqual(app.sheets.count + app.alerts.count, 0, "Nothing was presented.")
    }

    /// Search catalog opens catalog search · Search with text. The launch argument does what
    /// the Shortcuts action does once the app is open.
    func testSearchFromOutsideOpensTheCatalogOnWhatMatches() {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "small", "-search", "but"]
        app.launch()

        XCTAssertTrue(app.row("Butter").waitForExistence(timeout: 10))
        XCTAssertTrue(app.tabBars.buttons["Catalog"].isSelected)
        XCTAssertFalse(app.row("Milk").exists)
        XCTAssertEqual(app.searchFields.firstMatch.value as? String, "but")
        XCTAssertEqual(app.sheets.count + app.alerts.count, 0, "Nothing was presented.")
    }
}
