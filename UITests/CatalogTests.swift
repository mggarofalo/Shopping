import XCTest

/// openspec/specs/catalog: browsing, listing from a row, the item form, and delete.
@MainActor
final class CatalogTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func launchedOnCatalog() -> XCUIApplication {
        let app = XCUIApplication.launched(fixture: "small")
        app.tabBars.buttons["Catalog"].tap()
        XCTAssertTrue(app.navigationBars["Catalog"].waitForExistence(timeout: 10))
        return app
    }

    /// Restricts the item in the open form to Costco. The stores menu stays open for more
    /// stores, so a tap outside it puts it away.
    private func chooseCostco(in app: XCUIApplication) {
        let stores = app.buttons["Item stores"]
        XCTAssertTrue(stores.waitForExistence(timeout: 2))
        XCTAssertEqual(stores.value as? String, "Any store")
        stores.tap()
        app.buttons["Costco"].tap()
        app.navigationBars.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertEqual(stores.value as? String, "Costco")
    }

    /// Browse the catalog (on-list marking), add to and remove from the list on a row, and
    /// create an item restricted to one store, found by search.
    func testListFromARowAndCreateAnItemRestrictedToAStore() {
        let app = launchedOnCatalog()

        XCTAssertTrue(app.buttons["Remove Milk from the list"].exists, "Milk is on the list.")
        XCTAssertEqual(app.row("Coffee").value as? String, "whole bean, Costco, Whole Foods")

        app.buttons["Add Butter to the list"].tap()
        XCTAssertTrue(app.buttons["Remove Butter from the list"].exists)
        XCTAssertTrue(app.navigationBars["Catalog"].exists, "Adding does not leave the catalog.")
        app.buttons["Remove Milk from the list"].tap()
        XCTAssertTrue(app.buttons["Add Milk to the list"].exists)

        app.buttons["New Item"].tap()
        let name = app.textFields["Name"]
        XCTAssertTrue(name.waitForExistence(timeout: 2))
        name.typeText("Capers")
        chooseCostco(in: app)
        app.buttons["Save"].tap()

        let search = app.searchFields.firstMatch
        search.tap()
        search.typeText("cap\n") // Return puts the keyboard away, which covers the tabs.
        XCTAssertTrue(app.row("Capers").waitForExistence(timeout: 2))
        XCTAssertEqual(app.row("Capers").value as? String, "Costco")
        XCTAssertFalse(app.row("Butter").exists)
        XCTAssertTrue(app.buttons["Add Capers to the list"].exists, "Creating does not list the item.")

        app.tabBars.buttons["Groceries"].tap()
        XCTAssertTrue(app.row("Butter").waitForExistence(timeout: 2))
        XCTAssertFalse(app.row("Milk").exists)
        XCTAssertFalse(app.row("Capers").exists)
    }

    /// Unique names: a rename to a used name is refused with a message naming the existing
    /// item. Delete asks first and takes the item off the list too. A save made
    /// from a search closes the search.
    func testRenameToAUsedNameIsRefusedAndDeleteAsksFirst() {
        let app = launchedOnCatalog()

        app.row("Butter").tap()
        let name = app.textFields["Name"]
        XCTAssertTrue(name.waitForExistence(timeout: 2))
        name.tap()
        name.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 6) + "milk")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.alerts["“Milk” already exists."].waitForExistence(timeout: 2))
        app.alerts.buttons["OK"].tap()
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.row("Butter").waitForExistence(timeout: 2))

        app.row("Milk").swipeLeft()
        app.buttons["Delete"].tap()
        XCTAssertTrue(app.row("Milk").exists, "Nothing is deleted before the confirmation.")
        app.buttons["Delete Item"].tap()
        XCTAssertTrue(app.row("Milk").waitForNonExistence(timeout: 2))

        // A save from a search closes the search, so New Item can be reached.
        let search = app.searchFields["Search the catalog"]
        search.tap()
        search.typeText("butt")
        app.row("Butter").tap()
        chooseCostco(in: app)
        app.buttons["Save"].tap()
        XCTAssertTrue(app.row("Butter").waitForExistence(timeout: 2))
        XCTAssertEqual(app.row("Butter").value as? String, "Costco")
        XCTAssertTrue(app.buttons["New Item"].isHittable, "Search no longer covers the navigation bar.")

        app.tabBars.buttons["Groceries"].tap()
        XCTAssertTrue(app.row("Apples").waitForExistence(timeout: 2))
        XCTAssertFalse(app.row("Milk").exists, "Deleting the item took it off the list.")
    }
}
