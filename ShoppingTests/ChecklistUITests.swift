import XCTest

final class ChecklistUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    func testStoreListShareCanCancelAndReopenWithoutChangingGroceries() {
        let app = launchApp(fixture: "populated")
        let share = app.buttons["shopping.grocery.shareStore"]
        XCTAssertFalse(share.exists, "Choose a store before sharing its list")
        selectStore("Costco", app: app)
        XCTAssertTrue(share.existsOrAppears(timeout: 3))
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: share)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 5), .completed)
        XCTAssertTrue(share.isEnabled)
        XCTAssertTrue(share.label.contains("Costco"))
        for _ in 0..<2 {
            XCTAssertTrue(share.isHittable)
            share.tap()
            let close = app.buttons["Close"]
            XCTAssertTrue(close.existsOrAppears(timeout: 5))
            XCTAssertTrue(close.waitUntilSettled(timeout: 5))
            attachScreenshot("Store list native share sheet", app: app)
            close.tap()
            XCTAssertTrue(close.waitForNonExistence(timeout: 5))
            XCTAssertTrue(app.navigationBars["Groceries"].existsOrAppears(timeout: 3))
            XCTAssertTrue(row("Bananas", app: app).exists)
            XCTAssertTrue(row("Granola", app: app).exists)
            XCTAssertTrue(cartedLink(count: 1, app: app).exists)
        }
    }

    func testStoreListSharingIgnoresEmptyFilteredViewAndDisablesWhenAllItemsAreCarted() {
        let app = launchApp(fixture: "populated")
        selectStore("Costco", app: app)
        let share = app.buttons["shopping.grocery.shareStore"]
        XCTAssertTrue(share.existsOrAppears(timeout: 3))
        // Native active search hides the toolbar. Search independence is owned
        // by GroceryNavigationStateTests; this UI boundary uses category/urgency.
        app.buttons["shopping.filters"].tap()
        XCTAssertTrue(app.navigationBars["Filters"].existsOrAppears(timeout: 3))
        setSwitch(app.switches["Urgent only"], on: true, app: app)
        app.buttons["Produce"].tap()
        app.navigationBars["Filters"].buttons["Done"].tap()
        XCTAssertTrue(app.navigationBars["Filters"].waitForNonExistence(timeout: 3))
        XCTAssertTrue(row("Bananas", app: app).waitForNonExistence(timeout: 5))
        XCTAssertTrue(row("Granola", app: app).waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["No matching groceries"].existsOrAppears(timeout: 3))
        XCTAssertTrue(share.existsOrAppears(timeout: 3))
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: share)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 5), .completed)
        XCTAssertTrue(share.isHittable)
        share.tap()
        let close = app.buttons["Close"]
        XCTAssertTrue(close.existsOrAppears(timeout: 5))
        close.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 5))
        app.buttons["Remove Urgent filter"].tap()
        app.buttons["Remove Produce filter"].tap()
        XCTAssertTrue(row("Bananas", app: app).existsOrAppears(timeout: 5))
        cart("Bananas", app: app)
        cart("Granola", app: app)
        cart("Dinner rolls", app: app)
        let empty = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == false"), object: share)
        XCTAssertEqual(XCTWaiter.wait(for: [empty], timeout: 5), .completed)
        XCTAssertTrue(share.exists)
        XCTAssertFalse(share.isEnabled)
        attachScreenshot("Empty store list sharing disabled", app: app)
    }

    func testSwipeRemovalSupportsUndoAndRelaunchRecoveryWithoutConfirmation() {
        let app = launchApp(fixture: "populated")
        let grocery = row("Granola", app: app)
        reveal(grocery, app: app)
        revealSwipeAction("Remove", for: grocery, app: app)
        app.buttons["Remove"].tap()
        XCTAssertFalse(app.alerts.buttons["shopping.checklist.confirmRemove"].exists)
        XCTAssertTrue(app.buttons["shopping.grocery.undoRemove"].existsOrAppears(timeout: 3))
        XCTAssertFalse(grocery.exists)
        app.buttons["shopping.grocery.undoRemove"].tap()
        XCTAssertTrue(grocery.existsOrAppears(timeout: 3))
        reveal(grocery, app: app)
        revealSwipeAction("Remove", for: grocery, app: app)
        app.buttons["Remove"].tap()
        XCTAssertTrue(app.buttons["shopping.grocery.undoRemove"].existsOrAppears(timeout: 3))
        app.terminate()
        app.launchEnvironment.removeValue(forKey: "SHOPPING_UI_TEST_FIXTURE")
        app.launch()
        XCTAssertTrue(app.navigationBars["Groceries"].existsOrAppears(timeout: 5))
        XCTAssertFalse(grocery.exists)
        XCTAssertTrue(app.buttons["Recently cleared"].existsOrAppears(timeout: 3))
        app.buttons["Recently cleared"].tap()
        let restore = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@", "shopping.recovery.restore."
        )).firstMatch
        XCTAssertTrue(restore.existsOrAppears(timeout: 3))
        XCTAssertGreaterThanOrEqual(restore.frame.height, 44)
        XCTAssertTrue(restore.label.contains("Restore cleared groceries"))
        let window = app.windows.firstMatch.frame
        XCTAssertGreaterThanOrEqual(restore.frame.minX - window.minX, 16)
        XCTAssertGreaterThanOrEqual(window.maxX - restore.frame.maxX, 16)
        restore.tap()
        app.navigationBars["Recently cleared"].buttons.firstMatch.tap()
        XCTAssertTrue(grocery.existsOrAppears(timeout: 3))
        app.tabBars.buttons["Catalog"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND label CONTAINS %@",
            "shopping.catalog.item.", "Granola"
        )).firstMatch.existsOrAppears(timeout: 3))
    }

    func testSwipeRemovalInCartSupportsImmediateUndo() {
        let app = launchApp(fixture: "populated")
        cartedLink(count: 1, app: app).tap()
        let grocery = row("Strawberries", app: app)
        XCTAssertTrue(grocery.existsOrAppears(timeout: 3))
        revealSwipeAction("Remove", for: grocery, app: app)
        app.buttons["Remove"].tap()
        XCTAssertFalse(app.alerts.buttons["shopping.checklist.confirmRemove"].exists)
        XCTAssertTrue(app.buttons["shopping.grocery.undoRemove"].existsOrAppears(timeout: 3))
        XCTAssertFalse(grocery.exists)
        app.buttons["shopping.grocery.undoRemove"].tap()
        XCTAssertTrue(grocery.existsOrAppears(timeout: 3))
        // SHOPPING-391: Undo reports what it restored.
        XCTAssertTrue(app.staticTexts["Restored 1 item"].existsOrAppears(timeout: 3))
    }

    /// The legacy cart never shows "Nothing in cart" before its read finishes (SHOPPING-319).
    func testSlowedCartLoadShowsLoadingInsteadOfNothingInCart() {
        let app = launchApp(fixture: "populated", projectionDelayMS: 2000)
        XCTAssertTrue(cartedLink(count: 1, app: app).existsOrAppears(timeout: 10))
        cartedLink(count: 1, app: app).tap()
        XCTAssertTrue(app.navigationBars["In cart"].existsOrAppears(timeout: 3))
        let loading = app.descendants(matching: .any)["shopping.cart.loading"]
        XCTAssertTrue(loading.existsOrAppears(timeout: 3))
        XCTAssertFalse(app.staticTexts["Nothing in cart"].exists)
        let grocery = row("Strawberries", app: app)
        XCTAssertTrue(grocery.existsOrAppears(timeout: 10))
        XCTAssertFalse(loading.exists)
        XCTAssertFalse(app.staticTexts["Nothing in cart"].exists)
    }

    func testEditorRemovalInCartKeepsUndoVisible() {
        let app = launchApp(fixture: "populated")
        cartedLink(count: 1, app: app).tap()
        let grocery = row("Strawberries", app: app)
        XCTAssertTrue(grocery.existsOrAppears(timeout: 3))
        grocery.tap()
        XCTAssertTrue(app.navigationBars["Edit item"].existsOrAppears(timeout: 2))
        let remove = app.buttons["shopping.grocery.remove"]
        reveal(remove, app: app)
        remove.tap()

        let undo = app.buttons["shopping.grocery.undoRemove"]
        XCTAssertTrue(undo.existsOrAppears(timeout: 3))
        XCTAssertFalse(grocery.exists)
        undo.tap()
        XCTAssertTrue(grocery.existsOrAppears(timeout: 3))
    }

    func testRapidRemovalsKeepEachUndoAvailable() {
        let app = launchApp(fixture: "populated")
        for name in ["Granola", "Bananas"] {
            let grocery = row(name, app: app)
            revealSwipeAction("Remove", for: grocery, app: app)
            app.buttons["Remove"].tap()
            XCTAssertFalse(grocery.exists)
        }

        let undos = app.buttons.matching(identifier: "shopping.grocery.undoRemove")
        XCTAssertEqual(undos.count, 2)
        undos.firstMatch.tap()
        XCTAssertEqual(undos.count, 1)
        undos.firstMatch.tap()
        XCTAssertTrue(row("Granola", app: app).existsOrAppears(timeout: 3))
        XCTAssertTrue(row("Bananas", app: app).existsOrAppears(timeout: 3))
    }

    func testCatalogSwipeArchiveAndRestorePreserveCurrentGrocery() {
        let app = launchApp(fixture: "populated")
        app.tabBars.buttons["Catalog"].tap()
        let item = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND label CONTAINS %@",
            "shopping.catalog.item.", "Bananas"
        )).firstMatch
        XCTAssertTrue(item.existsOrAppears(timeout: 3))
        revealSwipeAction("Archive", for: item, app: app)
        app.buttons["Archive"].tap()
        XCTAssertFalse(item.exists)
        app.tabBars.buttons["Groceries"].tap()
        XCTAssertTrue(row("Bananas", app: app).exists)
        app.tabBars.buttons["Catalog"].tap()
        app.buttons["shopping.catalog.filters"].tap()
        XCTAssertTrue(app.navigationBars["Catalog filters"].existsOrAppears(timeout: 2))
        let archived = app.buttons["shopping.catalog.archived"]
        reveal(archived, app: app)
        archived.tap()
        app.buttons["Done"].tap()
        XCTAssertTrue(item.existsOrAppears(timeout: 3))
        revealSwipeAction("Restore", for: item, app: app)
        app.buttons["Restore"].tap()
        XCTAssertFalse(item.exists)
        app.buttons["Remove filter: Archived"].tap()
        XCTAssertTrue(item.existsOrAppears(timeout: 3))
        XCTAssertTrue(item.label.contains("Any store"))
    }

    func testCartInheritsGroceryScopeAndCheckoutCapturesVisibleItems() {
        let app = launchApp(fixture: "populated")
        selectStore("Publix", app: app)
        XCTAssertTrue(cartedLink(count: 0, app: app).existsOrAppears(timeout: 2))
        cart("Birthday candles", app: app)
        cart("Chipotles in adobo", app: app)
        reveal(cartedLink(count: 2, app: app), app: app, upwards: false)
        cartedLink(count: 2, app: app).tap()
        XCTAssertTrue(app.navigationBars["In cart"].existsOrAppears(timeout: 2))
        assertStoreMenuIsUnique(in: app)
        XCTAssertEqual(app.buttons["shopping.store.menu"].label, "Publix")
        XCTAssertTrue(app.buttons["shopping.filters"].exists)
        XCTAssertTrue(row("Birthday candles", app: app).exists)
        XCTAssertTrue(row("Chipotles in adobo", app: app).exists)
        XCTAssertFalse(row("Strawberries", app: app).exists)

        XCTAssertTrue(app.staticTexts["Chipotles in adobo moved to In cart."].waitForNonExistence(timeout: 5))
        openCheckout(app: app)
        XCTAssertTrue(app.buttons["shopping.checkout.confirm"].label.contains("2"))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Birthday candles")).firstMatch.exists)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Chipotles in adobo")).firstMatch.exists)
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Strawberries")).firstMatch.exists)
        attachScreenshot("Filtered cart checkout preview", app: app)
        app.buttons["shopping.checkout.cancel"].tap()
        XCTAssertTrue(row("Birthday candles", app: app).existsOrAppears(timeout: 2))
        XCTAssertTrue(row("Chipotles in adobo", app: app).exists)

        openCheckout(app: app)
        app.buttons["shopping.checkout.confirm"].tap()
        let undo = app.buttons["shopping.checkout.undo"]
        XCTAssertTrue(undo.existsOrAppears(timeout: 3))
        XCTAssertFalse(row("Birthday candles", app: app).exists)
        XCTAssertFalse(row("Chipotles in adobo", app: app).exists)
        undo.tap()
        XCTAssertTrue(row("Birthday candles", app: app).existsOrAppears(timeout: 3))
        reveal(row("Chipotles in adobo", app: app), app: app)
        app.buttons["shopping.store.clear"].tap()
        reveal(row("Strawberries", app: app), app: app)
        XCTAssertTrue(row("Strawberries", app: app).exists)
        app.navigationBars["In cart"].buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Groceries"].existsOrAppears(timeout: 2))
        assertStoreMenuIsUnique(in: app)
        XCTAssertEqual(app.buttons["shopping.store.menu"].label, "Choose store")
        XCTAssertFalse(app.buttons["Delete all groceries"].exists)
    }

    func testOneTimeClearRecoverySurvivesRelaunchWithoutRemembering() {
        let app = launchApp()
        app.buttons["shopping.addGrocery"].tap()
        XCTAssertTrue(app.navigationBars["Add to Groceries"].existsOrAppears(timeout: 2))
        let addOneTime = app.buttons["shopping.grocery.addOneTime"]
        reveal(addOneTime, app: app)
        XCTAssertTrue(addOneTime.existsOrAppears(timeout: 2))
        addOneTime.tap()
        let name = app.textFields["shopping.grocery.name"]
        XCTAssertTrue(name.existsOrAppears(timeout: 2))
        name.tap()
        name.typeText("Weekend ice")
        setSwitch(app.switches["shopping.grocery.remembered"], on: false, app: app)
        let anyStore = app.buttons["shopping.purchase.anyStore"]
        reveal(anyStore, app: app)
        if anyStore.value as? String != "Selected" { anyStore.tap() }
        app.buttons["shopping.grocery.save"].tap()
        cart("Weekend ice", app: app)
        cartedLink(count: 1, app: app).tap()
        XCTAssertTrue(app.navigationBars["In cart"].existsOrAppears(timeout: 2))
        // The cart toast can obscure Checkout even when XCTest reports it as hittable.
        XCTAssertTrue(app.staticTexts["Weekend ice moved to In cart."].waitForNonExistence(timeout: 5))
        openCheckout(app: app)
        app.buttons["shopping.checkout.confirm"].tap()
        XCTAssertTrue(app.buttons["shopping.checkout.undo"].existsOrAppears(timeout: 3))

        app.terminate()
        app.launch()
        app.buttons["Recently cleared"].tap()
        let restore = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@", "shopping.recovery.restore."
        )).firstMatch
        XCTAssertTrue(restore.existsOrAppears(timeout: 3))
        restore.tap()
        app.navigationBars["Recently cleared"].buttons.firstMatch.tap()
        XCTAssertTrue(cartedLink(count: 1, app: app).existsOrAppears(timeout: 3))
        cartedLink(count: 1, app: app).tap()
        XCTAssertTrue(row("Weekend ice", app: app).existsOrAppears(timeout: 2))
        uncart("Weekend ice", app: app)
        app.navigationBars["In cart"].buttons.firstMatch.tap()
        XCTAssertTrue(row("Weekend ice", app: app).existsOrAppears(timeout: 3))
        app.tabBars.buttons["Catalog"].tap()
        XCTAssertTrue(app.staticTexts["No remembered items"].existsOrAppears(timeout: 2))
        XCTAssertFalse(app.staticTexts["Weekend ice"].exists)
    }

    func testQuickQuantityAndUncartPreserveUrgencyNotesAndPersist() {
        let app = launchApp(fixture: "populated")
        selectStore("Costco", app: app)
        let granola = row("Granola", app: app)
        reveal(granola, app: app)
        granola.tap()
        let quantity = app.textFields["shopping.grocery.quantity"]
        reveal(quantity, app: app)
        XCTAssertTrue(quantity.existsOrAppears(timeout: 2))
        XCTAssertEqual(quantity.value as? String, "Optional")
        quantity.replaceText(with: "2")
        app.buttons["shopping.grocery.save"].tap()
        XCTAssertTrue(app.navigationBars["Groceries"].existsOrAppears(timeout: 2))
        cart("Granola", app: app)
        reveal(cartedLink(count: 2, app: app), app: app, upwards: false)
        cartedLink(count: 2, app: app).tap()
        uncart("Granola", app: app)
        app.navigationBars["In cart"].buttons.firstMatch.tap()
        reveal(row("Granola", app: app), app: app)

        app.terminate()
        // A populated fixture is created once; the relaunch must reopen its saved store.
        app.launchEnvironment.removeValue(forKey: "SHOPPING_UI_TEST_FIXTURE")
        app.launch()
        selectStore("Costco", app: app)
        reveal(row("Granola", app: app), app: app)
        row("Granola", app: app).tap()
        XCTAssertTrue(app.navigationBars["Edit item"].existsOrAppears(timeout: 2))
        XCTAssertEqual(app.textFields["shopping.grocery.quantity"].value as? String, "2")
        XCTAssertEqual(app.textFields["shopping.grocery.purchaseNotes"].value as? String, "Low sugar")
        XCTAssertEqual(app.switches["shopping.grocery.urgency"].value as? String, "1")
    }

    func testGroceryCartAndCheckoutUseCategoryOrder() throws {
        let app = launchApp(fixture: "populated")
        var names = groceryRowLabels(app: app)
        XCTAssertLessThan(
            try XCTUnwrap(names.firstIndex { $0.contains("Bananas") }),
            try XCTUnwrap(names.firstIndex { $0.contains("Granola") })
        )
        XCTAssertLessThan(
            try XCTUnwrap(names.firstIndex { $0.contains("Granola") }),
            try XCTUnwrap(names.firstIndex { $0.contains("Chipotles in adobo") })
        )

        selectStore("Costco", app: app)
        XCTAssertTrue(row("Dinner rolls", app: app).existsOrAppears(timeout: 2))
        names = groceryRowLabels(app: app)
        XCTAssertLessThan(
            try XCTUnwrap(names.firstIndex { $0.contains("Granola") }),
            try XCTUnwrap(names.firstIndex { $0.contains("Dinner rolls") })
        )

        // Keep the same within-category and cross-category proof across all three screens.
        cart("Bananas", app: app)
        cart("Granola", app: app)
        let carted = cartedLink(count: 3, app: app)
        reveal(carted, app: app, upwards: false)
        carted.tap()
        XCTAssertTrue(app.navigationBars["In cart"].existsOrAppears(timeout: 2))
        let bananas = row("Bananas", app: app)
        let strawberries = row("Strawberries", app: app)
        let granola = row("Granola", app: app)
        XCTAssertTrue(bananas.exists)
        XCTAssertTrue(strawberries.exists)
        XCTAssertTrue(granola.exists)
        XCTAssertLessThan(bananas.frame.minY, strawberries.frame.minY)
        XCTAssertLessThan(strawberries.frame.minY, granola.frame.minY)
        XCTAssertTrue(app.staticTexts["Granola moved to In cart."].waitForNonExistence(timeout: 5))
        openCheckout(app: app)
        let checkoutNames = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier BEGINSWITH %@", "shopping.checkout.row."
        )).allElementsBoundByIndex.map(\.label)
        XCTAssertLessThan(
            try XCTUnwrap(checkoutNames.firstIndex { $0.contains("Bananas") }),
            try XCTUnwrap(checkoutNames.firstIndex { $0.contains("Strawberries") })
        )
        XCTAssertLessThan(
            try XCTUnwrap(checkoutNames.firstIndex { $0.contains("Strawberries") }),
            try XCTUnwrap(checkoutNames.firstIndex { $0.contains("Granola") })
        )
    }

    func testChecklistControlsRemainUsableAtAccessibilityTextSize() {
        let app = launchApp(fixture: "populated", largeText: true)
        selectStore("Costco", app: app)
        let granola = row("Granola", app: app)
        reveal(granola, app: app)
        XCTAssertGreaterThanOrEqual(granola.frame.height, 44 - 0.01)
        let quantity = app.buttons["Edit quantity for Bananas"]
        reveal(quantity, app: app)
        XCTAssertGreaterThanOrEqual(quantity.frame.height, 44 - 0.01)
        attachScreenshot("Checklist at accessibility text size", app: app)
        reveal(granola, app: app)
        fullSwipeLeft(granola, app: app)
        XCTAssertFalse(granola.exists)
        cartedLink(count: 2, app: app).tap()
        let checkout = app.buttons["shopping.checkout.start"]
        reveal(checkout, app: app)
        XCTAssertGreaterThanOrEqual(checkout.frame.height, 44 - 0.01)
        XCTAssertTrue(checkout.label.contains("2"))
    }

    private func launchApp(
        fixture: String? = nil, largeText: Bool = false, projectionDelayMS: Int? = nil
    ) -> XCUIApplication {
        let app = XCUIApplication()
        if largeText {
            app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        app.launchEnvironment["SHOPPING_UI_TEST_STORE_PATH"] = FileManager.default.temporaryDirectory
            .appendingPathComponent("ShoppingChecklistUITest-\(UUID().uuidString).sqlite").path
        if let fixture { app.launchEnvironment["SHOPPING_UI_TEST_FIXTURE"] = fixture }
        if let projectionDelayMS {
            app.launchEnvironment["SHOPPING_UI_TEST_PROJECTION_DELAY_MS"] = String(projectionDelayMS)
        }
        app.launch()
        if fixture == nil { app.createFirstHomeForWorkflow() }
        XCTAssertTrue(app.buttons["shopping.addGrocery"].existsOrAppears(timeout: 5))
        return app
    }

    private func selectStore(_ name: String, app: XCUIApplication) {
        app.buttons["shopping.store.menu"].tap()
        app.buttons.matching(NSPredicate(
            format: "label == %@ AND identifier != %@", name, "shopping.store.menu"
        )).firstMatch.tap()
    }

    private func cart(_ name: String, app: XCUIApplication) {
        let grocery = row(name, app: app)
        reveal(grocery, app: app)
        revealSwipeAction("In cart", for: grocery, app: app)
        app.buttons["In cart"].tap()
        XCTAssertFalse(grocery.exists)
    }

    private func uncart(_ name: String, app: XCUIApplication) {
        let grocery = row(name, app: app)
        reveal(grocery, app: app)
        revealSwipeAction("Remove from cart", for: grocery, app: app)
        app.buttons["Remove from cart"].tap()
        XCTAssertFalse(grocery.exists)
    }

    private func revealSwipeAction(_ label: String, for row: XCUIElement, app: XCUIApplication) {
        let start = row.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5))
        let end = row.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.5))
        start.press(forDuration: 0.1, thenDragTo: end)
        XCTAssertTrue(app.buttons[label].existsOrAppears(timeout: 2))
    }

    private func fullSwipeLeft(_ row: XCUIElement, app: XCUIApplication) {
        let start = row.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5))
        let end = app.coordinate(withNormalizedOffset: CGVector(
            dx: 0.01,
            dy: row.frame.midY / app.frame.height
        ))
        start.press(forDuration: 0.05, thenDragTo: end)
    }

    private func cartedLink(count: Int, app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "In cart (\(count))")).firstMatch
    }

    private func row(_ name: String, app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "shopping.grocery.row.", name
        )).firstMatch
    }

    private func groceryRowLabels(app: XCUIApplication) -> [String] {
        app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@", "shopping.grocery.row."
        )).allElementsBoundByIndex.map(\.label)
    }

    private func assertStoreMenuIsUnique(
        in app: XCUIApplication,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        // Outgoing and destination lists can overlap after the navigation title appears.
        let storeMenus = app.buttons.matching(identifier: "shopping.store.menu")
        let ready = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in storeMenus.count == 1 },
            object: storeMenus
        )
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 2), .completed, file: file, line: line)
    }

    private func openCheckout(app: XCUIApplication) {
        let checkout = app.buttons["shopping.checkout.start"]
        XCTAssertTrue(checkout.existsOrAppears(timeout: 2))
        XCTAssertTrue(checkout.isHittable)
        checkout.tap()
        XCTAssertTrue(app.navigationBars["Checkout"].existsOrAppears(timeout: 3))
        XCTAssertTrue(app.buttons["shopping.checkout.confirm"].existsOrAppears(timeout: 3))
    }

    private func setSwitch(_ toggle: XCUIElement, on: Bool, app: XCUIApplication) {
        reveal(toggle, app: app)
        if (toggle.value as? String == "1") != on {
            let control = toggle.switches.firstMatch
            (control.exists ? control : toggle).tap()
        }
        XCTAssertEqual(toggle.value as? String, on ? "1" : "0")
    }

    private func reveal(_ element: XCUIElement, app: XCUIApplication, upwards: Bool = true) {
        for _ in 0..<10 {
            let appFrame = app.frame
            let navigationBar = app.navigationBars.firstMatch
            let navigationFrame = navigationBar.frame
            guard usable(appFrame), usable(navigationFrame) else { continue }
            let targetIsInNavigationBar = contains(element, in: navigationBar)
            let fixedScope = app.otherElements["shopping.grocery.fixedScope"]
            let targetIsInFixedScope = contains(element, in: fixedScope)
            let fixedScopeFrame = fixedScope.exists && fixedScope.isHittable
                && !targetIsInNavigationBar && !targetIsInFixedScope ? fixedScope.frame : nil
            if let fixedScopeFrame, !usable(fixedScopeFrame) { continue }
            let contentTop = max(navigationFrame.maxY, fixedScopeFrame?.maxY ?? navigationFrame.maxY)
            let top = targetIsInNavigationBar ? appFrame.minY : contentTop
            let keyboard = app.keyboards.firstMatch
            let keyboardFrame = keyboard.exists ? keyboard.frame : nil
            if let keyboardFrame, !usable(keyboardFrame) { continue }
            let tabBar = app.tabBars.firstMatch
            let tabBarFrame = tabBar.exists && tabBar.isHittable ? tabBar.frame : nil
            if let tabBarFrame, !usable(tabBarFrame) { continue }
            let lowerSystemBound = keyboardFrame.map { $0.minY - 60 }
                ?? tabBarFrame.map(\.minY) ?? appFrame.maxY
            let feedback = app.otherElements["shopping.grocery.feedback"]
            let targetIsInFeedback = contains(element, in: feedback)
            let feedbackFrame = feedback.exists && feedback.isHittable && !targetIsInFeedback
                ? feedback.frame : nil
            if let feedbackFrame, !usable(feedbackFrame) { continue }
            let bottom = min(lowerSystemBound, feedbackFrame?.minY ?? lowerSystemBound)
            guard bottom - top > 48 else { continue }
            let elementFrame = element.exists ? element.frame : nil
            if let elementFrame, !usable(elementFrame) { continue }
            if let elementFrame, element.isHittable && elementFrame.minY >= top
                && elementFrame.maxY <= bottom
            {
                return
            }
            let x = appFrame.midX
            let viewportHeight = bottom - top
            let upper = top + viewportHeight / 4
            let lower = top + viewportHeight * 3 / 4
            let maximumTravel = lower - upper
            let minimumTravel = min(60, maximumTravel)
            if let elementFrame, elementFrame.minY < top {
                let travel = min(max(top - elementFrame.minY + 12, minimumTravel), maximumTravel)
                drag(in: app, x: x, from: upper, to: upper + travel)
            } else if let elementFrame, elementFrame.maxY > bottom {
                let travel = min(max(elementFrame.maxY - bottom + 12, minimumTravel), maximumTravel)
                drag(in: app, x: x, from: lower, to: lower - travel)
            } else if !upwards {
                drag(in: app, x: x, from: upper, to: lower)
            } else {
                drag(in: app, x: x, from: lower, to: upper)
            }
        }
        XCTFail("Could not reveal \(element.identifier) above the keyboard and tab bar")
        XCTAssertTrue(element.existsOrAppears(timeout: 2))
        XCTAssertTrue(element.isHittable)
    }

    private func contains(_ element: XCUIElement, in container: XCUIElement) -> Bool {
        guard element.exists, usable(element.frame), container.exists else { return false }
        return container.descendants(matching: element.elementType).matching(NSPredicate(
            format: "identifier == %@ AND label == %@", element.identifier, element.label
        )).firstMatch.exists
    }

    private func drag(in app: XCUIApplication, x: CGFloat, from startY: CGFloat, to endY: CGFloat) {
        let origin = app.coordinate(withNormalizedOffset: .zero)
        let start = origin.withOffset(CGVector(dx: x, dy: startY))
        let end = origin.withOffset(CGVector(dx: x, dy: endY))
        start.press(forDuration: 0.05, thenDragTo: end)
    }

    private func usable(_ frame: CGRect) -> Bool {
        !frame.isNull && !frame.isEmpty
            && frame.minX.isFinite && frame.minY.isFinite
            && frame.maxX.isFinite && frame.maxY.isFinite
    }

    private func attachScreenshot(_ name: String, app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
