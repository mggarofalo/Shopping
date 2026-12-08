import XCTest

final class WatchShoppingUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    func testStoreAndSyncScrollAwayAndReturnOnlyAtTop() {
        let app = launchFixture("longList")
        let switcher = app.buttons["watch.store.switch"]
        let cloud = app.buttons["watch.sync.open"]
        XCTAssertTrue(switcher.waitForExistence(timeout: 5))
        assertHomeScope(in: app)
        XCTAssertTrue(switcher.isHittable)
        XCTAssertTrue(cloud.isHittable)
        let originalBottom = switcher.frame.maxY
        screenshot("Watch scrolling header at top", app: app)
        XCUIDevice.shared.rotateDigitalCrown(delta: 2.0)
        XCTAssertFalse(switcher.exists && switcher.isHittable)
        XCTAssertFalse(cloud.exists && cloud.isHittable)
        assertBottomAction(app.buttons["watch.cart.open"], in: app)
        assertBottomAction(app.buttons["watch.checkout.open"], in: app)
        screenshot("Watch expanded grocery viewport", app: app)
        XCUIDevice.shared.rotateDigitalCrown(delta: -0.15)
        XCTAssertFalse(switcher.exists && switcher.isHittable, "A small reverse scroll must not summon the header")
        if switcher.exists {
            let bar = app.navigationBars.firstMatch
            XCTAssertLessThanOrEqual(switcher.frame.maxY, bar.exists ? bar.frame.maxY : 30)
        }
        assertBottomAction(app.buttons["watch.cart.open"], in: app)
        assertBottomAction(app.buttons["watch.checkout.open"], in: app)
        screenshot("Watch header stays offscreen on small reverse scroll", app: app)
        returnToStoreHeader(in: app)
        XCTAssertTrue(switcher.isHittable)
        XCTAssertTrue(cloud.isHittable)
        XCTAssertEqual(switcher.frame.maxY, originalBottom, accuracy: 2)
        cloud.tap()
        XCTAssertTrue(app.staticTexts["watch.sync.details"].waitForExistence(timeout: 3))
        let done = app.buttons["watch.sync.done"]
        reveal(done, in: app)
        done.tap()
        returnToStoreHeader(in: app)
        switcher.tap()
        let costco = app.buttons["watch.store.10000000-0000-0000-0000-000000000002"]
        XCTAssertTrue(costco.waitForExistence(timeout: 3))
        assertHomeScope(in: app, identifier: "watch.home.stores")
        costco.tap()
        XCTAssertTrue(switcher.waitForExistence(timeout: 3))
        XCTAssertTrue(switcher.label.contains("Costco"))
    }

    func testSyncIconShowsDetailsWithoutRoutineBannerAndDismisses() {
        let app = launchFixture("syncWorking")
        let icon = syncButton(in: app)
        XCTAssertTrue(icon.waitForExistence(timeout: 5))
        XCTAssertTrue(icon.isHittable)
        XCTAssertTrue(icon.label.contains("iCloud working"))
        XCTAssertFalse(app.staticTexts["iCloud is working. Changes are saved on this device."].exists)
        screenshot("Watch compact working sync icon", app: app)
        icon.tap()
        let details = app.staticTexts["watch.sync.details"]
        XCTAssertTrue(details.waitForExistence(timeout: 3))
        XCTAssertTrue(details.label.contains("iCloud is working"))
        screenshot("Watch sync details", app: app)
        let done = app.buttons["watch.sync.done"]
        reveal(done, in: app)
        done.tap()
        XCTAssertTrue(icon.waitForExistence(timeout: 3))
        app.buttons["watch.cart.open"].tap()
        let cartBar = app.navigationBars["In cart"]
        XCTAssertTrue(cartBar.waitForExistence(timeout: 3))
        assertHomeScope(in: app, identifier: "watch.home.cart")
        let cartIcon = cartBar.children(matching: .button).matching(identifier: "watch.sync.open").element
        XCTAssertTrue(cartIcon.waitForExistence(timeout: 3))
        screenshot("Watch cart sync icon", app: app)
        XCTAssertTrue(cartIcon.isHittable)
    }

    private func assertHomeScope(in app: XCUIApplication, identifier: String = "watch.home.groceries",
                                 file: StaticString = #filePath, line: UInt = #line) {
        let scopes = app.descendants(matching: .any).matching(identifier: identifier)
        let unique = XCTNSPredicateExpectation(predicate: NSPredicate(format: "count == 1"), object: scopes)
        XCTAssertEqual(XCTWaiter.wait(for: [unique], timeout: 3), .completed, file: file, line: line)
        let scope = scopes.element
        XCTAssertEqual(scope.label, "Home, Home", file: file, line: line)
        XCTAssertTrue(scope.isHittable, file: file, line: line)
    }

    func testSyncAttentionIconPreservesErrorDetails() {
        let app = launchFixture("syncError")
        let icon = syncButton(in: app)
        XCTAssertTrue(icon.waitForExistence(timeout: 5))
        XCTAssertTrue(icon.label.contains("Sync needs attention"))
        screenshot("Watch compact sync attention", app: app)
        icon.tap()
        let details = app.staticTexts["watch.sync.details"]
        XCTAssertTrue(details.waitForExistence(timeout: 3))
        XCTAssertTrue(details.label.contains("iCloud storage is full"))
        screenshot("Watch actionable sync details", app: app)
    }

    func testSyncCompletionKeepsToolbarPositionAndNoStatusRows() {
        let app = launchFixture("syncChanges")
        let icon = syncButton(in: app)
        XCTAssertTrue(icon.waitForExistence(timeout: 5))
        let frame = icon.frame
        let bananas = app.buttons["watch.item.bananas"]
        reveal(bananas, in: app)
        bananas.swipeLeft()
        app.buttons["Add"].tap()
        returnToStoreHeader(in: app)
        let completed = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label CONTAINS %@", "Recent activity completed"), object: icon)
        XCTAssertEqual(XCTWaiter.wait(for: [completed], timeout: 5), .completed)
        XCTAssertEqual(icon.frame.minX, frame.minX, accuracy: 1)
        XCTAssertEqual(icon.frame.width, frame.width, accuracy: 1)
        XCTAssertFalse(app.staticTexts["Recent iCloud activity completed. This does not confirm another device has received your changes."].exists)
        screenshot("Watch completed sync stable toolbar", app: app)
    }

    func testSyncDetailsRemainUsableAtAccessibilityTextSize() {
        let app = XCUIApplication()
        app.launchEnvironment["SHOPPING_WATCH_FIXTURE"] = "syncError"
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        let icon = syncButton(in: app)
        XCTAssertTrue(icon.waitForExistence(timeout: 5))
        XCTAssertTrue(icon.isHittable)
        screenshot("Watch sync icon large text", app: app)
        icon.tap()
        XCTAssertTrue(app.staticTexts["watch.sync.details"].waitForExistence(timeout: 3))
        let done = app.buttons["watch.sync.done"]
        reveal(done, in: app)
        XCTAssertTrue(done.isHittable)
        screenshot("Watch sync details large text", app: app)
        done.tap()
        XCTAssertTrue(icon.waitForExistence(timeout: 3))
    }

    func testUnimportedReplicaShowsSetupWithoutDemoGroceries() {
        let app = launchDurableFixture("setup")
        XCTAssertTrue(app.staticTexts["Set up Shopping"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["watch.store.switch"].exists)
        screenshot("Watch isolated unimported replica setup", app: app)
    }

    func testStoreTitleSwitchAndNativeSwipeCart() {
        let app = launchFixture()
        let switcher = storeSwitcher(in: app)
        XCTAssertTrue(switcher.waitForExistence(timeout: 5))
        XCTAssertTrue(switcher.isHittable)
        XCTAssertLessThanOrEqual(switcher.frame.maxX, app.frame.maxX - 40)
        assertBottomAction(app.buttons["watch.cart.open"], in: app)
        assertBottomAction(app.buttons["watch.checkout.open"], in: app)
        screenshot("Watch compact grocery root", app: app)
        switcher.tap()
        let costco = app.buttons["watch.store.10000000-0000-0000-0000-000000000002"]
        XCTAssertTrue(costco.waitForExistence(timeout: 3))
        XCTAssertEqual(costco.value as? String, "0 only buy here, 2 can buy here")
        let traderJoes = app.buttons["watch.store.10000000-0000-0000-0000-000000000001"]
        XCTAssertEqual(traderJoes.value as? String, "Selected. 1 only buy here, 2 can buy here")
        screenshot("Watch store purchase counts", app: app)
        costco.tap()
        XCTAssertTrue(switcher.waitForExistence(timeout: 3))
        XCTAssertTrue(switcher.label.contains("Costco"))
        XCTAssertFalse(app.buttons["watch.item.strawberries"].exists)
        let bananas = app.buttons["watch.item.bananas"]
        reveal(bananas, in: app)
        bananas.swipeLeft()
        let add = app.buttons["Add"]
        XCTAssertTrue(add.waitForExistence(timeout: 3))
        add.tap()
        app.buttons["watch.cart.open"].tap()
        XCTAssertTrue(app.navigationBars["In cart"].waitForExistence(timeout: 3))
        reveal(bananas, in: app)
        screenshot("Watch cart with floating checkout", app: app)
        XCTAssertTrue(app.buttons["watch.checkout.open"].isEnabled)
        bananas.swipeLeft()
        app.buttons["Remove"].tap()
        XCTAssertFalse(bananas.exists)
    }

    func testPurchaseNoticeCardCheckoutAndRecovery() {
        let app = launchFixture()
        let cart = app.buttons["watch.cart.open"]
        XCTAssertTrue(cart.waitForExistence(timeout: 5))
        cart.tap()
        let milk = app.buttons["watch.item.milk"]
        reveal(milk, in: app)
        screenshot("Watch milk before card", app: app)
        milk.tap()
        XCTAssertTrue(app.navigationBars["Item"].waitForExistence(timeout: 3))
        let buyAnyway = app.buttons["watch.item.buyAnyway"]
        reveal(buyAnyway, in: app)
        screenshot("Watch already purchased choice", app: app)
        buyAnyway.tap()
        // A successful Buy anyway closes the card back to the cart list.
        XCTAssertTrue(app.navigationBars["Item"].waitForNonExistence(timeout: 5))
        app.buttons["watch.checkout.open"].tap()
        let confirm = app.buttons["watch.checkout.confirm"]
        reveal(confirm, in: app)
        screenshot("Watch captured checkout", app: app)
        confirm.tap()
        XCTAssertTrue(app.staticTexts["1 item cleared"].waitForExistence(timeout: 5))
        reveal(app.buttons["Done"], in: app)
        app.buttons["Done"].tap()
        XCTAssertTrue(app.staticTexts["Your cart is empty"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["watch.checkout.open"].isEnabled)
        app.navigationBars.buttons.firstMatch.tap()
        storeSwitcher(in: app).tap()
        let recent = app.buttons["Recently cleared"]
        reveal(recent, in: app)
        recent.tap()
        let restore = app.buttons["Restore items"]
        reveal(restore, in: app)
        restore.tap()
        app.buttons["Restore items"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Items restored"].waitForExistence(timeout: 5))
    }

    func testFinalCartRowClearsFloatingCheckout() {
        let app = XCUIApplication()
        app.launchEnvironment["SHOPPING_WATCH_FIXTURE"] = "fullCart"
        app.launch()
        XCTAssertTrue(app.buttons["watch.cart.open"].waitForExistence(timeout: 5))
        app.buttons["watch.cart.open"].tap()
        let last = app.buttons["watch.item.granola"]
        reveal(last, in: app)
        XCTAssertLessThanOrEqual(last.frame.maxY, app.buttons["watch.checkout.open"].frame.minY - 2)
        XCTAssertGreaterThanOrEqual(app.buttons["watch.checkout.open"].frame.height, 44)
        XCTAssertGreaterThanOrEqual(last.frame.height, 44)
        screenshot("Watch final row clear of checkout", app: app)
        last.tap()
        XCTAssertTrue(app.navigationBars["Item"].waitForExistence(timeout: 3))
    }

    func testUnconfirmedAddOffersCheckCartAndResolvesWithoutDuplicate() {
        let app = launchFixture("unconfirmedAdd")
        let bananas = app.buttons["watch.item.bananas"]
        reveal(bananas, in: app)
        bananas.tap()
        app.buttons["watch.item.add"].tap()
        let check = app.buttons["Check cart"]
        XCTAssertTrue(check.waitForExistence(timeout: 5))
        screenshot("Watch unconfirmed Add offers safe recovery", app: app)
        check.tap()
        assertReturnedToGroceries(app)
        app.buttons["watch.cart.open"].tap()
        reveal(bananas, in: app)
        XCTAssertEqual(app.buttons.matching(identifier: "watch.item.bananas").count, 1)
        bananas.tap()
        let remove = app.buttons["watch.item.remove"]
        reveal(remove, in: app)
        XCTAssertTrue(remove.isEnabled)
        XCTAssertFalse(app.staticTexts["watch.item.add.pending"].exists)
        let increase = app.buttons["Increase your quantity"]
        reveal(increase, in: app)
        XCTAssertTrue(increase.isEnabled)
        XCTAssertEqual(increase.value as? String, "3")
        screenshot("Watch confirmed cart after recovery", app: app)
        app.navigationBars["Item"].buttons["BackButton"].tap()
        assertReturnedToCart(app)
        reveal(bananas, in: app)
        XCTAssertEqual(app.buttons.matching(identifier: "watch.item.bananas").count, 1)
        XCTAssertTrue((bananas.value as? String ?? "").contains("Quantity 3"))
    }

    func testSlowCardAddShowsPendingQuantityBeforeSaveReturns() {
        let app = launchFixture("slowAdd")
        let granola = app.buttons["watch.item.granola"]
        reveal(granola, in: app)
        granola.tap()
        let increase = app.buttons["Increase your quantity"]
        reveal(increase, in: app)
        increase.tap()
        XCTAssertEqual(increase.value as? String, "1")
        let add = app.buttons["watch.item.add"]
        assertBottomAction(add, in: app)
        screenshot("Watch before optimistic card Add", app: app)
        add.tap()
        assertReturnedToGroceries(app)
        XCTAssertFalse(granola.exists)
        app.buttons["watch.cart.open"].tap()
        reveal(granola, in: app)
        XCTAssertTrue((granola.value as? String ?? "").contains("Saving your cart"))
        XCTAssertTrue((granola.value as? String ?? "").contains("Quantity 1"))
        XCTAssertFalse(app.buttons["watch.checkout.open"].isEnabled)
        granola.tap()
        let pending = app.staticTexts["watch.item.add.pending"]
        XCTAssertTrue(pending.waitForExistence(timeout: 3))
        XCTAssertFalse(add.exists)
        reveal(increase, in: app)
        XCTAssertTrue(increase.isEnabled)
        XCTAssertEqual(increase.value as? String, "1")
        screenshot("Watch pending card Add keeps quantity editable", app: app)
        app.navigationBars["Item"].buttons["BackButton"].tap()
        assertReturnedToCart(app)
        reveal(granola, in: app)
        waitForSavedCartItem(granola, timeout: 40)
        XCTAssertTrue((granola.value as? String ?? "").contains("Quantity 1"))
        screenshot("Watch completed optimistic card Add", app: app)
    }

    func testDifferentItemsAndPendingQuantityAndRemovalStayUsableDuringFirstSave() {
        // Only the first Add is held for 90 seconds. Later service commands run
        // normally; every pending assertion below must precede that first receipt.
        let app = launchFixture("rapidCartEdits")
        let bananas = app.buttons["watch.item.bananas"]
        let granola = app.buttons["watch.item.granola"]
        let milk = app.buttons["watch.item.milk"]
        reveal(bananas, in: app)
        bananas.swipeLeft()
        let swipeAdd = app.buttons["Add"]
        XCTAssertTrue(swipeAdd.waitForExistence(timeout: 3))
        XCTAssertTrue(swipeAdd.isEnabled)
        swipeAdd.tap()
        XCTAssertTrue(bananas.waitForNonExistence(timeout: 3))

        reveal(granola, in: app)
        granola.tap()
        let increase = app.buttons["Increase your quantity"]
        reveal(increase, in: app)
        XCTAssertTrue(increase.isEnabled)
        increase.tap()
        XCTAssertEqual(increase.value as? String, "1")
        let cardAdd = app.buttons["watch.item.add"]
        assertBottomAction(cardAdd, in: app)
        XCTAssertTrue(cardAdd.isEnabled)
        cardAdd.tap()
        assertReturnedToGroceries(app)
        XCTAssertFalse(granola.exists)
        let cart = app.buttons["watch.cart.open"]
        XCTAssertTrue(cart.label.contains("3 items"))
        cart.tap()
        reveal(bananas, in: app)
        XCTAssertTrue((bananas.value as? String ?? "").contains("Saving your cart"))
        XCTAssertTrue((bananas.value as? String ?? "").contains("Quantity 3"))
        reveal(granola, in: app)
        XCTAssertTrue((granola.value as? String ?? "").contains("Saving your cart"))
        XCTAssertTrue((granola.value as? String ?? "").contains("Quantity 1"))
        XCTAssertFalse(app.buttons["watch.checkout.open"].isEnabled)
        screenshot("Watch accepts a different item while first Add is held", app: app)

        granola.tap()
        reveal(increase, in: app)
        XCTAssertTrue(increase.isEnabled)
        increase.tap()
        XCTAssertEqual(increase.value as? String, "2")
        app.navigationBars["Item"].buttons["BackButton"].tap()
        assertReturnedToCart(app)
        reveal(bananas, in: app)
        XCTAssertTrue((bananas.value as? String ?? "").contains("Saving your cart"))
        bananas.tap()
        let remove = app.buttons["watch.item.remove"]
        reveal(remove, in: app)
        XCTAssertTrue(remove.isEnabled)
        remove.tap()
        assertReturnedToCart(app)
        XCTAssertFalse(bananas.exists)
        reveal(granola, in: app)
        XCTAssertTrue((granola.value as? String ?? "").contains("Quantity 2"))
        XCTAssertTrue((granola.value as? String ?? "").contains("Saving your cart"))
        XCTAssertFalse(app.buttons["watch.checkout.open"].isEnabled)
        screenshot("Watch pending quantity and Remove apply before first save", app: app)

        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"),
                                              object: app.buttons["watch.checkout.open"])
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 60), .completed)
        waitForSavedCartItem(granola)
        XCTAssertTrue((granola.value as? String ?? "").contains("Quantity 2"))
        XCTAssertEqual(app.buttons.matching(identifier: "watch.item.granola").count, 1)
        XCTAssertFalse(bananas.exists)
        reveal(milk, in: app)
        XCTAssertEqual(app.buttons.matching(identifier: "watch.item.milk").count, 1)
        XCTAssertTrue((milk.value as? String ?? "").contains("Quantity 2"))
        XCTAssertFalse(app.buttons["OK"].exists)
        screenshot("Watch consecutive cart edits committed without duplicates", app: app)
        app.navigationBars["In cart"].buttons["BackButton"].tap()
        XCTAssertTrue(cart.waitForExistence(timeout: 3))
        XCTAssertTrue(cart.label.contains("2 items"))
        reveal(bananas, in: app)
        XCTAssertTrue(bananas.isEnabled)
        XCTAssertFalse(granola.exists)
    }

    func testThreeConsecutiveCardAddsQueueBehindHeldFirstSave() {
        // Only the first Add is held; every later tap must still be accepted at once.
        let app = launchFixture("rapidCartEdits")
        let cart = app.buttons["watch.cart.open"]
        for (index, id) in ["bananas", "strawberries", "granola"].enumerated() {
            let row = app.buttons["watch.item.\(id)"]
            reveal(row, in: app)
            row.tap()
            let add = app.buttons["watch.item.add"]
            XCTAssertTrue(add.waitForExistence(timeout: 3), "Add \(index + 1) offered")
            XCTAssertTrue(add.isEnabled, "Add \(index + 1) enabled")
            add.tap()
            assertReturnedToGroceries(app)
            XCTAssertFalse(row.exists, "Add \(index + 1) accepted")
            XCTAssertTrue(cart.label.contains("\(index + 2) items"), cart.label)
        }
        screenshot("Watch accepted three consecutive card Adds", app: app)
    }

    func testSlowSwipeAddMovesToCartBeforeSaveReturns() {
        let app = launchFixture("slowAdd")
        let bananas = app.buttons["watch.item.bananas"]
        reveal(bananas, in: app)
        screenshot("Watch before optimistic swipe Add", app: app)
        bananas.swipeLeft()
        let add = app.buttons["Add"]
        XCTAssertTrue(add.waitForExistence(timeout: 3))
        add.tap()
        XCTAssertTrue(bananas.waitForNonExistence(timeout: 3))
        let cart = app.buttons["watch.cart.open"]
        XCTAssertTrue(cart.label.contains("2 items"))
        cart.tap()
        reveal(bananas, in: app)
        XCTAssertTrue((bananas.value as? String ?? "").contains("Saving your cart"))
        XCTAssertTrue((bananas.value as? String ?? "").contains("Quantity 3"))
        XCTAssertFalse(app.buttons["watch.checkout.open"].isEnabled)
        screenshot("Watch pending swipe Add already in cart", app: app)
        let completed = NSPredicate(format: "value CONTAINS %@ AND NOT value CONTAINS %@", "In your cart", "Saving")
        expectation(for: completed, evaluatedWith: bananas)
        waitForExpectations(timeout: 40)
        XCTAssertEqual(app.buttons.matching(identifier: "watch.item.bananas").count, 1)
        screenshot("Watch completed optimistic swipe Add", app: app)
    }

    func testCompactItemControlsAndPinnedAdd() {
        let app = launchFixture()
        let granola = app.buttons["watch.item.granola"]
        reveal(granola, in: app)
        XCTAssertLessThanOrEqual(granola.frame.maxY, app.buttons["watch.cart.open"].frame.minY - 2)
        granola.tap()
        XCTAssertTrue(app.navigationBars["Item"].waitForExistence(timeout: 3))
        screenshot("Watch compact item summary", app: app)
        let add = app.buttons["watch.item.add"]
        assertBottomAction(add, in: app)
        let increase = app.buttons["Increase your quantity"]
        reveal(increase, in: app)
        XCTAssertGreaterThanOrEqual(increase.frame.height, 44)
        XCTAssertGreaterThanOrEqual(increase.frame.width, 44)
        XCTAssertLessThanOrEqual(increase.frame.width, 60)
        increase.tap()
        XCTAssertEqual(increase.value as? String, "1")
        let clear = app.buttons["Clear quantity"]
        reveal(clear, in: app)
        XCTAssertLessThanOrEqual(clear.frame.maxY, add.frame.minY - 2)
        screenshot("Watch compact item and floating add", app: app)
        add.tap()
        assertReturnedToGroceries(app)
        XCTAssertFalse(granola.exists)
        app.buttons["watch.cart.open"].tap()
        reveal(granola, in: app)
        XCTAssertTrue((granola.value as? String ?? "").contains("Quantity 1"))
    }

    func testFailedCardAddKeepsDraftAndAllowsRetry() {
        let app = XCUIApplication()
        app.launchEnvironment["SHOPPING_WATCH_FIXTURE"] = "addFailure"
        app.launch()
        let granola = app.buttons["watch.item.granola"]
        reveal(granola, in: app)
        granola.tap()
        XCTAssertTrue(app.navigationBars["Item"].waitForExistence(timeout: 3))
        let increase = app.buttons["Increase your quantity"]
        reveal(increase, in: app)
        increase.tap()
        increase.tap()
        XCTAssertEqual(increase.value as? String, "2")
        let add = app.buttons["watch.item.add"]
        add.tap()
        XCTAssertTrue(app.buttons["OK"].waitForExistence(timeout: 5))
        XCTAssertGreaterThan(app.staticTexts.matching(NSPredicate(
            format: "label == %@", "Preview add failed. Your cart is unchanged. Try again."
        )).count, 0)
        screenshot("Watch failed Add returns to groceries with recovery", app: app)
        app.buttons["OK"].tap()
        assertReturnedToGroceries(app)
        reveal(granola, in: app)
        granola.tap()
        XCTAssertTrue(app.navigationBars["Item"].waitForExistence(timeout: 3))
        reveal(increase, in: app)
        XCTAssertEqual(increase.value as? String, "2")
        XCTAssertTrue(add.isEnabled)
        add.tap()
        assertReturnedToGroceries(app)
        XCTAssertFalse(granola.exists)
        app.buttons["watch.cart.open"].tap()
        reveal(granola, in: app)
        XCTAssertTrue((granola.value as? String ?? "").contains("Quantity 2"))
    }

    func testSwipeAddFailureShowsFeedbackAndRetryAddsOnce() {
        let app = launchFixture("addFailure")
        let bananas = app.buttons["watch.item.bananas"]
        reveal(bananas, in: app)
        bananas.swipeLeft()
        let add = app.buttons["Add"]
        XCTAssertTrue(add.waitForExistence(timeout: 3))
        XCTAssertTrue(add.isEnabled)
        add.tap()
        XCTAssertTrue(app.buttons["OK"].waitForExistence(timeout: 5))
        XCTAssertGreaterThan(app.staticTexts.matching(NSPredicate(format: "label == %@",
            "Preview add failed. Your cart is unchanged. Try again.")).count, 0)
        screenshot("Watch swipe Add failure feedback", app: app)
        app.buttons["OK"].tap()
        reveal(bananas, in: app)
        bananas.swipeLeft()
        XCTAssertTrue(add.waitForExistence(timeout: 3))
        add.tap()
        let disappeared = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: bananas)
        XCTAssertEqual(XCTWaiter.wait(for: [disappeared], timeout: 5), .completed)
        app.buttons["watch.cart.open"].tap()
        reveal(bananas, in: app)
        XCTAssertEqual(app.buttons.matching(identifier: "watch.item.bananas").count, 1)
        XCTAssertTrue((bananas.value as? String ?? "").contains("Quantity 3"))
    }

    func testDurableSwipeAddPreservesPrivateQuantityAfterRelaunch() {
        let app = launchDurableFixture("ready")
        selectMarketIfNeeded(app)
        let milk = app.buttons.matching(NSPredicate(format: "label == %@", "Milk")).element
        reveal(milk, in: app)
        milk.swipeLeft()
        let add = app.buttons["Add"]
        XCTAssertTrue(add.waitForExistence(timeout: 3))
        XCTAssertTrue(add.isEnabled)
        add.tap()
        let disappeared = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: milk)
        XCTAssertEqual(XCTWaiter.wait(for: [disappeared], timeout: 5), .completed)
        app.buttons["watch.cart.open"].tap()
        reveal(milk, in: app)
        waitForSavedCartItem(milk)
        let quantity = milk.value as? String
        XCTAssertNotNil(quantity)
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label == %@", "Milk")).count, 1)
        screenshot("Watch durable swipe Add cart", app: app)
        app.terminate()
        app.launch()
        selectMarketIfNeeded(app)
        XCTAssertFalse(milk.exists)
        app.buttons["watch.cart.open"].tap()
        reveal(milk, in: app)
        XCTAssertEqual(milk.value as? String, quantity)
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label == %@", "Milk")).count, 1)
    }

    func testDurableRapidAddsThenRapidRemovesReportNoProblem() {
        let app = launchDurableFixture("rapid")
        selectMarketIfNeeded(app)
        let names = ["Bread", "Eggs", "Milk"]
        func row(_ name: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label == %@", name)).element }
        for name in names {
            reveal(row(name), in: app)
            row(name).swipeLeft()
            app.buttons["Add"].tap()
        }
        let cart = app.buttons["watch.cart.open"]
        XCTAssertTrue(cart.label.contains("3 items"), cart.label)
        cart.tap()
        XCTAssertTrue(app.navigationBars["In cart"].waitForExistence(timeout: 3))
        // No wait for any save: each Remove follows its Add as fast as the UI allows.
        for name in names {
            reveal(row(name), in: app)
            row(name).swipeLeft()
            app.buttons["Remove"].tap()
            XCTAssertTrue(row(name).waitForNonExistence(timeout: 3), "\(name) removed at once")
        }
        XCTAssertTrue(app.staticTexts["Your cart is empty"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["OK"].waitForExistence(timeout: 3), "No problem is reported")
        screenshot("Watch rapid adds then removes leave an empty cart", app: app)
        app.navigationBars.buttons.firstMatch.tap()
        for name in names {
            reveal(row(name), in: app)
            XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label == %@", name)).count, 1, "\(name) back once")
        }
        app.terminate()
        app.launch()
        selectMarketIfNeeded(app)
        XCTAssertTrue(cart.waitForExistence(timeout: 5))
        XCTAssertTrue(cart.label.contains("0 items"), cart.label)
    }

    func testDurableCardAddDismissesAndQuantitySurvivesRelaunch() {
        let app = launchDurableFixture("ready")
        selectMarketIfNeeded(app)
        let milk = app.buttons.matching(NSPredicate(format: "label == %@", "Milk")).element
        reveal(milk, in: app)
        let groceryIdentifier = milk.identifier
        milk.tap()
        XCTAssertTrue(app.navigationBars["Item"].waitForExistence(timeout: 3))
        let increase = app.buttons["Increase your quantity"]
        reveal(increase, in: app)
        increase.tap()
        increase.tap()
        XCTAssertEqual(increase.value as? String, "2")
        app.buttons["watch.item.add"].tap()
        assertReturnedToGroceries(app)
        XCTAssertFalse(milk.exists)
        app.buttons["watch.cart.open"].tap()
        reveal(milk, in: app)
        XCTAssertTrue((milk.value as? String ?? "").contains("Quantity 2"))
        waitForSavedCartItem(milk)
        let cartIdentifier = milk.identifier
        XCTAssertNotEqual(cartIdentifier, groceryIdentifier)
        app.terminate()
        app.launch()
        selectMarketIfNeeded(app)
        app.buttons["watch.cart.open"].tap()
        reveal(milk, in: app)
        XCTAssertEqual(milk.identifier, cartIdentifier)
        XCTAssertTrue((milk.value as? String ?? "").contains("Quantity 2"))
        screenshot("Watch durable card add after relaunch", app: app)
    }

    func testEmptyListKeepsActionsAtScreenBottom() {
        let app = XCUIApplication()
        app.launchEnvironment["SHOPPING_WATCH_FIXTURE"] = "empty"
        app.launch()
        let cart = app.buttons["watch.cart.open"]
        XCTAssertTrue(cart.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["watch.store.switch"].isHittable)
        XCTAssertTrue(app.buttons["watch.sync.open"].isHittable)
        XCTAssertTrue(app.staticTexts["Nothing to get here"].exists)
        assertBottomAction(cart, in: app)
        assertBottomAction(app.buttons["watch.checkout.open"], in: app)
        screenshot("Watch empty grocery bottom actions", app: app)
        cart.tap()
        XCTAssertTrue(app.staticTexts["Your cart is empty"].waitForExistence(timeout: 3))
        assertBottomAction(app.buttons["watch.checkout.open"], in: app)
        XCTAssertFalse(app.buttons["watch.checkout.open"].isEnabled)
    }

    func testLongNameRemainsAccessibleAtLargeText() {
        let app = XCUIApplication()
        app.launchEnvironment["SHOPPING_WATCH_FIXTURE"] = "longNames"
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        let item = app.buttons["watch.item.bananas"]
        reveal(item, in: app, allowOversizedRow: true)
        XCTAssertEqual(item.label, "Organic Fair Trade Cavendish Bananas")
        XCTAssertTrue((item.value as? String ?? "").contains("Can buy here"))
        screenshot("Watch long name large text", app: app)
        item.tap()
        XCTAssertTrue(app.navigationBars["Item"].waitForExistence(timeout: 3))
        screenshot("Watch long item detail large text", app: app)
        app.navigationBars.buttons.firstMatch.tap()
        storeSwitcher(in: app).tap()
        let costco = app.buttons["watch.store.10000000-0000-0000-0000-000000000002"]
        reveal(costco, in: app)
        XCTAssertEqual(costco.value as? String, "0 only buy here, 2 can buy here")
        screenshot("Watch store counts large text", app: app)
    }

    func testFailedCheckoutShowsErrorAndKeepsPreviewForRetry() {
        let app = XCUIApplication()
        app.launchEnvironment["SHOPPING_WATCH_FIXTURE"] = "saveFailure"
        app.launch()
        let checkout = app.buttons["watch.checkout.open"]
        XCTAssertTrue(checkout.waitForExistence(timeout: 5))
        checkout.tap()
        let confirm = app.buttons["watch.checkout.confirm"]
        reveal(confirm, in: app)
        confirm.tap()
        // watchOS presents native alerts as a full-screen table, not XCUIElementTypeAlert.
        XCTAssertTrue(app.buttons["OK"].waitForExistence(timeout: 5))
        XCTAssertGreaterThan(app.staticTexts.matching(NSPredicate(
            format: "label == %@", "Preview save failed. Your cart is unchanged. Try again."
        )).count, 0)
        screenshot("Watch checkout save failure", app: app)
        app.buttons["OK"].tap()
        reveal(confirm, in: app)
        confirm.tap()
        XCTAssertTrue(app.staticTexts["3 items cleared"].waitForExistence(timeout: 5))
    }

    func testDurableQuantityCheckoutRelaunchAndRestore() {
        let app = launchDurableFixture("ready")
        selectMarketIfNeeded(app)
        let milk = app.buttons.matching(NSPredicate(format: "label == %@", "Milk")).element
        reveal(milk, in: app)
        milk.swipeLeft()
        app.buttons["Add"].tap()
        app.buttons["watch.cart.open"].tap()
        reveal(milk, in: app)
        milk.tap()
        let increase = app.buttons["Increase your quantity"]
        reveal(increase, in: app)
        increase.tap()
        XCTAssertTrue(app.staticTexts["1"].waitForExistence(timeout: 3))
        increase.tap()
        XCTAssertTrue(app.staticTexts["2"].waitForExistence(timeout: 3))
        app.navigationBars["Item"].buttons["BackButton"].tap()
        assertReturnedToCart(app)
        reveal(milk, in: app)
        waitForSavedCartItem(milk)
        XCTAssertTrue((milk.value as? String ?? "").contains("Quantity 2"))
        app.terminate()
        app.launch()
        selectMarketIfNeeded(app)
        app.buttons["watch.cart.open"].tap()
        reveal(milk, in: app)
        XCTAssertTrue((milk.value as? String ?? "").contains("Quantity 2"))
        app.buttons["watch.checkout.open"].tap()
        let confirm = app.buttons["watch.checkout.confirm"]
        reveal(confirm, in: app)
        confirm.tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5))
        app.terminate()
        app.launch()
        selectMarketIfNeeded(app)
        app.buttons["watch.cart.open"].tap()
        XCTAssertTrue(app.staticTexts["Your cart is empty"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        openHistory(app)
        let restore = app.buttons["Restore items"]
        reveal(restore, in: app)
        restore.tap()
        app.buttons["Restore items"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5))
        app.terminate()
        app.launch()
        selectMarketIfNeeded(app)
        app.buttons["watch.cart.open"].tap()
        reveal(milk, in: app)
        XCTAssertTrue((milk.value as? String ?? "").contains("Quantity 2"))
        screenshot("Durable cart restored after relaunch", app: app)
    }

    /// SHOPPING-279: an invited shopper's Watch away from its phone. Verification
    /// never answers and another shopper's presence is still importing.
    func testDurableOfflineParticipantChecksOutAndRestoresAcrossRelaunch() {
        let app = launchDurableFixture("offline")
        selectMarketIfNeeded(app)
        let milk = app.buttons.matching(NSPredicate(format: "label == %@", "Milk")).element
        reveal(milk, in: app)
        milk.swipeLeft()
        app.buttons["Add"].tap()
        app.buttons["watch.cart.open"].tap()
        reveal(milk, in: app)
        waitForSavedCartItem(milk)
        let checkout = app.buttons["watch.checkout.open"]
        XCTAssertTrue(checkout.isEnabled)
        checkout.tap()
        let confirm = app.buttons["watch.checkout.confirm"]
        reveal(confirm, in: app)
        confirm.tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5))
        screenshot("Offline participant checkout saved", app: app)
        app.terminate()
        app.launch()
        selectMarketIfNeeded(app)
        app.buttons["watch.cart.open"].tap()
        XCTAssertTrue(app.staticTexts["Your cart is empty"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        openHistory(app)
        let restore = app.buttons["Restore items"]
        reveal(restore, in: app)
        XCTAssertTrue(restore.isEnabled)
        restore.tap()
        app.buttons["Restore items"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5))
        app.terminate()
        app.launch()
        selectMarketIfNeeded(app)
        app.buttons["watch.cart.open"].tap()
        reveal(milk, in: app)
        XCTAssertTrue(milk.exists)
        screenshot("Offline participant cart restored after relaunch", app: app)
    }

    func testDurableMissingAndRevokedHouseholdRetainPrivateCleanupAndHistory() {
        for scenario in ["missing", "revoked"] {
            let app = launchDurableFixture(scenario)
            if app.buttons["watch.cart.open"].waitForExistence(timeout: 3) {
                app.buttons["watch.cart.open"].tap()
            } else {
                let retained = app.buttons["Your cart"]
                reveal(retained, in: app)
                retained.tap()
            }
            let milk = app.buttons.matching(NSPredicate(format: "label == %@", "Milk")).element
            reveal(milk, in: app)
            XCTAssertFalse(app.buttons["watch.checkout.open"].isEnabled)
            milk.swipeLeft()
            app.buttons["Remove"].tap()
            XCTAssertTrue(app.staticTexts["Your cart is empty"].waitForExistence(timeout: 5))
            app.terminate()
            app.launch()
            if app.buttons["watch.cart.open"].waitForExistence(timeout: 3) {
                app.buttons["watch.cart.open"].tap()
                XCTAssertTrue(app.staticTexts["Your cart is empty"].waitForExistence(timeout: 5))
                app.navigationBars.buttons.firstMatch.tap()
            } else {
                XCTAssertFalse(app.buttons["Your cart"].exists)
            }
            openHistory(app)
            let restore = app.buttons["Restore items"]
            reveal(restore, in: app, allowDisabled: true)
            XCTAssertFalse(restore.isEnabled)
            screenshot("Retained history with " + scenario + " household", app: app)
            app.terminate()
        }
    }

    func testDurableEmptyHouseholdDiffersFromMissingSetup() {
        let setup = launchDurableFixture("setup")
        XCTAssertTrue(setup.staticTexts["Set up Shopping"].waitForExistence(timeout: 5))
        XCTAssertFalse(setup.buttons["watch.cart.open"].exists)
        setup.terminate()
        let empty = launchDurableFixture("empty")
        selectMarketIfNeeded(empty)
        XCTAssertTrue(empty.buttons["watch.cart.open"].exists)
        XCTAssertFalse(empty.staticTexts["Set up Shopping"].exists)
        XCTAssertFalse(empty.buttons["watch.checkout.open"].isEnabled)
    }

    private func launchDurableFixture(_ scenario: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["SHOPPING_WATCH_DURABLE_FIXTURE"] = scenario
        app.launchEnvironment["SHOPPING_WATCH_TEST_ID"] = UUID().uuidString
        addTeardownBlock {
            app.terminate()
            app.launchEnvironment["SHOPPING_WATCH_DURABLE_FIXTURE"] = "cleanup"
            app.launch()
            XCTAssertTrue(app.staticTexts["Set up Shopping"].waitForExistence(timeout: 5))
            app.terminate()
        }
        app.launch()
        return app
    }

    private func assertReturnedToGroceries(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let dismissed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"),
            object: app.navigationBars["Item"])
        XCTAssertEqual(XCTWaiter.wait(for: [dismissed], timeout: 5), .completed, file: file, line: line)
        XCTAssertTrue(app.buttons["watch.cart.open"].isHittable, file: file, line: line)
    }

    private func assertReturnedToCart(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(app.navigationBars["Item"].waitForNonExistence(timeout: 5), file: file, line: line)
        XCTAssertTrue(app.navigationBars["In cart"].waitForExistence(timeout: 3), file: file, line: line)
    }

    private func waitForSavedCartItem(_ item: XCUIElement, timeout: TimeInterval = 5,
                                     file: StaticString = #filePath, line: UInt = #line) {
        let committed = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == true AND value CONTAINS %@ AND NOT value CONTAINS %@",
                                   "In your cart", "Saving"), object: item)
        XCTAssertEqual(XCTWaiter.wait(for: [committed], timeout: timeout), .completed, file: file, line: line)
    }

    private func selectMarketIfNeeded(_ app: XCUIApplication) {
        if !app.buttons["watch.cart.open"].waitForExistence(timeout: 3) {
            let market = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Market")).element
            XCTAssertTrue(market.waitForExistence(timeout: 3))
            market.tap()
        }
        XCTAssertTrue(app.buttons["watch.cart.open"].waitForExistence(timeout: 5))
    }

    private func openHistory(_ app: XCUIApplication) {
        // Missing/revoked households already show the chooser without a grocery header.
        if app.buttons["watch.cart.open"].exists {
            storeSwitcher(in: app).tap()
        }
        let history = app.buttons["Recently cleared"]
        reveal(history, in: app)
        history.tap()
        XCTAssertTrue(app.navigationBars["Recently cleared"].waitForExistence(timeout: 3))
    }

    private func storeSwitcher(in app: XCUIApplication) -> XCUIElement {
        returnToStoreHeader(in: app)
        return app.buttons["watch.store.switch"]
    }

    private func returnToStoreHeader(in app: XCUIApplication) {
        let switcher = app.buttons["watch.store.switch"]
        for _ in 0..<20 {
            if switcher.exists && switcher.isHittable && switcher.frame.minY >= 30 { return }
            XCUIDevice.shared.rotateDigitalCrown(delta: -0.8)
        }
        XCTFail("Store header did not return at the top")
    }

    private func syncButton(in app: XCUIApplication) -> XCUIElement {
        // Toolbar wrappers repeat identifiers; the scrolling grocery row does not.
        let toolbar = app.navigationBars.children(matching: .button).matching(identifier: "watch.sync.open")
        return toolbar.count == 1 ? toolbar.element : app.buttons["watch.sync.open"]
    }

    private func launchFixture(_ scenario: String = "populated") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["SHOPPING_WATCH_FIXTURE"] = scenario
        app.launch()
        return app
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication, allowOversizedRow: Bool = false, allowDisabled: Bool = false) {
        func viewport() -> (top: CGFloat, bottom: CGFloat) {
            let confirmation = app.navigationBars["Check out"]
            let navigation = confirmation.exists ? confirmation : app.navigationBars.firstMatch
            let checkout = app.buttons["watch.checkout.open"]
            let cart = app.buttons["watch.cart.open"]
            let add = app.buttons["watch.item.add"]
            let pending = app.staticTexts["watch.item.add.pending"]
            // A disabled checkout still occupies space beside the enabled View cart button.
            // A presented confirmation has no footer; underlying root controls may remain in AX.
            let footerVisible = !confirmation.exists && checkout.exists
                && (checkout.isHittable || (cart.exists && cart.isHittable))
            let footerTop = footerVisible
                ? min(checkout.frame.minY, cart.exists && cart.isHittable ? cart.frame.minY : checkout.frame.minY)
                : add.exists && add.isHittable ? add.frame.minY
                : pending.exists && pending.isHittable ? pending.frame.minY : app.frame.maxY + 2
            return (navigation.exists ? navigation.frame.maxY : 30, footerTop - 2)
        }
        func isClear() -> Bool {
            guard element.exists && (element.isHittable || allowDisabled) else { return false }
            let bounds = viewport()
            if allowOversizedRow && element.frame.height > bounds.bottom - bounds.top {
                let visibleHeight = min(element.frame.maxY, bounds.bottom) - max(element.frame.minY, bounds.top)
                return visibleHeight >= 44 && element.frame.midY > bounds.top && element.frame.midY < bounds.bottom
            }
            return element.frame.minY >= bounds.top && element.frame.maxY <= bounds.bottom
        }
        var previousDirection: Bool?
        var needsFineAlignment = false
        for _ in 0..<24 {
            if isClear() { return }
            let bounds = viewport()
            let oversized = element.exists && allowOversizedRow && element.frame.height > bounds.bottom - bounds.top
            let isAbove = element.exists && (oversized
                ? element.frame.midY < (bounds.top + bounds.bottom) / 2
                : element.frame.minY < bounds.top)
            let distance: CGFloat
            if !element.exists { distance = .infinity }
            else if oversized { distance = abs(element.frame.midY - (bounds.top + bounds.bottom) / 2) }
            else { distance = isAbove ? bounds.top - element.frame.minY : element.frame.maxY - bounds.bottom }
            if element.exists && !oversized {
                if let previousDirection, previousDirection != isAbove { needsFineAlignment = true }
                previousDirection = isAbove
            }
            // Normal steps cross native list snap points. After overshooting a measured
            // row, align finely across the remaining distance. On 42mm at large
            // text the valid alignment window is only 9 points; a 0.3 step can
            // overshoot it repeatedly even from 40 points away. Keep the same
            // full clear-frame / oversized-row checks.
            let rotation = element.exists && !oversized
                ? (needsFineAlignment && distance <= 60 ? 0.05 : distance > 60 ? 0.6 : 0.3)
                : 0.15
            XCUIDevice.shared.rotateDigitalCrown(delta: isAbove ? -rotation : rotation)
        }
        screenshot("Unreachable element", app: app)
        XCTAssertTrue(isClear())
    }

    private func assertBottomAction(_ action: XCUIElement, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(action.exists, file: file, line: line)
        XCTAssertGreaterThanOrEqual(action.frame.maxY, app.frame.maxY - 24, file: file, line: line)
        XCTAssertLessThanOrEqual(action.frame.maxY, app.frame.maxY, file: file, line: line)
        XCTAssertGreaterThanOrEqual(action.frame.height, 44, file: file, line: line)
    }

    private func screenshot(_ name: String, app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
