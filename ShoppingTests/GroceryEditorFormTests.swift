import CoreData
import Foundation
import Testing
@testable import Shopping

@MainActor
@Suite("Grocery editor form", .tags(.unit, .persistence))
struct GroceryEditorFormTests {
    private struct Fixture {
        let persistence: PersistenceController
        let service: NeedService
        let ids: (householdID: UUID, listID: UUID)

        init() throws {
            persistence = try PersistenceController(inMemory: true)
            service = NeedService(persistence: persistence)
            ids = try service.createHousehold()
        }

        func need(_ id: UUID) throws -> Need {
            let request = Need.fetchRequest()
            request.predicate = NSPredicate(format: "id == %@", id as CVarArg)
            return try #require(try persistence.container.viewContext.fetch(request).first)
        }

        func scope(storeID: UUID? = nil) -> GroceryAddScope {
            GroceryAddScope(householdID: ids.householdID, listID: ids.listID,
                selectedStoreID: storeID, selectedStoreName: storeID.map { _ in "Costco" })
        }
    }

    @Test("A new item opens blank, remembered, for any store")
    func newItemSeeding() throws {
        let fixture = try Fixture()
        let form = GroceryEditorForm(target: GroceryEditorTarget(scope: fixture.scope(), need: nil))
        #expect(form.remembered)
        #expect(form.name.isEmpty && form.catalogNotes.isEmpty && form.purchaseNotes.isEmpty)
        #expect(form.quantityText.isEmpty && form.quantity == nil)
        #expect(form.urgency == .normal)
        #expect(form.categoryID == nil && form.personID == nil)
        #expect(form.storeIDs.isEmpty && form.anyStore)
        #expect(form.catalogSearch.isEmpty && form.selectedCatalogItemID == nil)
    }

    @Test("A new item takes the target's prefills and selected store")
    func newItemPrefills() throws {
        let fixture = try Fixture()
        let storeID = UUID(), personID = UUID()
        let form = GroceryEditorForm(target: GroceryEditorTarget(
            scope: fixture.scope(storeID: storeID), need: nil, prefilledName: "Milk",
            initiallyRemembered: false, prefilledPersonID: personID))
        #expect(!form.remembered)
        #expect(form.name == "Milk")
        #expect(form.personID == personID)
        #expect(form.storeIDs == [storeID] && !form.anyStore)
    }

    @Test("Editing a remembered need seeds from its item and need")
    func rememberedNeedSeeding() throws {
        let fixture = try Fixture()
        let s = fixture.service, h = fixture.ids.householdID, l = fixture.ids.listID
        let storeID = try s.createStore(name: "Costco", householdID: h)
        let categoryID = try s.createCategory(name: "Dairy", householdID: h)
        let personID = try s.createPerson(name: "Beka", householdID: h)
        let created = try s.createRememberedGrocery(householdID: h, listID: l,
            catalog: CatalogItemValues(name: "Milk", notes: "Whole", categoryID: categoryID,
                anyStore: false, storeIDs: [storeID]),
            need: RememberedNeedValues(quantity: 2, purchaseNotes: "Two gallons", urgency: .urgent),
            personID: personID)
        let need = try fixture.need(created.needID)

        let form = GroceryEditorForm(target: GroceryEditorTarget(scope: fixture.scope(), need: need,
            prefilledName: "Ignored", initiallyRemembered: false, prefilledPersonID: UUID()))
        #expect(form.remembered)
        #expect(form.name == "Milk" && form.catalogNotes == "Whole" && form.purchaseNotes == "Two gallons")
        #expect(form.quantityText == "2" && form.quantity == 2)
        #expect(form.urgency == .urgent)
        #expect(form.categoryID == categoryID && form.personID == personID)
        #expect(form.storeIDs == [storeID] && !form.anyStore)
    }

    @Test("Editing a one-time need seeds from the need's own rule")
    func oneTimeNeedSeeding() throws {
        let fixture = try Fixture()
        let s = fixture.service, h = fixture.ids.householdID, l = fixture.ids.listID
        let storeID = try s.createStore(name: "Costco", householdID: h)
        let categoryID = try s.createCategory(name: "Party", householdID: h)
        let needID = try s.addOneTimeNeed(title: "Cups", notes: "Red", categoryID: categoryID,
            storeIDs: [storeID], anyStore: false, quantity: 3, householdID: h, listID: l)
        let need = try fixture.need(needID)

        let form = GroceryEditorForm(target: GroceryEditorTarget(scope: fixture.scope(), need: need))
        #expect(!form.remembered)
        #expect(form.name == "Cups" && form.catalogNotes.isEmpty && form.purchaseNotes == "Red")
        #expect(form.quantity == 3)
        #expect(form.categoryID == categoryID)
        #expect(form.storeIDs == [storeID] && !form.anyStore)
    }

    @Test("Invalid quantity text keeps the last valid quantity")
    func quantityRules() throws {
        let fixture = try Fixture()
        var form = GroceryEditorForm(target: GroceryEditorTarget(scope: fixture.scope(), need: nil))
        form.quantityText = "4"
        form.quantityTextChanged()
        #expect(form.isQuantityValid && form.quantity == 4)

        form.quantityText = "400"
        form.quantityTextChanged()
        #expect(!form.isQuantityValid)
        #expect(form.quantity == 4)

        form.quantityText = ""
        form.quantityTextChanged()
        #expect(form.isQuantityValid && form.quantity == nil)

        form.quantity = 7
        #expect(form.quantityText == "7" && form.quantity == 7)
    }

    @Test("A draft round-trips every field, and carries the promotion from the mode")
    func draftRoundTrip() throws {
        let fixture = try Fixture()
        var edited = GroceryEditorForm(target: GroceryEditorTarget(scope: fixture.scope(), need: nil))
        edited.remembered = false
        edited.name = "Cups"; edited.catalogNotes = "Saved"; edited.purchaseNotes = "Red"
        edited.quantity = 5
        edited.urgency = .urgent
        edited.categoryID = UUID(); edited.storeIDs = [UUID()]; edited.anyStore = false
        edited.personID = UUID()
        edited.catalogSearch = "cu"; edited.selectedCatalogItemID = UUID()

        let mode = GroceryEditorMode.editing(promotion: .existing)
        let draft = edited.draft(mode: mode)
        #expect(draft.isPromotingOneTime)
        #expect(draft.promotionChoice == GroceryPromotionChoice.existing.rawValue)
        #expect(GroceryEditorForm(target: GroceryEditorTarget(scope: fixture.scope(), need: nil))
            .draft(mode: .initial).promotionChoice == GroceryPromotionChoice.create.rawValue)

        var restored = GroceryEditorForm(target: GroceryEditorTarget(scope: fixture.scope(), need: nil))
        restored.restore(draft)
        #expect(restored == edited)
        #expect(restored.draft(mode: mode) == draft)
    }

    @Test("A draft saved with invalid quantity text restores the last valid quantity")
    func draftKeepsLastValidQuantity() throws {
        let fixture = try Fixture()
        var form = GroceryEditorForm(target: GroceryEditorTarget(scope: fixture.scope(), need: nil))
        form.quantityText = "3"
        form.quantityTextChanged()
        form.quantityText = "0"
        form.quantityTextChanged()
        let draft = form.draft(mode: .initial)
        #expect(draft.quantity == 3)

        var restored = GroceryEditorForm(target: GroceryEditorTarget(scope: fixture.scope(), need: nil))
        restored.restore(draft)
        #expect(restored.quantityText == "3" && restored.quantity == 3)
    }
}
