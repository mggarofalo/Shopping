import XCTest

/// openspec/specs/grocery-list, store-views and responsiveness: adding, editing and
/// narrowing the list. The `small` fixture lists Apples, Milk and Paper towels.
@MainActor
final class GroceryListTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// New items, a catalog match and a category, all from the add field with one tap on it.
    func testAddNewItemsAndAMatchWithoutLeavingTheList() {
        let app = XCUIApplication.launched(fixture: "small")
        let field = app.textFields["Add an item"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))

        field.tap()
        field.typeText("Oat milk\n")
        XCTAssertEqual(app.row("Oat milk").value as? String, "Any store")
        // No second tap: typing only works if the field kept focus. That the keyboard never
        // dropped and rose again is checked in ResponsivenessTests, which counts its rises.
        field.typeText("Flour\n")
        XCTAssertTrue(app.row("Flour").exists)
        XCTAssertEqual(field.value as? String, "Add an item", "The field is empty again.")
        XCTAssertEqual(app.keyboards.count, 1, "The keyboard is still up.")
        XCTAssertEqual(app.sheets.count + app.alerts.count, 0)
        XCTAssertTrue(app.buttons["In my cart"].exists, "Still on the list.")

        field.typeText("but")
        app.buttons["Butter"].tap()
        XCTAssertTrue(app.row("Butter").exists)
        XCTAssertEqual(field.value as? String, "Add an item")

        // Butter keeps its own category and stores, so none is offered for it.
        field.typeText("butter")
        XCTAssertTrue(app.descendants(matching: .any)["One-time"].firstMatch.exists)
        XCTAssertFalse(app.buttons["New item category"].exists)
        XCTAssertFalse(app.buttons["New item stores"].exists)
        field.typeText(" beans")
        XCTAssertTrue(app.buttons["New item category"].exists)
        XCTAssertTrue(app.buttons["New item stores"].exists)
        field.typeText("\n")
        XCTAssertTrue(app.row("butter beans").exists, "A new item, named as typed.")

        field.typeText("Kale")
        app.buttons["New item category"].tap()
        app.buttons["Produce"].tap()
        field.typeText("\n")
        XCTAssertTrue(app.row("Kale").exists)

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

    /// Keys that arrive faster than the screen redraws, as from a hardware keyboard: each
    /// Return empties the field before the next key lands, so no name runs into the next.
    func testNamesTypedStraightThroughReturnAreAllAdded() {
        let app = XCUIApplication.launched(fixture: "empty")
        let field = app.textFields["Add an item"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        let names = ["Oat milk", "Flour", "Eggs", "Kale", "Rice", "Soap", "Tea", "Yeast"]

        field.tap()
        // One burst; the last Return is on an empty field, which lets the keyboard go.
        field.typeText(names.map { $0 + "\n" }.joined() + "\n")
        for name in names {
            XCTAssertTrue(app.row(name).waitForExistence(timeout: 2), "\(name) is on the list.")
        }
        XCTAssertEqual(field.value as? String, "Add an item", "The field is empty again.")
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
        app.buttons["Item category"].tap()
        app.buttons["Dairy"].tap()
        app.buttons["Done"].tap()

        XCTAssertTrue(app.row("Paper towels").waitForExistence(timeout: 2))
        XCTAssertEqual(app.row("Paper towels").value as? String, "Urgent, Quantity 3, Costco")
        XCTAssertFalse(app.buttons["Done"].exists, "The sheet closed and nothing else opened.")
        app.buttons["Category filter"].tap()
        app.buttons["Dairy"].tap()
        XCTAssertTrue(app.row("Paper towels").exists, "Paper towels are under Dairy.")

        // One save is one undo step: the category goes back with the quantity and the marking.
        XCTAssertEqual(app.buttons["Undo"].label, "Undo Edit Paper towels")
        app.buttons["Undo"].tap()
        XCTAssertFalse(app.row("Paper towels").exists)
        app.buttons["Category filter"].tap()
        app.buttons["All categories"].tap()
        XCTAssertEqual(app.row("Paper towels").value as? String, "Costco")

        app.row("Paper towels").swipeLeft()
        app.buttons["Remove"].tap()
        XCTAssertFalse(app.row("Paper towels").exists)
        XCTAssertTrue(app.row("Milk").exists)
    }

    func testStoreNarrowsShowsThePadlockSaysWhyAnAddIsHiddenAndResets() {
        let app = XCUIApplication.launched(fixture: "small")
        XCTAssertTrue(app.row("Paper towels").waitForExistence(timeout: 10))

        app.buttons["Store filter"].tap()
        app.buttons["Whole Foods"].tap()
        XCTAssertFalse(app.row("Paper towels").exists, "Paper towels are bought only at Costco.")
        XCTAssertTrue(app.row("Milk").exists)

        // An add that shows no new row says why, on a line above the field, with no alert.
        let field = app.textFields["Add an item"]
        let notice = app.staticTexts["Add notice"]
        field.tap()
        field.typeText("paper towels\n")
        XCTAssertTrue(notice.waitForExistence(timeout: 2))
        XCTAssertEqual(notice.label, "Paper towels: already on the list, hidden at Whole Foods.")
        XCTAssertEqual(app.sheets.count + app.alerts.count, 0)
        app.buttons["Show all stores"].tap()
        XCTAssertTrue(app.row("Paper towels").waitForExistence(timeout: 2))
        XCTAssertFalse(notice.exists)

        app.buttons["Add Milk to my cart"].tap()
        field.typeText("milk\n")
        XCTAssertEqual(notice.label, "Milk: already in my cart.")
        XCTAssertFalse(app.row("Milk").exists, "Milk stays in my cart.")
        XCTAssertEqual(app.keyboards.count, 1, "The keyboard is still up.")
        field.typeText("a")
        XCTAssertFalse(notice.exists, "The line goes when the next add starts.")
        field.typeText(XCUIKeyboardKey.delete.rawValue + "\n") // An empty Return lets the keyboard go.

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
