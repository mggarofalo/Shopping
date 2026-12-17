import XCTest
@testable import Shopping

/// Add to Groceries' Save and Add: the sheet's own refusal rules over a `CatalogAddCommand`
/// capture, and the grocery an applied add leads to (SHOPPING-436).
@MainActor
final class GroceryCatalogAddRulesTests: XCTestCase {
    private struct Fixture {
        let service: NeedService
        let householdID: UUID
        let listID: UUID

        func command(selectedStoreID: UUID? = nil, categoryID: UUID? = nil) -> CatalogAddCommand {
            CatalogAddCommand(
                service: service, householdID: householdID, listID: listID,
                selectedStoreID: selectedStoreID,
                scopeConstraint: CatalogAddScopeConstraint(
                    purchaseFilter: PurchaseFilter(selectedStoreID: selectedStoreID),
                    categoryID: categoryID, urgentOnly: false, newNeedUrgency: .normal))
        }
    }

    private func makeFixture() throws -> Fixture {
        let persistence = try PersistenceController(storeURL: FileManager.default.temporaryDirectory
            .appendingPathComponent("ShoppingGroceryCatalogAddRulesTests-\(UUID().uuidString).sqlite"))
        let service = NeedService(persistence: persistence)
        let home = try service.createHousehold()
        return Fixture(service: service, householdID: home.householdID, listID: home.listID)
    }

    func testAnItemAlreadyInTheCartIsRefused() async throws {
        let fixture = try makeFixture()
        let itemID = try fixture.service.createItem(name: "Rice", householdID: fixture.householdID)
        let needID = try fixture.service.addRememberedNeed(itemID: itemID, listID: fixture.listID)
        try fixture.service.setCarted(true, needID: needID)

        let preview = try await fixture.command().capture(itemIDs: [itemID])

        XCTAssertEqual(GroceryCatalogAddView.savedItemRefusal(preview),
                       "This item is already in the cart. Choose it from the search results to view it.")
    }

    func testAnItemOutsideTheFiltersIsRefused() async throws {
        let fixture = try makeFixture()
        let frozen = try fixture.service.createCategory(name: "Frozen", householdID: fixture.householdID)
        let itemID = try fixture.service.createItem(name: "Rice", householdID: fixture.householdID)

        let preview = try await fixture.command(categoryID: frozen).capture(itemIDs: [itemID])

        XCTAssertEqual(GroceryCatalogAddView.savedItemRefusal(preview),
                       "It doesn’t match the filters Groceries is showing.")
    }

    func testAnItemIneligibleAtTheStoreIsSkippedAndExplained() async throws {
        let fixture = try makeFixture()
        let costco = try fixture.service.createStore(name: "Costco", householdID: fixture.householdID)
        let publix = try fixture.service.createStore(name: "Publix", householdID: fixture.householdID)
        let itemID = try fixture.service.createCatalogItem(
            values: CatalogItemValues(name: "Rice", notes: "", categoryID: nil, anyStore: false, storeIDs: [costco]),
            householdID: fixture.householdID)
        let command = fixture.command(selectedStoreID: publix)

        let preview = try await command.capture(itemIDs: [itemID])
        XCTAssertNil(GroceryCatalogAddView.savedItemRefusal(preview))
        let result = try await command.apply(preview.token, renewCarted: false)

        XCTAssertNil(GroceryCatalogAddView.savedItemCompletion(result))
        XCTAssertEqual(CatalogAddCopy.result(result), "Skipped 1 unavailable at this store.")
    }

    func testAnAddedOrExistingGroceryCompletesTheSheet() async throws {
        let fixture = try makeFixture()
        let rice = try fixture.service.createItem(name: "Rice", householdID: fixture.householdID)
        let beans = try fixture.service.createItem(name: "Beans", householdID: fixture.householdID)
        let beansNeed = try fixture.service.addRememberedNeed(itemID: beans, listID: fixture.listID)
        let command = fixture.command()

        let ricePreview = try await command.capture(itemIDs: [rice])
        XCTAssertNil(GroceryCatalogAddView.savedItemRefusal(ricePreview))
        let added = try await command.apply(ricePreview.token, renewCarted: false)
        let beansPreview = try await command.capture(itemIDs: [beans])
        XCTAssertNil(GroceryCatalogAddView.savedItemRefusal(beansPreview))
        let existing = try await command.apply(beansPreview.token, renewCarted: false)

        XCTAssertEqual(GroceryCatalogAddView.savedItemCompletion(added), .added(try XCTUnwrap(added.addedNeedIDs.first)))
        XCTAssertEqual(GroceryCatalogAddView.savedItemCompletion(existing), .focusExisting(beansNeed))
    }
}
