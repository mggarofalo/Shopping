import XCTest

final class CatalogRefreshUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testNewCatalogItemAppearsWithoutNavigatingAway() {
        let app = launchApp(named: "ShoppingCatalogRefreshUITest")
        app.tabBars.buttons["Catalog"].tap()
        app.buttons["shopping.catalog.add"].tap()
        XCTAssertTrue(app.navigationBars["New catalog item"].existsOrAppears(timeout: 2))
        app.textFields["shopping.catalog.name"].typeText("Fresh basil")
        app.buttons["shopping.catalog.save"].tap()

        let row = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND label CONTAINS %@",
            "shopping.catalog.item.", "Fresh basil"
        )).firstMatch
        XCTAssertTrue(row.existsOrAppears(timeout: 3))
        XCTAssertEqual(row.value as? String, "Recently added")
        XCTAssertTrue(row.isHittable, "The newly saved row should be scrolled into view")
        XCTAssertTrue(app.navigationBars["Catalog"].exists)

        app.tabBars.buttons["Groceries"].tap()
        app.tabBars.buttons["Catalog"].tap()
        XCTAssertTrue(row.existsOrAppears(timeout: 2))
        XCTAssertEqual(row.value as? String, "")

        app.buttons["shopping.catalog.add"].tap()
        XCTAssertTrue(app.navigationBars["New catalog item"].existsOrAppears(timeout: 2))
        app.textFields["shopping.catalog.name"].typeText("Fresh basil")
        app.buttons["Edit Fresh basil"].tap()
        XCTAssertTrue(app.navigationBars["Edit catalog item"].existsOrAppears(timeout: 2))
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 2))
        app.buttons["shopping.catalog.save"].tap()
        XCTAssertTrue(row.existsOrAppears(timeout: 2))
        XCTAssertEqual(row.value as? String, "")
    }

    func testSaveAndAddToListWorksForNewAndExistingCatalogItemsWithoutDuplicates() {
        let app = launchApp(named: "ShoppingCatalogSaveAddUITest")
        app.tabBars.buttons["Catalog"].tap()

        app.buttons["shopping.catalog.add"].tap()
        XCTAssertTrue(app.navigationBars["New catalog item"].existsOrAppears(timeout: 2))
        let name = app.textFields["shopping.catalog.name"]
        XCTAssertTrue(name.isHittable)
        name.tap()
        XCTAssertTrue(app.keyboards.firstMatch.existsOrAppears(timeout: 3))
        name.typeText("Oat milk")
        app.buttons["shopping.catalog.keyboardDone"].tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 3))
        // The binding commits each keystroke, so the value is already committed
        // once the keyboard is gone; read it once (SHOPPING-255).
        let committedName = app.textFields["shopping.catalog.name"].value as? String
        if committedName != "Oat milk" {
            let diagnostic = XCTAttachment(string: app.debugDescription)
            diagnostic.name = "Committed catalog name readiness"
            diagnostic.lifetime = .keepAlways
            add(diagnostic)
        }
        XCTAssertEqual(committedName, "Oat milk")
        let saveAndAdd = app.buttons["shopping.catalog.saveAndAddToList"]
        XCTAssertTrue(saveAndAdd.isEnabled)
        saveAndAdd.tap()

        XCTAssertTrue(app.staticTexts["Added 1."].existsOrAppears(timeout: 3))
        app.buttons["shopping.catalog.viewNeed"].tap()
        XCTAssertTrue(app.navigationBars["Edit item"].existsOrAppears(timeout: 3))
        XCTAssertEqual(app.textFields["shopping.grocery.name"].value as? String, "Oat milk")
        app.buttons["shopping.grocery.cancel"].tap()
        XCTAssertEqual(app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@", "shopping.grocery.row."
        )).count, 1)
        app.tabBars.buttons["Catalog"].tap()
        let row = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND label CONTAINS %@",
            "shopping.catalog.item.", "Oat milk"
        )).firstMatch
        XCTAssertTrue(row.existsOrAppears(timeout: 3))
        row.tap()
        XCTAssertTrue(app.navigationBars["Edit catalog item"].existsOrAppears(timeout: 2))
        app.buttons["shopping.catalog.saveAndAddToList"].tap()

        XCTAssertTrue(app.navigationBars["Edit item"].existsOrAppears(timeout: 3))
        app.buttons["shopping.grocery.cancel"].tap()
        XCTAssertEqual(app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@", "shopping.grocery.row."
        )).count, 1)
    }

    func testFilteredRenameKeepsNeedAgainConfirmationAttachedToEditor() {
        let app = launchApp(named: "ShoppingCatalogFilteredRenameUITest", fixture: "populated")
        app.tabBars.buttons["Catalog"].tap()
        searchFor("Strawberries", in: app)
        let row = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND label CONTAINS %@",
            "shopping.catalog.item.", "Strawberries"
        )).firstMatch
        XCTAssertTrue(row.existsOrAppears(timeout: 3))
        row.tap()

        let name = app.textFields["shopping.catalog.name"]
        replace(name, with: "Blueberries")
        app.buttons["shopping.catalog.saveAndAddToList"].tap()

        let confirmation = app.sheets["Need Blueberries again?"]
        XCTAssertTrue(confirmation.existsOrAppears(timeout: 3))
        XCTAssertFalse(row.exists, "The renamed item should no longer match the active search")
        let scopedCancel = confirmation.buttons["Cancel"]
        if scopedCancel.exists {
            scopedCancel.tap()
        } else {
            let visibleCancel = app.buttons.matching(identifier: "Cancel")
            XCTAssertEqual(visibleCancel.count, 1)
            visibleCancel.element(boundBy: 0).tap()
        }
        XCTAssertTrue(app.navigationBars["Catalog"].existsOrAppears(timeout: 3))
    }

    func testNeedAgainConfirmationClosesEditorAfterTheAddCompletes() {
        let app = launchApp(named: "ShoppingCatalogNeedAgainUITest", fixture: "populated")
        app.tabBars.buttons["Catalog"].tap()
        searchFor("Strawberries", in: app)
        let row = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND label CONTAINS %@",
            "shopping.catalog.item.", "Strawberries"
        )).firstMatch
        XCTAssertTrue(row.existsOrAppears(timeout: 3))
        row.tap()
        app.buttons["shopping.catalog.saveAndAddToList"].tap()

        let confirmation = app.sheets["Need Strawberries again?"]
        XCTAssertTrue(confirmation.existsOrAppears(timeout: 3))
        let scopedNeedAgain = confirmation.buttons["Need again"]
        if scopedNeedAgain.exists {
            scopedNeedAgain.tap()
        } else {
            app.buttons["Need again"].firstMatch.tap()
        }
        let editorClosed = app.navigationBars["Edit catalog item"].waitForNonExistence(timeout: 10)
        if !editorClosed {
            let diagnostic = XCTAttachment(string: app.debugDescription)
            diagnostic.name = "Need again editor dismissal"
            diagnostic.lifetime = .keepAlways
            add(diagnostic)
        }
        XCTAssertTrue(editorClosed, "A successful Need again closes the editor")
        // The confirmed add ran: its result notice reports the renewed need.
        let result = app.staticTexts["shopping.feedback.message"]
        XCTAssertTrue(result.existsOrAppears(timeout: 3), "The confirmed add reports its result")
        XCTAssertEqual(result.label, "Needed again 1.")
        XCTAssertFalse(app.staticTexts.containing(NSPredicate(
            format: "label BEGINSWITH %@", "Saved to Catalog, but couldn’t add"
        )).firstMatch.exists)
        XCTAssertTrue(app.navigationBars["Catalog"].exists)
    }

    func testGroceryAddSearchesCatalogAndFocusesExistingNeedWithoutDuplicates() {
        let app = launchApp(named: "ShoppingGroceryCatalogChooserUITest")
        app.tabBars.buttons["Catalog"].tap()
        app.buttons["shopping.catalog.add"].tap()
        app.textFields["shopping.catalog.name"].typeText("Oat milk")
        app.buttons["shopping.catalog.save"].tap()
        app.tabBars.buttons["Groceries"].tap()

        openCatalogChooser(in: app)
        XCTAssertTrue(app.keyboards.firstMatch.existsOrAppears(timeout: 3))
        // Active native search hides the sheet toolbar until search is dismissed.
        let closeSearch = app.buttons["Close"]
        if closeSearch.exists {
            closeSearch.tap()
        } else {
            app.buttons["Cancel"].tap()
        }
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 3))
        XCTAssertTrue(app.buttons["shopping.grocery.catalogCancel"].existsOrAppears(timeout: 3))
        app.buttons["shopping.grocery.catalogCancel"].tap()
        XCTAssertTrue(app.navigationBars["Add to Groceries"].waitForNonExistence(timeout: 3))
        openCatalogChooser(in: app)
        XCTAssertTrue(app.keyboards.firstMatch.existsOrAppears(timeout: 3))
        app.typeText("Oat")
        XCTAssertEqual(app.searchFields["Search catalog"].value as? String, "Oat")
        let result = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND label CONTAINS %@",
            "shopping.grocery.catalogResult.", "Oat milk"
        )).firstMatch
        XCTAssertTrue(result.existsOrAppears(timeout: 2))
        result.tap()
        XCTAssertTrue(groceryRow(named: "Oat milk", in: app).existsOrAppears(timeout: 3))

        openCatalogChooser(in: app)
        XCTAssertTrue(app.keyboards.firstMatch.existsOrAppears(timeout: 3))
        app.typeText("Oat")
        XCTAssertEqual(app.searchFields["Search catalog"].value as? String, "Oat")
        XCTAssertTrue(result.existsOrAppears(timeout: 2))
        result.tap()
        XCTAssertTrue(app.navigationBars["Edit item"].existsOrAppears(timeout: 3))
        app.buttons["shopping.grocery.cancel"].tap()
        XCTAssertEqual(app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@", "shopping.grocery.row."
        )).count, 1)
    }

    func testGroceryAddResultsShowNeedStateBesideTheNameWithAnEditAffordance() {
        let app = launchApp(named: "ShoppingGroceryAddNeedStatesUITest", fixture: "catalogNeedStates")
        openCatalogChooser(in: app)
        closeCatalogSearch(in: app)

        // The label carries the trailing symbol's action, plus or pencil, and the value the caption lines.
        // Searching the catalog implies an item is saved there, so no row says "Saved in Catalog".
        assertCatalogResult("Add Apples", value: "Any store", in: app)
        assertCatalogResult("Add Basil", value: "Publix", in: app)
        assertCatalogResult("Edit Bananas", value: "Any store · On grocery list", in: app)
        assertCatalogResult("Edit Blueberries", value: "Costco · In cart", in: app)
        attachScreenshot(named: "Add to Groceries need states", app: app)
        // The state trails the name, so a needed item is no taller than the same unneeded item.
        XCTAssertEqual(catalogResult("Edit Bananas", in: app).frame.height,
                       catalogResult("Add Apples", in: app).frame.height, accuracy: 0.5)

        catalogResult("Edit Blueberries", in: app).tap()
        XCTAssertTrue(app.navigationBars["Edit item"].existsOrAppears(timeout: 3))
        XCTAssertEqual(app.textFields["shopping.grocery.name"].value as? String, "Blueberries")
    }

    func testGroceryAddNeedStateStaysReadableAtAccessibilitySize() {
        let app = launchApp(
            named: "ShoppingGroceryAddNeedStatesAXUITest", fixture: "catalogNeedStates",
            contentSize: "UICTContentSizeCategoryAccessibilityXXXL"
        )
        openCatalogChooser(in: app)
        closeCatalogSearch(in: app)

        let bananas = catalogResult("Edit Bananas", in: app)
        XCTAssertTrue(bananas.existsOrAppears(timeout: 2))
        XCTAssertEqual(bananas.value as? String, "Any store · On grocery list")
        XCTAssertTrue(bananas.isHittable)
        attachScreenshot(named: "Add to Groceries need states at accessibility text size", app: app)
    }

    func testGroceryAddNewPrefillsCatalogEditorAndOneTimeRemainsExplicit() {
        let app = launchApp(named: "ShoppingGroceryPrefillUITest")
        openCatalogChooser(in: app)
        XCTAssertFalse(app.buttons["shopping.grocery.catalogAddNew"].exists)
        searchFor("rice vinegar", in: app)
        let create = app.buttons["shopping.grocery.catalogAddNew"]
        XCTAssertTrue(create.existsOrAppears(timeout: 2))
        XCTAssertEqual(create.label, "Create “Rice vinegar”")
        create.tap()
        XCTAssertTrue(app.navigationBars["New catalog item"].existsOrAppears(timeout: 2))
        XCTAssertEqual(app.textFields["shopping.catalog.name"].value as? String, "Rice vinegar")
        app.buttons["shopping.catalog.saveAndAddToList"].tap()
        XCTAssertTrue(groceryRow(named: "Rice vinegar", in: app).existsOrAppears(timeout: 3))
        // The row shows behind the Add sheet while the editor and then the sheet close, so
        // reopening before the sheet is gone would type into the one still holding the search.
        XCTAssertTrue(app.navigationBars["Add to Groceries"].waitForNonExistence(timeout: 5))

        openCatalogChooser(in: app)
        searchFor("Birthday candles", in: app)
        app.buttons["shopping.grocery.addOneTime"].tap()
        XCTAssertTrue(app.navigationBars["Add item"].existsOrAppears(timeout: 3))
        XCTAssertEqual(app.textFields["shopping.grocery.name"].value as? String, "Birthday candles")
        XCTAssertEqual(app.switches["shopping.grocery.remembered"].value as? String, "0")
        app.buttons["shopping.grocery.save"].tap()
        XCTAssertTrue(groceryRow(named: "Birthday candles", in: app).existsOrAppears(timeout: 3))

        app.tabBars.buttons["Catalog"].tap()
        XCTAssertFalse(app.staticTexts["Birthday candles"].exists)
    }

    private func launchApp(named name: String, fixture: String? = nil, contentSize: String? = nil) -> XCUIApplication {
        let app = XCUIApplication()
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(name)-\(UUID().uuidString)", isDirectory: true)
        try! FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        app.launchEnvironment["SHOPPING_UI_TEST_STORE_PATH"] = directory
            .appendingPathComponent("\(directory.lastPathComponent).sqlite").path
        addTeardownBlock {
            app.terminate()
            try? FileManager.default.removeItem(at: directory)
        }
        if let fixture { app.launchEnvironment["SHOPPING_UI_TEST_FIXTURE"] = fixture }
        if let contentSize {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", contentSize]
        }
        app.launch()
        if fixture == nil { app.createFirstHomeForWorkflow() }
        XCTAssertTrue(app.navigationBars["Groceries"].existsOrAppears(timeout: 5))
        return app
    }

    private func openCatalogChooser(in app: XCUIApplication) {
        app.buttons["shopping.addGrocery"].tap()
        XCTAssertTrue(app.navigationBars["Add to Groceries"].existsOrAppears(timeout: 2))
        XCTAssertTrue(app.searchFields["Search catalog"].existsOrAppears(timeout: 2))
    }

    private func closeCatalogSearch(in app: XCUIApplication) {
        XCTAssertTrue(app.keyboards.firstMatch.existsOrAppears(timeout: 3))
        // The search field's own Close or Cancel, never the sheet's Cancel toolbar button.
        let closeSearch = app.buttons.matching(NSPredicate(
            format: "(label == 'Close' OR label == 'Cancel') AND identifier != 'shopping.grocery.catalogCancel'"
        )).firstMatch
        XCTAssertTrue(closeSearch.exists)
        closeSearch.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 3))
        XCTAssertTrue(app.navigationBars["Add to Groceries"].exists)
    }

    private func catalogResult(_ label: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND label == %@",
            "shopping.grocery.catalogResult.", label
        )).firstMatch
    }

    private func assertCatalogResult(
        _ label: String, value: String, in app: XCUIApplication,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        let result = catalogResult(label, in: app)
        XCTAssertTrue(result.existsOrAppears(timeout: 2), "Missing \(label)", file: file, line: line)
        XCTAssertEqual(result.value as? String, value, file: file, line: line)
    }

    private func attachScreenshot(named name: String, app: XCUIApplication) {
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    private func searchFor(_ text: String, in app: XCUIApplication) {
        let search = app.searchFields["Search catalog"]
        XCTAssertTrue(search.existsOrAppears(timeout: 2))
        search.tap()
        search.typeText(text)
    }

    private func groceryRow(named name: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND label CONTAINS %@",
            "shopping.grocery.row.", name
        )).firstMatch
    }

    private func replace(_ field: XCUIElement, with text: String) {
        field.tap()
        if let value = field.value as? String {
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: value.count))
        }
        field.typeText(text)
    }
}
