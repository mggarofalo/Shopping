import XCTest

/// The SHOPPING-566 additions to openspec/specs/grocery-list, cart-and-checkout and
/// undo-and-restore. The `small` fixture lists Apples, Milk and Paper towels (Costco only).
@MainActor
final class ReviewFixesTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testAnAddThatShowsNoNewRowSaysWhy() {
        let app = XCUIApplication.launched(fixture: "small")
        let field = app.textFields["Add an item"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        let notice = app.staticTexts["Add notice"]

        app.buttons["Store filter"].tap()
        app.buttons["Whole Foods"].tap()
        field.tap()
        field.typeText("paper towels\n")
        XCTAssertTrue(notice.waitForExistence(timeout: 2))
        XCTAssertEqual(notice.label, "Paper towels: already on the list, hidden at Whole Foods.")
        XCTAssertEqual(app.sheets.count + app.alerts.count, 0)
        app.buttons["Show all stores"].tap()
        XCTAssertTrue(app.row("Paper towels").waitForExistence(timeout: 2))
        XCTAssertFalse(notice.exists)

        app.buttons["Add Milk to my cart"].tap()
        XCTAssertFalse(app.row("Milk").exists)
        field.typeText("milk\n")
        XCTAssertEqual(notice.label, "Milk: already in my cart.")
        XCTAssertFalse(app.row("Milk").exists, "Milk stays in my cart.")
        XCTAssertEqual(app.keyboards.count, 1, "The keyboard is still up.")

        field.typeText("a")
        XCTAssertFalse(notice.exists, "The line goes when the next add starts.")
    }

    func testEditorSetsTheCategoryAndOneUndoReversesTheSave() {
        let app = XCUIApplication.launched(fixture: "small")
        let field = app.textFields["Add an item"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("Oat milk\n\n")
        XCTAssertEqual(app.buttons["Undo"].label, "Undo Add Oat milk")

        app.row("Oat milk").tap()
        let quantity = app.textFields["None"]
        XCTAssertTrue(quantity.waitForExistence(timeout: 2))
        quantity.tap()
        quantity.typeText("2")
        app.buttons["Item category"].tap()
        app.buttons["Dairy"].tap()
        app.buttons["Done"].tap()
        XCTAssertEqual(app.row("Oat milk").value as? String, "Quantity 2, Any store")

        app.buttons["Category filter"].tap()
        app.buttons["Dairy"].tap()
        XCTAssertTrue(app.row("Oat milk").exists, "Oat milk is under Dairy.")

        XCTAssertEqual(app.buttons["Undo"].label, "Undo Edit Oat milk")
        app.buttons["Undo"].tap()
        XCTAssertFalse(app.row("Oat milk").exists, "The category went back with the quantity.")
        app.buttons["Category filter"].tap()
        app.buttons["All categories"].tap()
        XCTAssertEqual(app.row("Oat milk").value as? String, "Any store")
    }

    func testCartShowsItsFiltersWithAReset() {
        let app = XCUIApplication.launched(fixture: "small")
        XCTAssertTrue(app.row("Milk").waitForExistence(timeout: 10))
        app.buttons["Add Milk to my cart"].tap()
        app.buttons["Category filter"].tap()
        app.buttons["Produce"].tap()

        app.buttons["In my cart"].tap()
        XCTAssertEqual(app.buttons["Category filter"].label, "Produce", "The cart shows the filter that narrows it.")
        XCTAssertTrue(app.staticTexts["Nothing matches"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.buttons["Check out (1)"].exists, "Filters do not limit the checkout.")
        app.buttons["Show everything"].tap()
        XCTAssertTrue(app.row("Milk").waitForExistence(timeout: 2))
    }

    func testACatalogSaveClosesSearchSoUndoCanBeReached() {
        let app = XCUIApplication.launched(fixture: "small")
        app.tabBars.buttons["Catalog"].tap()
        let search = app.searchFields["Search the catalog"]
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        search.tap()
        search.typeText("butt")
        app.row("Butter").tap()
        XCTAssertTrue(app.switches["Costco"].waitForExistence(timeout: 2))
        app.switches["Costco"].switches.firstMatch.tap()
        app.buttons["Save"].tap()

        let undo = app.buttons["Undo"]
        XCTAssertTrue(undo.waitForExistence(timeout: 2))
        XCTAssertTrue(undo.isHittable, "Search no longer covers the navigation bar.")
        XCTAssertEqual(undo.label, "Undo Edit Butter")
        XCTAssertTrue(app.buttons["New Item"].isHittable)
    }
}
