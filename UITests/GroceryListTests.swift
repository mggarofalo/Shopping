import XCTest

/// openspec/specs/grocery-list, store-views and responsiveness: adding, editing and
/// narrowing the list. The `small` fixture lists Apples, Milk and Paper towels.
@MainActor
final class GroceryListTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testSeveralNewItemsInARowWithoutLeavingTheList() {
        let app = XCUIApplication.launched(fixture: "small")
        let field = app.textFields["Add an item"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))

        field.tap()
        field.typeText("Oat milk\n")
        XCTAssertTrue(app.row("Oat milk").waitForExistence(timeout: 2))
        XCTAssertEqual(app.row("Oat milk").value as? String, "Any store")
        XCTAssertEqual(field.value as? String, "Add an item", "The field is empty again.")

        // No second tap: typing only works if the field kept focus.
        field.typeText("Flour\n")
        XCTAssertTrue(app.row("Flour").waitForExistence(timeout: 2))
        XCTAssertEqual(app.keyboards.count, 1, "The keyboard is still up.")
        XCTAssertEqual(app.sheets.count + app.alerts.count, 0)
        XCTAssertTrue(app.buttons["In my cart"].exists, "Still on the list.")
    }

    func testMatchListsTheCatalogItemAndCategoryAppliesToANewOne() {
        let app = XCUIApplication.launched(fixture: "small")
        let field = app.textFields["Add an item"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))

        field.tap()
        field.typeText("but")
        app.buttons["Butter"].tap()
        XCTAssertTrue(app.row("Butter").waitForExistence(timeout: 2))
        XCTAssertEqual(field.value as? String, "Add an item")

        field.typeText("Kale")
        app.buttons["New item category"].tap()
        app.buttons["Produce"].tap()
        field.typeText("\n")
        XCTAssertTrue(app.row("Kale").waitForExistence(timeout: 2))

        // Kale went under Produce: the Dairy filter hides it and the Produce filter shows it.
        app.buttons["Category filter"].tap()
        app.buttons["Dairy"].tap()
        XCTAssertTrue(app.row("Butter").exists)
        XCTAssertFalse(app.row("Kale").exists)
        app.buttons["Category filter"].tap()
        app.buttons["Produce"].tap()
        XCTAssertTrue(app.row("Kale").exists)
        XCTAssertFalse(app.row("Butter").exists)
    }

    func testEditOnOneSheetAndRemove() {
        let app = XCUIApplication.launched(fixture: "small")
        XCTAssertTrue(app.row("Paper towels").waitForExistence(timeout: 10))

        app.row("Paper towels").tap()
        let quantity = app.textFields["None"]
        XCTAssertTrue(quantity.waitForExistence(timeout: 2))
        quantity.tap()
        quantity.typeText("0")
        XCTAssertFalse(app.buttons["Done"].isEnabled, "0 is refused.")
        XCTAssertTrue(app.staticTexts["Quantity is blank or a whole number from 1 to 99."].exists)
        quantity.typeText(XCUIKeyboardKey.delete.rawValue + "3")
        app.switches["Urgent"].switches.firstMatch.tap()
        app.buttons["Done"].tap()

        XCTAssertTrue(app.row("Paper towels").waitForExistence(timeout: 2))
        XCTAssertEqual(app.row("Paper towels").value as? String, "Urgent, Quantity 3, Costco")
        XCTAssertFalse(app.buttons["Done"].exists, "The sheet closed and nothing else opened.")

        app.row("Paper towels").swipeLeft()
        app.buttons["Remove"].tap()
        XCTAssertFalse(app.row("Paper towels").exists)
        XCTAssertTrue(app.row("Milk").exists)
    }

    func testStoreNarrowsShowsThePadlockAndResets() {
        let app = XCUIApplication.launched(fixture: "small")
        XCTAssertTrue(app.row("Paper towels").waitForExistence(timeout: 10))

        app.buttons["Store filter"].tap()
        app.buttons["Whole Foods"].tap()
        XCTAssertFalse(app.row("Paper towels").exists, "Paper towels are bought only at Costco.")
        XCTAssertTrue(app.row("Milk").exists)

        app.buttons["Store filter"].tap()
        app.buttons["Costco"].tap()
        XCTAssertEqual(app.row("Paper towels").value as? String, "Only at Costco")

        app.buttons["Category filter"].tap()
        app.buttons["Produce"].tap()
        app.descendants(matching: .any)["Urgent filter"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Nothing matches"].waitForExistence(timeout: 2))
        app.buttons["Show everything"].tap()
        XCTAssertTrue(app.row("Apples").exists)
        XCTAssertEqual(app.row("Paper towels").value as? String, "Costco", "No store is selected, so no padlock.")
    }
}
