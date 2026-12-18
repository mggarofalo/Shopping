import XCTest

final class GroceryEditingUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    func testRememberedDraftCancelAndAtomicSaveSurviveRelaunch() {
        let app = launchApp()
        openAdd(in: app)
        let remembered = app.switches["shopping.grocery.remembered"]
        XCTAssertEqual(remembered.value as? String, "1")
        enterName("Coconut yogurt", in: app)
        setPill(app.buttons["shopping.purchase.anyStore"], selected: true, app: app)
        app.buttons["shopping.grocery.cancel"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["shopping.emptyState"].existsOrAppears(timeout: 2))
        app.tabBars.buttons["Catalog"].tap()
        XCTAssertTrue(app.staticTexts["No remembered items"].existsOrAppears(timeout: 2))
        app.tabBars.buttons["Groceries"].tap()

        openAdd(in: app)
        enterName("Coconut yogurt", in: app)
        setPill(app.buttons["shopping.purchase.anyStore"], selected: true, app: app)
        app.buttons["shopping.grocery.save"].tap()
        XCTAssertTrue(groceryRow(named: "Coconut yogurt", app: app).existsOrAppears(timeout: 3))
        app.tabBars.buttons["Catalog"].tap()
        let catalogRow = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND label BEGINSWITH %@",
            "shopping.catalog.item.", "Coconut yogurt"
        )).firstMatch
        XCTAssertTrue(catalogRow.existsOrAppears(timeout: 2))

        app.terminate()
        app.launch()
        app.tabBars.buttons["Groceries"].tap()
        let row = groceryRow(named: "Coconut yogurt", app: app)
        XCTAssertTrue(row.existsOrAppears(timeout: 3))
        row.tap()
        XCTAssertTrue(app.navigationBars["Edit item"].existsOrAppears(timeout: 2))
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 2))
        XCTAssertTrue(app.textFields["shopping.grocery.quantity"].exists)
        attachScreenshot(named: "Remembered item editor", app: app)
    }

    func testInactiveCatalogSuggestionRequiresSelectionAndKeepsSavedDetails() {
        let app = launchApp(fixture: "inactiveCatalogSuggestion")

        openAdd(in: app)
        enterName("cafe", in: app)
        let suggestion = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND label == %@",
            "shopping.grocery.suggestion.", "Need again Café au lait"
        )).firstMatch
        XCTAssertTrue(suggestion.existsOrAppears(timeout: 2))
        XCTAssertEqual(app.textFields["shopping.grocery.name"].value as? String, "cafe")
        XCTAssertTrue(app.keyboards.firstMatch.exists)
        XCTAssertEqual(suggestion.value as? String, "Uncategorized · Any store")
        app.buttons["shopping.grocery.cancel"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["shopping.emptyState"].existsOrAppears(timeout: 2))

        openAdd(in: app)
        enterName("cafe", in: app)
        XCTAssertTrue(suggestion.existsOrAppears(timeout: 2))
        suggestion.tap()
        let row = groceryRow(named: "Café au lait", app: app)
        XCTAssertTrue(row.existsOrAppears(timeout: 3))
        row.tap()
        XCTAssertTrue(app.navigationBars["Edit item"].existsOrAppears(timeout: 2))
        XCTAssertEqual(app.textFields["shopping.grocery.catalogNotes"].value as? String, "Oat milk preferred")
        XCTAssertEqual(app.switches["shopping.grocery.urgency"].value as? String, "0")
    }

    func testSuggestionContextRemainsReachableAtAccessibilityTextSize() {
        let app = launchApp(
            fixture: "populated",
            contentSize: "UICTContentSizeCategoryAccessibilityXXXL"
        )
        openAdd(in: app)
        enterName("banan", in: app)
        let suggestion = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND label == %@",
            "shopping.grocery.activeMatch.", "Edit current Bananas"
        )).firstMatch

        XCTAssertTrue(app.keyboards.firstMatch.exists)
        XCTAssertEqual(app.textFields["shopping.grocery.name"].value as? String, "banan")
        app.buttons["shopping.grocery.keyboardDone"].tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 2))
        reveal(suggestion, in: app)
        XCTAssertTrue(suggestion.existsOrAppears(timeout: 2))
        XCTAssertTrue(suggestion.isHittable)
        XCTAssertEqual(suggestion.value as? String, "Produce · Any store · On grocery list")
        attachScreenshot(named: "Catalog suggestion at accessibility text size", app: app)
        let name = app.textFields["shopping.grocery.name"]
        revealAbove(name, in: app)
        XCTAssertEqual(name.value as? String, "banan")
    }

    func testSuggestionsShowNeedStateBesideTheName() {
        let app = launchApp(fixture: "catalogNeedStates")
        openAdd(in: app)
        enterName("b", in: app)
        app.buttons["shopping.grocery.keyboardDone"].tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 2))

        // Searching the catalog implies an item is saved there, so an unneeded item has no state line.
        let expected = [
            ("shopping.grocery.suggestion.", "Need again Basil", "Produce · Publix"),
            ("shopping.grocery.activeMatch.", "Edit current Bananas", "Produce · Any store · On grocery list"),
            ("shopping.grocery.activeMatch.", "Edit current Blueberries", "Produce · Costco · In cart"),
        ]
        for (identifier, label, value) in expected {
            let suggestion = app.buttons.matching(NSPredicate(
                format: "identifier BEGINSWITH %@ AND label == %@", identifier, label
            )).firstMatch
            reveal(suggestion, in: app)
            XCTAssertTrue(suggestion.existsOrAppears(timeout: 2), "Missing \(label)")
            XCTAssertEqual(suggestion.value as? String, value)
        }
        // Only an item already in the cart offers a separate Need again.
        let needAgain = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@", "shopping.grocery.needAgain."
        ))
        XCTAssertEqual(needAgain.count, 1)
        XCTAssertEqual(needAgain.firstMatch.label, "Need again Blueberries")
        attachScreenshot(named: "Editor suggestion need states", app: app)
        // The state trails the name, so a needed suggestion is no taller than an unneeded one.
        let height = { (label: String) in
            app.buttons.matching(NSPredicate(format: "label == %@", label)).firstMatch.frame.height
        }
        XCTAssertEqual(height("Edit current Bananas"), height("Need again Basil"), accuracy: 0.5)
    }

    func testAddItemFocusNotesAndInlineCategoryPreserveDraftAtLargeText() {
        let app = launchApp(contentSize: "UICTContentSizeCategoryAccessibilityL")
        openAdd(in: app)

        let name = app.textFields["shopping.grocery.name"]
        XCTAssertTrue(app.keyboards.firstMatch.existsOrAppears(timeout: 2))
        XCTAssertTrue(app.staticTexts["Item notes"].exists)
        XCTAssertTrue(app.staticTexts["Temporary notes"].exists)
        name.typeText("Rice noodles")
        name.typeText("\n")
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 2))

        let remembered = app.switches["shopping.grocery.remembered"]
        setSwitch(remembered, on: false, app: app)
        XCTAssertFalse(app.staticTexts["Item notes"].exists)
        XCTAssertTrue(app.staticTexts["Notes"].exists)
        setSwitch(remembered, on: true, app: app)
        setPill(app.buttons["shopping.purchase.anyStore"], selected: true, app: app)

        let addCategory = app.buttons["shopping.category.add"]
        reveal(addCategory, in: app)
        addCategory.tap()
        XCTAssertTrue(app.navigationBars["Add category"].existsOrAppears(timeout: 2))
        XCTAssertTrue(app.keyboards.firstMatch.existsOrAppears(timeout: 2))
        app.typeText("Canceled category")
        app.buttons["shopping.category.cancel"].tap()

        XCTAssertTrue(app.navigationBars["Add item"].existsOrAppears(timeout: 2))
        revealAbove(name, in: app)
        XCTAssertEqual(name.value as? String, "Rice noodles")
        let anyStore = app.buttons["shopping.purchase.anyStore"]
        reveal(anyStore, in: app)
        XCTAssertEqual(anyStore.value as? String, "Selected")
        reveal(addCategory, in: app)
        addCategory.tap()
        let savedCategoryName = app.textFields["shopping.category.name"]
        XCTAssertTrue(savedCategoryName.existsOrAppears(timeout: 2))
        app.typeText("Noodles\n")

        XCTAssertTrue(app.navigationBars["Add item"].existsOrAppears(timeout: 3))
        let noodles = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND label == %@",
            "shopping.category.", "Noodles"
        )).firstMatch
        reveal(noodles, in: app)
        XCTAssertEqual(noodles.value as? String, "Selected")
        revealAbove(name, in: app)
        XCTAssertEqual(name.value as? String, "Rice noodles")
        app.buttons["shopping.grocery.save"].tap()
        XCTAssertTrue(groceryRow(named: "Rice noodles", app: app).existsOrAppears(timeout: 3))
    }

    func testActiveMatchFocusPreservesUrgencyAndExplicitNeedAgainUncarts() {
        let app = launchApp(fixture: "populated")
        openAdd(in: app)
        enterName("Grnola", in: app)
        let match = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND label CONTAINS %@",
            "shopping.grocery.activeMatch.", "Granola"
        )).firstMatch
        XCTAssertTrue(match.existsOrAppears(timeout: 2))
        XCTAssertEqual(app.textFields["shopping.grocery.name"].value as? String, "Grnola")
        XCTAssertTrue(app.keyboards.firstMatch.exists)
        match.tap()
        XCTAssertTrue(app.navigationBars["Edit item"].existsOrAppears(timeout: 2))
        XCTAssertTrue(app.textFields["shopping.grocery.quantity"].exists)
        XCTAssertEqual(app.textFields["shopping.grocery.purchaseNotes"].value as? String, "Low sugar")
        XCTAssertEqual(app.switches["shopping.grocery.urgency"].value as? String, "1")
        app.buttons["shopping.grocery.cancel"].tap()

        openAdd(in: app)
        enterName("Birthday candles", in: app)
        XCTAssertEqual(app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@", "shopping.grocery.activeMatch."
        )).count, 0, "One-time groceries must not supply Catalog suggestions")
        replaceName(with: "Strawberries", in: app)
        app.buttons["Edit current Strawberries"].tap()
        XCTAssertTrue(app.navigationBars["Edit item"].existsOrAppears(timeout: 2))
        app.buttons["shopping.grocery.cancel"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "In cart (1)"))
            .firstMatch.existsOrAppears(timeout: 3))

        openAdd(in: app)
        enterName("Strawberries", in: app)
        let needAgain = app.buttons["Need again Strawberries"]
        XCTAssertTrue(needAgain.existsOrAppears(timeout: 2))
        needAgain.tap()
        let carted = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "In cart (0)")).firstMatch
        XCTAssertTrue(carted.existsOrAppears(timeout: 3))
        reveal(groceryRow(named: "Strawberries", app: app), in: app)
    }

    func testOneTimeIndividualRemovalAndUndoDoNotCreateCatalogKnowledge() {
        let app = launchApp()
        openAdd(in: app)
        enterName("Single-use ice", in: app)
        setSwitch(app.switches["shopping.grocery.remembered"], on: false, app: app)
        setPill(app.buttons["shopping.purchase.anyStore"], selected: true, app: app)
        app.buttons["shopping.grocery.save"].tap()
        let row = groceryRow(named: "Single-use ice", app: app)
        XCTAssertTrue(row.existsOrAppears(timeout: 3))
        row.tap()
        XCTAssertTrue(app.navigationBars["Edit item"].existsOrAppears(timeout: 2))
        let remove = app.buttons["shopping.grocery.remove"]
        reveal(remove, in: app)
        remove.tap()
        XCTAssertFalse(app.alerts.buttons["shopping.grocery.confirmRemove"].exists)
        XCTAssertTrue(app.buttons["shopping.grocery.undoRemove"].existsOrAppears(timeout: 3))
        XCTAssertFalse(row.exists)
        app.buttons["shopping.grocery.undoRemove"].tap()
        XCTAssertTrue(row.existsOrAppears(timeout: 3))

        app.terminate()
        app.launch()
        XCTAssertTrue(groceryRow(named: "Single-use ice", app: app).existsOrAppears(timeout: 3))
        app.tabBars.buttons["Catalog"].tap()
        XCTAssertTrue(app.staticTexts["No remembered items"].existsOrAppears(timeout: 2))
        XCTAssertFalse(app.staticTexts["Single-use ice"].exists)
    }

    func testStoreDefaultDoesNotOverwriteAnExistingItemsRules() {
        let app = launchApp(fixture: "populated")
        app.buttons["shopping.store.menu"].tap()
        app.buttons["Costco"].tap()

        app.buttons["shopping.filters"].tap()
        XCTAssertTrue(app.navigationBars["Filters"].existsOrAppears(timeout: 2))
        setSwitch(app.switches["Urgent only"], on: true, app: app)
        app.navigationBars["Filters"].buttons["Done"].tap()
        openAdd(in: app)
        enterName("Bananas", in: app)
        XCTAssertFalse(app.buttons["Edit current Bananas"].exists)
        replaceName(with: "Grnola", in: app)
        XCTAssertTrue(app.buttons["Edit current Granola"].existsOrAppears(timeout: 2))
        app.buttons["shopping.grocery.cancel"].tap()
        app.buttons["Remove Urgent filter"].tap()

        openAdd(in: app)
        enterName("Chipotles", in: app)
        XCTAssertFalse(app.buttons["Edit current Chipotles in adobo"].exists)
        replaceName(with: "Bananas", in: app)
        let match = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND label CONTAINS %@",
            "shopping.grocery.activeMatch.", "Bananas"
        )).firstMatch
        XCTAssertTrue(match.existsOrAppears(timeout: 2))
        match.tap()
        XCTAssertTrue(app.navigationBars["Edit item"].existsOrAppears(timeout: 2))
        let anyStore = app.buttons["shopping.purchase.anyStore"]
        reveal(anyStore, in: app)
        XCTAssertEqual(anyStore.value as? String, "Selected")
        let costco = purchaseStorePill(named: "Costco", app: app)
        reveal(costco, in: app)
        XCTAssertEqual(costco.value as? String, "Not selected")
        app.buttons["shopping.grocery.cancel"].tap()

        openAdd(in: app)
        enterName("New Costco oats", in: app)
        reveal(anyStore, in: app)
        XCTAssertEqual(anyStore.value as? String, "Not selected")
        reveal(costco, in: app)
        XCTAssertEqual(costco.value as? String, "Selected")
        attachScreenshot(named: "New item uses selected store", app: app)
        app.buttons["shopping.grocery.cancel"].tap()
    }

    func testCartInheritsStoreFilterAndResetRevealsHiddenGrocery() {
        let app = launchApp(fixture: "populated")
        app.buttons["shopping.store.menu"].tap()
        app.buttons["Publix"].tap()
        let carted = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "In cart (0)")).firstMatch
        XCTAssertTrue(carted.existsOrAppears(timeout: 2))
        carted.tap()
        XCTAssertTrue(app.navigationBars["In cart"].existsOrAppears(timeout: 2))
        XCTAssertTrue(app.staticTexts["No matching cart items"].existsOrAppears(timeout: 2))
        let resetFilters = app.buttons["Reset filters"]
        XCTAssertTrue(resetFilters.existsOrAppears(timeout: 2))
        resetFilters.tap()

        let strawberries = groceryRow(named: "Strawberries", app: app)
        XCTAssertTrue(strawberries.existsOrAppears(timeout: 2))
        strawberries.tap()
        XCTAssertTrue(app.navigationBars["Edit item"].existsOrAppears(timeout: 2))
        app.buttons["shopping.grocery.cancel"].tap()
        XCTAssertTrue(app.navigationBars["In cart"].existsOrAppears(timeout: 2))
        XCTAssertTrue(strawberries.exists)
        strawberries.swipeLeft()
        app.buttons["Remove from cart"].tap()
        XCTAssertTrue(app.staticTexts["Nothing in cart"].existsOrAppears(timeout: 3))
        app.navigationBars["In cart"].buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Groceries"].existsOrAppears(timeout: 3))
        reveal(groceryRow(named: "Strawberries", app: app), in: app)
    }

    func testCategoryMoveAndCartFeedbackAcknowledgeRowsLeavingTheView() {
        let app = launchApp(fixture: "populated")
        XCTAssertFalse(app.staticTexts["Urgent · Pantry"].exists)

        app.buttons["shopping.filters"].tap()
        XCTAssertTrue(app.navigationBars["Filters"].existsOrAppears(timeout: 2))
        app.buttons["Pantry"].tap()
        app.buttons["Done"].tap()

        let granola = groceryRow(named: "Granola", app: app)
        reveal(granola, in: app)
        granola.tap()
        let produce = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND label == %@", "shopping.category.", "Produce"
        )).firstMatch
        reveal(produce, in: app)
        produce.tap()
        app.buttons["shopping.grocery.save"].tap()

        let categoryFeedback = app.staticTexts[
            "Granola moved to Produce. Current filters hide this item."
        ]
        XCTAssertTrue(categoryFeedback.existsOrAppears(timeout: 3))
        XCTAssertFalse(granola.exists)
        app.buttons["shopping.grocery.showAll"].tap()
        XCTAssertTrue(granola.existsOrAppears(timeout: 3))

        reveal(granola, in: app)
        granola.swipeLeft()
        app.buttons["In cart"].tap()
        XCTAssertFalse(granola.exists)
        XCTAssertTrue(app.staticTexts["Granola moved to In cart."].existsOrAppears(timeout: 3))
        attachScreenshot(named: "Category and cart acknowledgement", app: app)
    }

    private func launchApp(fixture: String? = nil, contentSize: String? = nil, activeHome: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["SHOPPING_UI_TEST_STORE_PATH"] = FileManager.default.temporaryDirectory
            .appendingPathComponent("ShoppingEditingUITest-\(UUID().uuidString).sqlite").path
        if let fixture { app.launchEnvironment["SHOPPING_UI_TEST_FIXTURE"] = fixture }
        if activeHome {
            app.launchEnvironment["SHOPPING_UI_TEST_ACTIVE_HOMES"] = "1"
            app.launchEnvironment["SHOPPING_UI_TEST_PERSONAL_CART"] = "1"
        }
        if let contentSize {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", contentSize]
        }
        app.launch()
        if fixture == nil { app.createFirstHomeForWorkflow() }
        XCTAssertTrue(app.buttons["shopping.addGrocery"].existsOrAppears(timeout: 5))
        return app
    }

    private func openAdd(in app: XCUIApplication) {
        app.buttons["shopping.addGrocery"].tap()
        XCTAssertTrue(app.navigationBars["Add to Groceries"].existsOrAppears(timeout: 2))
        let addOneTime = app.buttons["shopping.grocery.addOneTime"]
        reveal(addOneTime, in: app)
        XCTAssertTrue(addOneTime.existsOrAppears(timeout: 2))
        addOneTime.tap()
        XCTAssertTrue(app.navigationBars["Add item"].existsOrAppears(timeout: 2))
        setSwitch(app.switches["shopping.grocery.remembered"], on: true, app: app)
    }

    private func enterName(_ name: String, in app: XCUIApplication) {
        let field = app.textFields["shopping.grocery.name"]
        XCTAssertTrue(field.existsOrAppears(timeout: 2))
        field.tap()
        field.typeText(name)
    }

    private func replaceName(with name: String, in app: XCUIApplication) {
        let field = app.textFields["shopping.grocery.name"]
        field.tap()
        field.typeKey("a", modifierFlags: .command)
        field.typeKey(.delete, modifierFlags: [])
        if let remaining = field.value as? String,
           !remaining.isEmpty, remaining != field.placeholderValue {
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: remaining.count))
        }
        field.typeText(name)
        XCTAssertEqual(field.value as? String, name)
    }

    private func groceryRow(named name: String, app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND label CONTAINS %@",
            "shopping.grocery.row.", name
        )).firstMatch
    }

    private func setSwitch(_ toggle: XCUIElement, on: Bool, app: XCUIApplication) {
        reveal(toggle, in: app)
        if (toggle.value as? String == "1") != on {
            let control = toggle.switches.firstMatch
            (control.exists ? control : toggle).tap()
        }
        XCTAssertEqual(toggle.value as? String, on ? "1" : "0")
    }

    private func setPill(_ pill: XCUIElement, selected: Bool, app: XCUIApplication) {
        reveal(pill, in: app)
        if (pill.value as? String == "Selected") != selected { pill.tap() }
        XCTAssertEqual(pill.value as? String, selected ? "Selected" : "Not selected")
    }

    private func purchaseStorePill(named name: String, app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND label == %@", "shopping.purchase.store.", name
        )).firstMatch
    }

    private func revealAbove(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<8 where !element.exists || !element.isHittable {
            app.swipeDown()
        }
        XCTAssertTrue(element.existsOrAppears(timeout: 2))
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<8 {
            let appFrame = app.frame
            let navigationBar = app.navigationBars.firstMatch
            let navigationFrame = navigationBar.frame
            guard usable(appFrame), usable(navigationFrame) else { continue }
            // Reuse target metadata for the three containment queries in this iteration.
            // Refresh geometry below before deciding whether it is safe to tap or scroll.
            let targetFrame = element.exists ? element.frame : nil
            let targetIdentity = targetFrame.flatMap { frame
                -> (type: XCUIElement.ElementType, predicate: NSPredicate)? in
                guard usable(frame) else { return nil }
                return (type: element.elementType, predicate: NSPredicate(
                    format: "identifier == %@ AND label == %@", element.identifier, element.label
                ))
            }
            func containsTarget(in container: XCUIElement) -> Bool {
                guard let targetIdentity, container.exists else { return false }
                return container.descendants(matching: targetIdentity.type)
                    .matching(targetIdentity.predicate).firstMatch.exists
            }
            let targetIsInNavigationBar = containsTarget(in: navigationBar)
            let fixedScope = app.otherElements["shopping.grocery.fixedScope"]
            let targetIsInFixedScope = containsTarget(in: fixedScope)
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
            let targetIsInFeedback = containsTarget(in: feedback)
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
            } else {
                drag(in: app, x: x, from: lower, to: upper)
            }
        }
        XCTFail("Could not reveal \(element.identifier) above the keyboard and tab bar")
        XCTAssertTrue(element.existsOrAppears(timeout: 2))
        XCTAssertTrue(element.isHittable)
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

    private func assertMultilineField(
        _ field: XCUIElement,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        // A TextField nested in a labeled Form row reports its control bounds, while a
        // standalone TextField reports the row bounds. Compare against the two-line
        // control minimum instead of comparing those different coordinate spaces.
        XCTAssertGreaterThanOrEqual(field.frame.height, 40, file: file, line: line)
    }

    /// `replaceText` sends hardware key events, which hide the software keyboard. The next touch
    /// brings the keyboard back and lifts the short quantity sheet, so a toolbar tap made by that
    /// touch moves off its button and does nothing. Bring the keyboard back first, as it is for
    /// someone typing on screen, and wait until the field sits above it (SHOPPING-523).
    /// The field is tapped every time: a keyboard that is still animating out reads as present.
    /// A tap on the focused field only moves the caret, which the unchanged-value check confirms.
    private func settleQuantitySheet(
        _ field: XCUIElement,
        in app: XCUIApplication,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let keyboard = app.keyboards.firstMatch
        let text = field.value as? String
        field.tap()
        XCTAssertTrue(keyboard.existsOrAppears(timeout: 3), file: file, line: line)
        XCTAssertEqual(field.value as? String, text, file: file, line: line)
        let settled = NSPredicate { _, _ in
            keyboard.exists && field.isHittable && field.frame.maxY <= keyboard.frame.minY
        }
        let expectation = XCTNSPredicateExpectation(predicate: settled, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 3), .completed, file: file, line: line)
    }

    private func attachScreenshot(named name: String, app: XCUIApplication) {
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }
}

extension GroceryEditingUITests {
    func testNotesAndInlineQuantityAdaptAtDefaultAndAccessibilityTextSizes() {
        let contentSizes: [String?] = [nil, "UICTContentSizeCategoryAccessibilityXXXL"]
        for contentSize in contentSizes {
            let app = launchApp(contentSize: contentSize)
            openAdd(in: app)
            let name = app.textFields["shopping.grocery.name"]
            name.typeText("\n")

            let reusableNotes = app.textFields["shopping.grocery.catalogNotes"]
            let currentNotes = app.textFields["shopping.grocery.purchaseNotes"]
            XCTAssertTrue(reusableNotes.existsOrAppears(timeout: 2))
            XCTAssertEqual(reusableNotes.value as? String, "Saved for future needs")
            assertMultilineField(reusableNotes)
            reveal(currentNotes, in: app)
            XCTAssertEqual(currentNotes.value as? String, "Only for this need")
            assertMultilineField(currentNotes)

            reusableNotes.tap()
            reusableNotes.typeText("A longer reusable note that remains editable across future needs")
            XCTAssertEqual(
                reusableNotes.value as? String,
                "A longer reusable note that remains editable across future needs"
            )
            let groceryKeyboardDone = app.buttons["shopping.grocery.keyboardDone"]
            XCTAssertTrue(groceryKeyboardDone.existsOrAppears(timeout: 2))
            groceryKeyboardDone.tap()
            XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 2))
            let remembered = app.switches["shopping.grocery.remembered"]
            revealAbove(remembered, in: app)
            setSwitch(remembered, on: false, app: app)
            reveal(currentNotes, in: app)
            XCTAssertEqual(currentNotes.value as? String, "Notes for this one-time need")
            assertMultilineField(currentNotes)
            currentNotes.tap()
            currentNotes.typeText("A longer temporary note that remains editable for this need")
            XCTAssertEqual(
                currentNotes.value as? String,
                "A longer temporary note that remains editable for this need"
            )
            revealAbove(name, in: app)
            name.tap()
            name.typeText("\n")

            let quantity = app.textFields["shopping.grocery.quantity"]
            reveal(quantity, in: app)
            XCTAssertEqual(quantity.value as? String, "Optional")
            quantity.replaceText(with: "2")
            app.buttons["shopping.grocery.keyboardDone"].tap()
            let clear = app.buttons["shopping.grocery.quantity.clear"]
            reveal(clear, in: app)
            XCTAssertGreaterThanOrEqual(clear.frame.height, 44 - 0.01)
            attachScreenshot(
                named: "Two-line notes and inline quantity - \(contentSize ?? "default")",
                app: app
            )

            app.buttons["shopping.grocery.cancel"].tap()
            app.tabBars.buttons["Catalog"].tap()
            app.buttons["shopping.catalog.add"].tap()
            XCTAssertTrue(app.navigationBars["New catalog item"].existsOrAppears(timeout: 2))
            let catalogName = app.textFields["shopping.catalog.name"]
            catalogName.typeText("\n")
            let catalogNotes = app.textFields["shopping.catalog.notes"]
            XCTAssertTrue(catalogNotes.existsOrAppears(timeout: 2))
            XCTAssertEqual(catalogNotes.value as? String, "Saved for future needs")
            assertMultilineField(catalogNotes)
            catalogNotes.tap()
            catalogNotes.typeText("A longer catalog note that remains editable across future needs")
            XCTAssertEqual(
                catalogNotes.value as? String,
                "A longer catalog note that remains editable across future needs"
            )
            let catalogKeyboardDone = app.buttons["shopping.catalog.keyboardDone"]
            XCTAssertTrue(catalogKeyboardDone.existsOrAppears(timeout: 2))
            catalogKeyboardDone.tap()
            XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 2))
            attachScreenshot(
                named: "Two-line catalog notes - \(contentSize ?? "default")",
                app: app
            )
            app.terminate()
        }
    }

    func testQuantityDraftRetainsOtherFieldsAcrossInvalidInputAndRelaunch() {
        let app = launchApp(fixture: "populated", activeHome: true)
        let row = groceryRow(named: "Granola", app: app)
        reveal(row, in: app)
        row.tap()
        let field = app.textFields["shopping.grocery.quantity"]
        reveal(field, in: app)
        field.replaceText(with: "1")
        field.replaceText(with: "+2")
        XCTAssertFalse(app.buttons["shopping.grocery.save"].isEnabled)
        app.buttons["shopping.grocery.keyboardDone"].tap()
        let notes = app.textFields["shopping.grocery.purchaseNotes"]
        reveal(notes, in: app)
        notes.replaceText(with: "Keep this note with the corrected quantity")
        app.buttons["shopping.grocery.keyboardDone"].tap()
        reveal(field, in: app)
        field.replaceText(with: "2")
        app.terminate()
        app.launchEnvironment.removeValue(forKey: "SHOPPING_UI_TEST_FIXTURE")
        app.launch()
        reveal(row, in: app)
        row.tap()
        XCTAssertTrue(field.existsOrAppears(timeout: 3))
        XCTAssertEqual(field.value as? String, "2")
        XCTAssertEqual(notes.value as? String, "Keep this note with the corrected quantity")
        reveal(field, in: app)
        field.tap()
        field.typeText("x")
        XCTAssertFalse(app.buttons["shopping.grocery.save"].isEnabled)
        app.buttons["shopping.grocery.keyboardDone"].tap()
        reveal(notes, in: app)
        notes.replaceText(with: "Keep later notes while quantity is invalid")
        app.terminate()
        app.launch()
        reveal(row, in: app)
        row.tap()
        XCTAssertTrue(field.existsOrAppears(timeout: 3))
        XCTAssertEqual(field.value as? String, "2")
        XCTAssertEqual(notes.value as? String, "Keep later notes while quantity is invalid")
        app.buttons["shopping.grocery.cancel"].tap()
    }

    /// SHOPPING-370: the device-local home recovers an open editor after a relaunch, like an iCloud home.
    func testDeviceLocalHomeRestoresAnOpenEditorAfterRelaunch() {
        let app = launchApp(fixture: "populated")
        let row = groceryRow(named: "Granola", app: app)
        reveal(row, in: app)
        row.tap()
        let notes = app.textFields["shopping.grocery.purchaseNotes"]
        reveal(notes, in: app)
        notes.replaceText(with: "Local draft notes")
        app.terminate()
        app.launchEnvironment.removeValue(forKey: "SHOPPING_UI_TEST_FIXTURE")
        app.launch()
        reveal(row, in: app)
        row.tap()
        XCTAssertTrue(notes.existsOrAppears(timeout: 3))
        XCTAssertEqual(notes.value as? String, "Local draft notes")
        app.buttons["shopping.grocery.cancel"].tap()
    }

    func testQuantityStartsUnsetAndCanBeAddedThenCleared() {
        let app = launchApp()
        openAdd(in: app)
        enterName("Rice", in: app)
        app.buttons["shopping.grocery.keyboardDone"].tap()
        setPill(app.buttons["shopping.purchase.anyStore"], selected: true, app: app)
        let field = app.textFields["shopping.grocery.quantity"]
        revealAbove(field, in: app)
        XCTAssertEqual(field.value as? String, "Optional")
        attachScreenshot(named: "Always-visible optional Quantity field", app: app)
        for invalid in ["0", "100"] {
            field.replaceText(with: invalid)
            XCTAssertFalse(app.buttons["shopping.grocery.save"].isEnabled)
        }
        field.replaceText(with: "99")
        XCTAssertTrue(app.buttons["shopping.grocery.save"].isEnabled)
        app.buttons["shopping.grocery.keyboardDone"].tap()
        app.buttons["shopping.grocery.quantity.clear"].tap()
        XCTAssertEqual(field.value as? String, "Optional")
        field.replaceText(with: "1")
        app.buttons["shopping.grocery.save"].tap()
        let row = groceryRow(named: "Rice", app: app)
        XCTAssertTrue(row.existsOrAppears(timeout: 3))
        let quantity = app.buttons["Edit quantity for Rice"]
        XCTAssertEqual(quantity.value as? String, "1")
        quantity.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.1)).tap()
        let quickField = app.textFields["shopping.quantity.input"]
        XCTAssertTrue(quickField.existsOrAppears(timeout: 3))
        reveal(quickField, in: app)
        quickField.replaceText(with: "9")
        settleQuantitySheet(quickField, in: app)
        app.buttons["shopping.quantity.cancel"].tap()
        XCTAssertTrue(app.buttons["shopping.quantity.cancel"].waitForNonExistence(timeout: 3))
        XCTAssertEqual(quantity.value as? String, "1")
        quantity.tap()
        XCTAssertTrue(quickField.existsOrAppears(timeout: 3))
        XCTAssertEqual(quickField.value as? String, "1")
        reveal(quickField, in: app)
        quickField.replaceText(with: "10")
        settleQuantitySheet(quickField, in: app)
        attachScreenshot(named: "Native quantity entry at standard text", app: app)
        app.buttons["shopping.quantity.save"].tap()
        XCTAssertTrue(app.buttons["shopping.quantity.save"].waitForNonExistence(timeout: 3))
        XCTAssertEqual(quantity.value as? String, "10")
        row.tap()
        XCTAssertTrue(field.existsOrAppears(timeout: 3))
        XCTAssertEqual(field.value as? String, "10")
        app.buttons["shopping.grocery.quantity.clear"].tap()
        app.buttons["shopping.grocery.cancel"].tap()
        XCTAssertEqual(quantity.value as? String, "10")
        quantity.tap()
        XCTAssertTrue(quickField.existsOrAppears(timeout: 3))
        reveal(quickField, in: app)
        XCTAssertTrue(app.keyboards.firstMatch.existsOrAppears(timeout: 3))
        let clearQuantity = app.buttons["shopping.quantity.clear"]
        reveal(clearQuantity, in: app)
        clearQuantity.tap()
        XCTAssertEqual(quickField.value as? String, "Optional")
        app.buttons["shopping.quantity.save"].tap()
        XCTAssertTrue(quantity.waitForNonExistence(timeout: 3))
        row.tap()
        XCTAssertTrue(field.existsOrAppears(timeout: 3))
        XCTAssertEqual(field.value as? String, "Optional")
        field.replaceText(with: "99")
        app.buttons["shopping.grocery.save"].tap()
        XCTAssertTrue(row.existsOrAppears(timeout: 3))
        app.terminate()
        app.launch()
        XCTAssertTrue(quantity.existsOrAppears(timeout: 5))
        XCTAssertEqual(quantity.value as? String, "99")
    }
}
