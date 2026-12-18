import XCTest

final class CategoryManagementUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    func testPeopleUseStoresSelectionControlsAndKeepAssignedPeopleOnDelete() {
        let app = launchPopulated()
        openSettings(in: app)
        app.buttons["Stores"].tap()
        XCTAssertTrue(app.buttons["shopping.stores.select"].existsOrAppears(timeout: 3))
        let selectSize = app.buttons["shopping.stores.select"].frame.size
        let addSize = app.buttons["shopping.stores.add"].frame.size
        app.navigationBars["Stores"].buttons.firstMatch.tap()
        app.buttons["People"].tap()
        let select = app.buttons["shopping.people.select"]
        XCTAssertTrue(select.existsOrAppears(timeout: 3))
        XCTAssertEqual(select.label, "Select")
        XCTAssertEqual(select.frame.height, selectSize.height, accuracy: 1)
        XCTAssertEqual(select.frame.width, selectSize.width, accuracy: 1)
        XCTAssertEqual(app.buttons["shopping.people.add"].frame.height, addSize.height, accuracy: 1)
        XCTAssertEqual(app.buttons["shopping.people.add"].frame.width, addSize.width, accuracy: 1)
        select.tap()
        let selectAll = app.buttons["shopping.people.selectAll"]
        XCTAssertTrue(selectAll.existsOrAppears(timeout: 3))
        XCTAssertTrue(app.buttons["shopping.people.done"].isHittable)
        XCTAssertFalse(app.buttons["shopping.people.add"].exists)
        selectAll.tap()
        XCTAssertEqual(selectAll.label, "Deselect All")
        selectAll.tap()
        XCTAssertEqual(selectAll.label, "Select All")
        app.buttons["shopping.people.done"].tap()
        XCTAssertTrue(select.existsOrAppears(timeout: 3))
        select.tap()
        selectAll.tap()
        app.buttons["shopping.people.batchDelete"].tap()
        let confirm = app.buttons.matching(NSPredicate(
            format: "label == %@ AND identifier != %@", "Delete", "shopping.people.batchDelete")).firstMatch
        XCTAssertTrue(confirm.existsOrAppears(timeout: 3))
        confirm.tap()
        XCTAssertTrue(app.alerts["Batch update complete"].existsOrAppears(timeout: 3))
        app.buttons["OK"].tap()
        XCTAssertTrue(app.staticTexts["Michael"].exists)
        XCTAssertTrue(app.staticTexts["Archived"].exists)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Normalized People selection after safe removal"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    func testCategoryCreateStagedRenameAndImmediateUndoableRemoval() {
        let app = XCUIApplication()
        let storePath = FileManager.default.temporaryDirectory
            .appendingPathComponent("ShoppingCategoryUITest-\(UUID().uuidString).sqlite").path
        app.launchEnvironment["SHOPPING_UI_TEST_STORE_PATH"] = storePath
        app.launch()
        app.createFirstHomeForWorkflow()
        XCTAssertTrue(app.tabBars.buttons["Settings"].existsOrAppears(timeout: 5))
        openSettings(in: app)
        app.buttons["Categories"].tap()
        XCTAssertTrue(app.navigationBars["Categories"].existsOrAppears(timeout: 3))
        app.buttons["shopping.categories.add"].tap()
        XCTAssertTrue(app.navigationBars["Add category"].existsOrAppears(timeout: 2))
        let name = app.textFields["shopping.categories.name"]
        XCTAssertTrue(app.keyboards.firstMatch.existsOrAppears(timeout: 2))
        name.typeText("Pantry")
        app.buttons["Save category"].tap()
        let pantry = categoryRow(named: "Pantry", in: app)
        XCTAssertTrue(pantry.existsOrAppears(timeout: 2))

        pantry.tap()
        XCTAssertTrue(app.navigationBars["Rename category"].existsOrAppears(timeout: 2))
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 2))
        replaceText(in: app.textFields["shopping.categories.name"], with: "Canceled category")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(pantry.existsOrAppears(timeout: 2))
        XCTAssertFalse(app.staticTexts["Canceled category"].exists)

        pantry.tap()
        replaceText(in: app.textFields["shopping.categories.name"], with: "Dry goods")
        app.buttons["Save category"].tap()
        let dryGoods = categoryRow(named: "Dry goods", in: app)
        XCTAssertTrue(dryGoods.existsOrAppears(timeout: 2))
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Category management"
        screenshot.lifetime = .keepAlways
        add(screenshot)

        dryGoods.swipeLeft()
        app.buttons["Delete"].tap()
        XCTAssertFalse(dryGoods.waitForExistence(timeout: 2))
        XCTAssertTrue(app.staticTexts["Dry goods deleted"].existsOrAppears(timeout: 2))
        app.buttons["shopping.categories.undoDelete"].tap()
        XCTAssertTrue(dryGoods.existsOrAppears(timeout: 2))
        dryGoods.swipeLeft()
        app.buttons["Delete"].tap()
        XCTAssertFalse(dryGoods.waitForExistence(timeout: 2))
        XCTAssertTrue(app.staticTexts["Dry goods deleted"].existsOrAppears(timeout: 2))
        XCTAssertTrue(app.buttons["shopping.categories.undoDelete"].waitForNonExistence(timeout: 12))

        app.terminate()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Settings"].existsOrAppears(timeout: 5))
        openSettings(in: app)
        app.buttons["Categories"].tap()
        XCTAssertTrue(app.navigationBars["Categories"].existsOrAppears(timeout: 3))
        XCTAssertFalse(app.buttons["shopping.categories.undoDelete"].exists)
        XCTAssertFalse(categoryRow(named: "Dry goods", in: app).exists)
    }

    func testCategoryMergeAndDeleteMigrationUseAnchoredDestinationMenus() {
        let app = launchPopulated()
        openSettings(in: app)
        app.buttons["Categories"].tap()
        XCTAssertTrue(app.navigationBars["Categories"].existsOrAppears(timeout: 3))

        enterSelectionMode(app, navigationTitle: "Categories", identifier: "shopping.categories.select")
        categoryRow(named: "Produce", in: app).tap()
        XCTAssertTrue(app.staticTexts["1 Selected"].existsOrAppears(timeout: 2))
        let merge = app.buttons["shopping.categories.merge"]
        XCTAssertTrue(merge.isEnabled)
        tapVisibleControlWithoutAXScroll(merge, in: app)
        mergeDestination(named: "Pantry", in: app).tap()
        XCTAssertTrue(app.staticTexts["Produce merged into Pantry"].existsOrAppears(timeout: 3))
        XCTAssertTrue(categoryRow(named: "Produce", in: app).waitForNonExistence(timeout: 3))
        app.buttons["shopping.categories.undoDelete"].tap()
        XCTAssertTrue(categoryRow(named: "Produce", in: app).existsOrAppears(timeout: 3))

        let produce = categoryRow(named: "Produce", in: app)
        produce.swipeLeft()
        app.buttons["Delete"].tap()
        XCTAssertTrue(app.buttons["Uncategorized"].existsOrAppears(timeout: 2))
        deleteDestination(named: "Pantry", in: app).tap()
        XCTAssertTrue(app.staticTexts["Produce merged into Pantry"].existsOrAppears(timeout: 3))
        XCTAssertTrue(produce.waitForNonExistence(timeout: 3))
    }

    func testCategorySelectionDeleteRequiresOneSourceAndOffersMigrationWithoutConfirmation() {
        let app = launchPopulated()
        openSettings(in: app)
        app.buttons["Categories"].tap()
        XCTAssertTrue(app.navigationBars["Categories"].existsOrAppears(timeout: 3))
        enterSelectionMode(app, navigationTitle: "Categories", identifier: "shopping.categories.select")
        app.buttons["shopping.categories.selectAll"].tap()
        assertSelectedCountIsVisible(app)
        XCTAssertEqual(app.buttons["shopping.categories.selectAll"].label, "Deselect All")
        app.buttons["shopping.categories.selectAll"].tap()
        XCTAssertTrue(app.staticTexts["0 Selected"].existsOrAppears(timeout: 2))
        XCTAssertFalse(app.buttons["shopping.categories.batchDelete"].isEnabled)
        app.buttons["shopping.categories.selectAll"].tap()
        var delete = app.buttons["shopping.categories.batchDelete"]
        XCTAssertFalse(delete.isEnabled)
        app.buttons["shopping.categories.selectAll"].tap()
        categoryRow(named: "Produce", in: app).tap()
        XCTAssertTrue(app.staticTexts["1 Selected"].existsOrAppears(timeout: 2))
        delete = app.buttons["shopping.categories.batchDelete"]
        XCTAssertTrue(delete.isEnabled)
        tapVisibleControlWithoutAXScroll(delete, in: app)
        XCTAssertFalse(app.sheets["Delete selected categories?"].exists)
        XCTAssertTrue(app.buttons["Uncategorized"].existsOrAppears(timeout: 2))
        deleteDestination(named: "Pantry", in: app).tap()
        XCTAssertTrue(app.staticTexts["Produce merged into Pantry"].existsOrAppears(timeout: 3))
    }

    /// A store a catalog item still uses is archived, not deleted; the alert says so plainly.
    func testDeletingAnInUseStoreAsksToArchiveIt() {
        let app = launchPopulated()
        openSettings(in: app)
        app.buttons["Stores"].tap()
        XCTAssertTrue(app.navigationBars["Stores"].existsOrAppears(timeout: 3))
        let costco = app.buttons["Costco"]
        XCTAssertTrue(costco.existsOrAppears(timeout: 3))
        costco.swipeLeft()
        let delete = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@", "shopping.stores.delete.")).firstMatch
        XCTAssertTrue(delete.existsOrAppears(timeout: 2))
        delete.tap()

        let alert = app.alerts["Archive Costco?"]
        XCTAssertTrue(alert.existsOrAppears(timeout: 3))
        XCTAssertTrue(alert.buttons["Archive store"].exists)
        XCTAssertFalse(alert.buttons["Delete store"].exists)
        alert.buttons["Cancel"].tap()
        XCTAssertTrue(costco.exists)
    }

    func testStoreAndCatalogBatchActionsReflectSelectedState() {
        let app = launchPopulated()
        openSettings(in: app)
        app.buttons["Stores"].tap()
        XCTAssertTrue(app.navigationBars["Stores"].existsOrAppears(timeout: 3))
        enterSelectionMode(app, navigationTitle: "Stores", identifier: "shopping.stores.select")
        app.buttons["shopping.stores.selectAll"].tap()
        assertSelectedCountIsVisible(app)
        XCTAssertTrue(app.buttons["shopping.stores.batchArchive"].existsOrAppears(timeout: 2))
        XCTAssertTrue(app.buttons["shopping.stores.batchDelete"].exists)
        XCTAssertFalse(app.buttons["Move"].exists)
        app.buttons["shopping.stores.batchArchive"].tap()
        XCTAssertFalse(app.sheets["Archive selected stores?"].exists)
        XCTAssertTrue(app.alerts["Batch update complete"].existsOrAppears(timeout: 3))
        app.alerts.buttons["OK"].tap()

        enterSelectionMode(app, navigationTitle: "Stores", identifier: "shopping.stores.select")
        app.buttons["shopping.stores.selectAll"].tap()
        XCTAssertTrue(app.buttons["shopping.stores.batchRestore"].existsOrAppears(timeout: 2))
        XCTAssertFalse(app.buttons["shopping.stores.batchArchive"].isEnabled)
        app.buttons["shopping.stores.batchRestore"].tap()
        XCTAssertFalse(app.sheets["Restore selected stores?"].exists)
        XCTAssertTrue(app.alerts["Batch update complete"].existsOrAppears(timeout: 3))
        app.alerts.buttons["OK"].tap()

        app.navigationBars["Stores"].buttons.firstMatch.tap()
        app.tabBars.buttons["Catalog"].tap()
        XCTAssertTrue(app.navigationBars["Catalog"].existsOrAppears(timeout: 3))
        enterSelectionMode(app, navigationTitle: "Catalog", identifier: "shopping.catalog.select")
        XCTAssertFalse(app.buttons["Add Bananas to list"].exists)
        app.buttons["shopping.catalog.selectAll"].tap()
        assertSelectedCountIsVisible(app)
        XCTAssertTrue(app.buttons["shopping.catalog.batchAdd"].existsOrAppears(timeout: 2))
        XCTAssertTrue(app.buttons["shopping.catalog.batchArchive"].exists)
        XCTAssertTrue(app.buttons["shopping.catalog.batchDelete"].exists)
        app.buttons["shopping.catalog.batchAdd"].tap()
        let addConfirmation = app.sheets["Add selected items to list?"]
        XCTAssertTrue(addConfirmation.existsOrAppears(timeout: 2))
        XCTAssertTrue(addConfirmation.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@", "in the cart will be needed again")
        ).firstMatch.exists)
        addConfirmation.buttons["Add to list"].tap()
        let feedback = app.staticTexts["shopping.feedback.message"]
        XCTAssertTrue(feedback.existsOrAppears(timeout: 3))
        XCTAssertTrue(feedback.label.contains("Needed again 1"))
    }

    func testCatalogSwipeRemovesExistingNeedAndAddsAgainWithoutLeavingCatalog() {
        let app = launchPopulated()
        app.tabBars.buttons["Catalog"].tap()
        XCTAssertTrue(app.navigationBars["Catalog"].existsOrAppears(timeout: 3))
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Bananas")).firstMatch
        XCTAssertTrue(row.existsOrAppears(timeout: 3))
        let rowID = row.identifier
        let itemID = rowID.replacingOccurrences(of: "shopping.catalog.item.", with: "")
        row.swipeLeft()
        let remove = app.buttons["shopping.catalog.removeFromList.\(itemID)"]
        XCTAssertTrue(remove.existsOrAppears(timeout: 3))
        XCTAssertFalse(app.buttons["shopping.catalog.addToList.\(itemID)"].exists)
        remove.tap()
        XCTAssertTrue(app.tabBars.buttons["Catalog"].isSelected)
        XCTAssertFalse(app.navigationBars["Edit item"].exists)
        XCTAssertTrue(app.buttons[rowID].exists)
        let undo = app.buttons["shopping.catalog.undoRemove"]
        XCTAssertTrue(undo.existsOrAppears(timeout: 3))
        undo.tap()
        app.buttons[rowID].swipeLeft()
        XCTAssertTrue(remove.existsOrAppears(timeout: 3))
        remove.tap()

        app.terminate()
        app.launchEnvironment.removeValue(forKey: "SHOPPING_UI_TEST_FIXTURE")
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Catalog"].existsOrAppears(timeout: 5))
        app.tabBars.buttons["Catalog"].tap()
        XCTAssertTrue(app.buttons[rowID].existsOrAppears(timeout: 3))
        app.buttons[rowID].swipeLeft()
        let addToList = app.buttons["shopping.catalog.addToList.\(itemID)"]
        XCTAssertTrue(addToList.existsOrAppears(timeout: 3))
        XCTAssertFalse(remove.exists)
        addToList.tap()
        XCTAssertTrue(app.tabBars.buttons["Catalog"].isSelected)
        XCTAssertFalse(app.navigationBars["Edit item"].exists)
        app.buttons[rowID].swipeLeft()
        XCTAssertTrue(remove.existsOrAppears(timeout: 3))

        // Carted legacy demand is still on the list: remove it rather than opening Need again.
        let carted = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Strawberries")).firstMatch
        XCTAssertTrue(carted.existsOrAppears(timeout: 3))
        carted.swipeLeft()
        let cartedItemID = carted.identifier.replacingOccurrences(of: "shopping.catalog.item.", with: "")
        let removeCarted = app.buttons["shopping.catalog.removeFromList.\(cartedItemID)"]
        XCTAssertTrue(removeCarted.existsOrAppears(timeout: 3))
        removeCarted.tap()
        XCTAssertFalse(app.sheets["Need Strawberries again?"].exists)
        XCTAssertTrue(app.tabBars.buttons["Catalog"].isSelected)
    }

    func testSelectionControlsStayVisibleAtAccessibilityTextSize() {
        let app = launchPopulated(accessibilitySize: true)

        openSettings(in: app)
        app.buttons["Categories"].tap()
        enterSelectionMode(app, navigationTitle: "Categories", identifier: "shopping.categories.select")
        app.buttons["shopping.categories.selectAll"].tap()
        XCTAssertTrue(app.buttons["shopping.categories.batchDelete"].isHittable)
        app.buttons["Done"].tap()

        app.navigationBars["Categories"].buttons.firstMatch.tap()
        app.buttons["Stores"].tap()
        enterSelectionMode(app, navigationTitle: "Stores", identifier: "shopping.stores.select")
        app.buttons["shopping.stores.selectAll"].tap()
        XCTAssertTrue(app.buttons["shopping.stores.batchArchive"].isHittable)
        XCTAssertTrue(app.buttons["shopping.stores.batchDelete"].isHittable)
        app.buttons["Done"].tap()

        app.navigationBars["Stores"].buttons.firstMatch.tap()
        app.tabBars.buttons["Catalog"].tap()
        enterSelectionMode(app, navigationTitle: "Catalog", identifier: "shopping.catalog.select")
        app.buttons["shopping.catalog.selectAll"].tap()
        XCTAssertTrue(app.buttons["shopping.catalog.batchAdd"].isHittable)
        XCTAssertTrue(app.buttons["shopping.catalog.batchDelete"].isHittable)
    }

    func testTouchAndHoldOffersSelectThenKeepsNativeMultiSelection() {
        let app = launchPopulated()

        openSettings(in: app)
        app.buttons["Categories"].tap()
        categoryRow(named: "Produce", in: app).press(forDuration: 0.7)
        app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "shopping.categories.contextSelect.")
        ).firstMatch.tap()
        XCTAssertTrue(app.staticTexts["1 Selected"].existsOrAppears(timeout: 2))
        XCTAssertTrue(app.buttons["shopping.categories.batchEdit"].isEnabled)
        categoryRow(named: "Pantry", in: app).tap()
        XCTAssertTrue(app.staticTexts["2 Selected"].existsOrAppears(timeout: 2))
        XCTAssertFalse(app.buttons["shopping.categories.batchEdit"].isEnabled)
        XCTAssertFalse(app.buttons["shopping.categories.batchDelete"].isEnabled)
        app.buttons["Done"].tap()

        app.navigationBars["Categories"].buttons.firstMatch.tap()
        app.buttons["Stores"].tap()
        storeRow(named: "Costco", in: app).press(forDuration: 0.7)
        app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "shopping.stores.contextSelect.")
        ).firstMatch.tap()
        XCTAssertTrue(app.staticTexts["1 Selected"].existsOrAppears(timeout: 2))
        XCTAssertTrue(app.buttons["shopping.stores.batchEdit"].isEnabled)
        app.buttons["Done"].tap()

        app.navigationBars["Stores"].buttons.firstMatch.tap()
        app.tabBars.buttons["Catalog"].tap()
        app.staticTexts["Chipotles in adobo"].press(forDuration: 0.7)
        app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "shopping.catalog.contextSelect.")
        ).firstMatch.tap()
        XCTAssertTrue(app.staticTexts["1 Selected"].existsOrAppears(timeout: 2))
        let granola = app.staticTexts["Granola"]
        XCTAssertTrue(granola.existsOrAppears(timeout: 2))
        if !granola.isHittable { app.swipeUp() }
        XCTAssertTrue(waitForHittable(granola))
        granola.tap()
        XCTAssertTrue(app.staticTexts["2 Selected"].existsOrAppears(timeout: 2))
        XCTAssertTrue(app.buttons["shopping.catalog.batchAdd"].isEnabled)
        XCTAssertTrue(app.buttons["shopping.catalog.batchArchive"].isEnabled)
        XCTAssertTrue(app.buttons["shopping.catalog.batchDelete"].isEnabled)
    }

    private func launchPopulated(accessibilitySize: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["SHOPPING_UI_TEST_STORE_PATH"] = FileManager.default.temporaryDirectory
            .appendingPathComponent("ShoppingBatchUITest-\(UUID().uuidString).sqlite").path
        app.launchEnvironment["SHOPPING_UI_TEST_FIXTURE"] = "populated"
        if accessibilitySize {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        }
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Settings"].existsOrAppears(timeout: 5))
        return app
    }

    private func openSettings(in app: XCUIApplication) {
        let settings = app.tabBars.buttons["Settings"]
        XCTAssertTrue(settings.existsOrAppears(timeout: 5))
        let ready = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in settings.isHittable && settings.isEnabled },
            object: settings
        )
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 5), .completed)
        settings.tap()
        XCTAssertTrue(app.navigationBars["Settings"].existsOrAppears(timeout: 5))
    }

    private func enterSelectionMode(_ app: XCUIApplication, navigationTitle: String, identifier: String) {
        let select = app.buttons[identifier]
        XCTAssertTrue(select.existsOrAppears(timeout: 2), "Select must be visible in \(navigationTitle)")
        XCTAssertTrue(select.isHittable, "Select must not be hidden in an overflow menu")
        select.tap()
        XCTAssertTrue(app.buttons["Select All"].existsOrAppears(timeout: 2))
    }

    /// The list cell for a category, in or out of selection mode. The row's own element type
    /// is not stable across iOS releases (iOS 27.2 exposes a selectable row as one button, not
    /// a static text), so the query anchors on the cell that holds the category's name.
    private func categoryRow(named name: String, in app: XCUIApplication) -> XCUIElement {
        app.cells.containing(NSPredicate(format: "label == %@", name)).firstMatch
    }

    /// A destination in the selection bar's Merge Into menu. On iOS 27.2 a selectable row is a
    /// button with the same label, so the label alone does not tell the menu item from the row.
    private func mergeDestination(named name: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND label == %@", "shopping.categories.mergeDestination.", name
        )).firstMatch
    }

    /// A destination under "Move items to" in a Delete menu. On iOS 27.2 identifiers set on buttons
    /// inside a menu Section don't reach the menu items, so the query looks only in the menu that
    /// shows that header.
    private func deleteDestination(named name: String, in app: XCUIApplication) -> XCUIElement {
        app.collectionViews.containing(NSPredicate(format: "label == %@", "Move items to"))
            .buttons.matching(NSPredicate(format: "label == %@", name)).firstMatch
    }

    private func storeRow(named name: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
    }

    private func assertSelectedCountIsVisible(_ app: XCUIApplication) {
        let selectedTitle = app.staticTexts.matching(
            NSPredicate(format: "label ENDSWITH %@ AND label != %@", " Selected", "0 Selected")
        ).firstMatch
        XCTAssertTrue(selectedTitle.existsOrAppears(timeout: 2))
    }

    private func waitForHittable(_ element: XCUIElement, timeout: TimeInterval = 2) -> Bool {
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "isHittable == true"), object: element
        )
        return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
    }

    private func tapVisibleControlWithoutAXScroll(_ element: XCUIElement, in app: XCUIApplication) {
        XCTAssertTrue(element.existsOrAppears(timeout: 2))
        let frame = element.frame
        XCTAssertTrue(usable(frame) && app.frame.contains(CGPoint(x: frame.midX, y: frame.midY)))
        app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: frame.midX, dy: frame.midY))
            .tap()
    }

    private func usable(_ frame: CGRect) -> Bool {
        !frame.isNull && !frame.isEmpty
            && frame.minX.isFinite && frame.minY.isFinite
            && frame.maxX.isFinite && frame.maxY.isFinite
    }

    private func replaceText(in field: XCUIElement, with text: String) {
        field.tap()
        field.typeKey("a", modifierFlags: .command)
        field.typeKey(.delete, modifierFlags: [])
        field.typeText(text)
    }
}
