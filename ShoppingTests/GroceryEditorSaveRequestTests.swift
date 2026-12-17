import CoreData
import Foundation
import Testing
@testable import Shopping

@MainActor
@Suite("Grocery editor save request", .tags(.unit, .persistence))
struct GroceryEditorSaveRequestTests {
    private struct Fixture {
        let persistence: PersistenceController
        let service: NeedService
        let ids: (householdID: UUID, listID: UUID)

        init() throws {
            persistence = try PersistenceController(inMemory: true)
            service = NeedService(persistence: persistence)
            ids = try service.createHousehold()
        }

        var scope: GroceryAddScope {
            GroceryAddScope(householdID: ids.householdID, listID: ids.listID, selectedStoreID: nil,
                selectedStoreName: nil)
        }

        func need(_ id: UUID) throws -> Need {
            let request = Need.fetchRequest()
            request.predicate = NSPredicate(format: "id == %@", id as CVarArg)
            return try #require(try persistence.container.viewContext.fetch(request).first)
        }

        struct Saved: Equatable {
            var kind: String, title: String, itemName: String?, itemNotes: String?
            var notes: String, quantity: Int64?, urgency: String, categoryID: UUID?
        }

        /// The need as stored, read from a fresh context.
        func saved(_ id: UUID) throws -> Saved {
            let context = persistence.container.newBackgroundContext()
            return try context.performAndWait {
                let request = Need.fetchRequest()
                request.predicate = NSPredicate(format: "id == %@", id as CVarArg)
                let need = try #require(try context.fetch(request).first)
                return Saved(kind: need.kind, title: need.title, itemName: need.item?.name,
                    itemNotes: need.item?.notes, notes: need.notes, quantity: need.quantity,
                    urgency: need.urgency,
                    categoryID: need.item?.category?.id ?? need.oneTimeCategory?.id)
            }
        }

        func form(_ need: Need? = nil, remembered: Bool = true,
                  edit: (inout GroceryEditorForm) -> Void = { _ in }) -> GroceryEditorForm {
            var form = GroceryEditorForm(target: GroceryEditorTarget(scope: scope, need: need,
                initiallyRemembered: remembered))
            edit(&form)
            return form
        }

        func run(_ request: GroceryEditorSaveRequest) async throws -> UUID {
            try await request.run(on: service, householdID: ids.householdID, listID: ids.listID)
        }
    }

    // MARK: Which write a form means

    @Test("A new remembered grocery is an add to Catalog")
    func newRememberedRequest() throws {
        let fixture = try Fixture()
        let categoryID = UUID(), personID = UUID()
        let form = fixture.form { form in
            form.name = "Milk"; form.catalogNotes = "Whole"; form.purchaseNotes = "Two"
            form.quantity = 2; form.urgency = .urgent; form.categoryID = categoryID; form.personID = personID
        }
        let request = try #require(GroceryEditorSaveRequest(form: form, needID: nil, promotion: nil,
            existingItem: nil, allowingCatalogNameCollision: true))
        #expect(request == .addRemembered(
            catalog: CatalogItemValues(name: "Milk", notes: "Whole", categoryID: categoryID, anyStore: true,
                storeIDs: []),
            need: RememberedNeedValues(quantity: 2, purchaseNotes: "Two", urgency: .urgent),
            personID: personID, allowingCatalogNameCollision: true))
        #expect(request.save == .addedCatalogItem)
        #expect(request.savedCategoryID == categoryID)
        #expect(!request.isPromotion)
    }

    @Test("A new one-time grocery is an add with its own rule")
    func newOneTimeRequest() throws {
        let fixture = try Fixture()
        let storeID = UUID()
        let form = fixture.form(remembered: false) { form in
            form.name = "Cups"; form.purchaseNotes = "Red"; form.quantity = 3
            form.storeIDs = [storeID]; form.anyStore = false
        }
        let request = try #require(GroceryEditorSaveRequest(form: form, needID: nil, promotion: nil,
            existingItem: nil, allowingCatalogNameCollision: false))
        #expect(request == .addOneTime(title: "Cups", notes: "Red", categoryID: nil, storeIDs: [storeID],
            anyStore: false, quantity: 3, urgency: .normal, personID: nil))
        #expect(request.save == .addedOneTime)
    }

    @Test("Editing saves the need's own kind; promoting picks the promotion's write")
    func editingAndPromotionRequests() throws {
        let fixture = try Fixture()
        let needID = UUID(), itemID = UUID(), itemCategoryID = UUID(), categoryID = UUID()
        let remembered = fixture.form { $0.name = "Milk"; $0.categoryID = categoryID }
        let oneTime = fixture.form(remembered: false) { $0.name = "Cups"; $0.categoryID = categoryID }
        func request(_ form: GroceryEditorForm, _ promotion: GroceryPromotionChoice? = nil,
                     item: (id: UUID, categoryID: UUID?)? = nil) -> GroceryEditorSaveRequest? {
            GroceryEditorSaveRequest(form: form, needID: needID, promotion: promotion, existingItem: item,
                allowingCatalogNameCollision: false)
        }

        guard case .editRemembered(needID, _, _, _, false)? = request(remembered) else {
            Issue.record("Expected a remembered edit"); return
        }
        guard case .editOneTime(needID, "Cups", categoryID, _, _, _, _)? = request(oneTime) else {
            Issue.record("Expected a one-time edit"); return
        }
        let create = try #require(request(oneTime, .create))
        guard case .rememberCreatingItem(needID, let catalog, _, _, false) = create else {
            Issue.record("Expected a promotion creating an item"); return
        }
        #expect(catalog.name == "Cups")
        #expect(create.save == .edited && create.savedCategoryID == categoryID && create.isPromotion)

        let existing = try #require(request(oneTime, .existing, item: (itemID, itemCategoryID)))
        #expect(existing == .rememberUsingItem(needID: needID, itemID: itemID, itemCategoryID: itemCategoryID,
            need: RememberedNeedValues(), personID: nil))
        #expect(existing.save == .edited && existing.savedCategoryID == itemCategoryID && existing.isPromotion)

        #expect(request(oneTime, .existing) == nil)
        #expect(GroceryEditorSaveRequest(form: oneTime, needID: nil, promotion: .create, existingItem: nil,
            allowingCatalogNameCollision: false) == nil)
    }

    // MARK: Each write on a service

    @Test("Adding writes a remembered or a one-time need")
    func addWrites() async throws {
        let fixture = try Fixture()
        let categoryID = try fixture.service.createCategory(name: "Dairy", householdID: fixture.ids.householdID)
        let milk = try #require(GroceryEditorSaveRequest(form: fixture.form { form in
            form.name = "Milk"; form.catalogNotes = "Whole"; form.purchaseNotes = "Two"; form.quantity = 2
            form.categoryID = categoryID
        }, needID: nil, promotion: nil, existingItem: nil, allowingCatalogNameCollision: false))
        let milkID = try await fixture.run(milk)
        #expect(try fixture.saved(milkID) == .init(kind: NeedKind.remembered.rawValue, title: "Milk",
            itemName: "Milk", itemNotes: "Whole", notes: "Two", quantity: 2,
            urgency: NeedUrgency.normal.rawValue, categoryID: categoryID))

        let cups = try #require(GroceryEditorSaveRequest(form: fixture.form(remembered: false) { form in
            form.name = "Cups"; form.purchaseNotes = "Red"; form.urgency = .urgent
        }, needID: nil, promotion: nil, existingItem: nil, allowingCatalogNameCollision: false))
        let cupsID = try await fixture.run(cups)
        #expect(try fixture.saved(cupsID) == .init(kind: NeedKind.oneTime.rawValue, title: "Cups",
            itemName: nil, itemNotes: nil, notes: "Red", quantity: nil,
            urgency: NeedUrgency.urgent.rawValue, categoryID: nil))
    }

    @Test("Editing writes the remembered or one-time need it opened")
    func editWrites() async throws {
        let fixture = try Fixture()
        let s = fixture.service, h = fixture.ids.householdID, l = fixture.ids.listID
        let created = try s.createRememberedGrocery(householdID: h, listID: l,
            catalog: CatalogItemValues(name: "Milk", notes: "", categoryID: nil, anyStore: true, storeIDs: []),
            need: RememberedNeedValues())
        let oneTimeID = try s.addOneTimeNeed(title: "Cups", householdID: h, listID: l)

        let milk = try #require(GroceryEditorSaveRequest(form: fixture.form(try fixture.need(created.needID)) {
            $0.name = "Oat milk"; $0.quantity = 4
        }, needID: created.needID, promotion: nil, existingItem: nil, allowingCatalogNameCollision: false))
        #expect(try await fixture.run(milk) == created.needID)
        #expect(try fixture.saved(created.needID).itemName == "Oat milk")
        #expect(try fixture.saved(created.needID).quantity == 4)

        let cups = try #require(GroceryEditorSaveRequest(form: fixture.form(try fixture.need(oneTimeID)) {
            $0.name = "Paper cups"
        }, needID: oneTimeID, promotion: nil, existingItem: nil, allowingCatalogNameCollision: false))
        #expect(try await fixture.run(cups) == oneTimeID)
        #expect(try fixture.saved(oneTimeID).title == "Paper cups")
        #expect(try fixture.saved(oneTimeID).kind == NeedKind.oneTime.rawValue)
    }

    @Test("Remembering a one-time need creates an item or uses an existing one")
    func promotionWrites() async throws {
        let fixture = try Fixture()
        let s = fixture.service, h = fixture.ids.householdID, l = fixture.ids.listID
        let cupsID = try s.addOneTimeNeed(title: "Cups", householdID: h, listID: l)
        let platesID = try s.addOneTimeNeed(title: "Plates", householdID: h, listID: l)
        let categoryID = try s.createCategory(name: "Party", householdID: h)
        let paperPlates = try s.createItem(name: "Paper plates", categoryID: categoryID, householdID: h)

        let create = try #require(GroceryEditorSaveRequest(form: fixture.form(try fixture.need(cupsID)) {
            $0.catalogNotes = "Red"
        }, needID: cupsID, promotion: .create, existingItem: nil, allowingCatalogNameCollision: false))
        #expect(try await fixture.run(create) == cupsID)
        let cups = try fixture.saved(cupsID)
        #expect(cups.kind == NeedKind.remembered.rawValue && cups.itemName == "Cups" && cups.itemNotes == "Red")

        let existing = try #require(GroceryEditorSaveRequest(form: fixture.form(try fixture.need(platesID)),
            needID: platesID, promotion: .existing, existingItem: (paperPlates, categoryID),
            allowingCatalogNameCollision: false))
        #expect(try await fixture.run(existing) == platesID)
        let plates = try fixture.saved(platesID)
        #expect(plates.kind == NeedKind.remembered.rawValue && plates.itemName == "Paper plates")
        #expect(plates.categoryID == categoryID)
    }

    @Test("A name collision is refused unless allowed")
    func collisionWrites() async throws {
        let fixture = try Fixture()
        _ = try fixture.service.createItem(name: "Milk", householdID: fixture.ids.householdID)
        func request(allowing: Bool) throws -> GroceryEditorSaveRequest {
            try #require(GroceryEditorSaveRequest(form: fixture.form { $0.name = "Milk" }, needID: nil,
                promotion: nil, existingItem: nil, allowingCatalogNameCollision: allowing))
        }
        await #expect {
            _ = try await fixture.run(try request(allowing: false))
        } throws: { error in
            if case NeedServiceError.catalogNameCollision = error { return true }
            return false
        }
        let id = try await fixture.run(try request(allowing: true))
        #expect(try fixture.saved(id).itemName == "Milk")
    }

    // MARK: Error copy

    @Test("Each error has the editor's message")
    func errorMessages() {
        func message(_ error: Error, shown: GroceryEditorErrorCopy.CollisionMatches = .none) -> String {
            GroceryEditorErrorCopy.message(for: error) { _ in shown }
        }
        let lead = "A remembered item already has this name."
        #expect(message(NeedServiceError.catalogNameCollision([UUID()]), shown: .above)
            == "\(lead) Choose an existing match above or explicitly create a distinct item.")
        #expect(message(NeedServiceError.catalogNameCollision([UUID()]), shown: .below)
            == "\(lead) Use an existing item below or explicitly create a distinct item.")
        #expect(message(NeedServiceError.catalogNameCollision([UUID()]))
            == "\(lead) Change the name or explicitly create a distinct item.")
        #expect(message(NeedServiceError.activeRememberedNeedConflict(UUID()))
            == "That Catalog item is already on the current list. Both items were kept; you can view the existing item or choose another Catalog item.")
        #expect(message(NeedServiceError.invalidQuantity) == "Enter a quantity from 1 to 99, or clear it.")
        #expect(message(NeedServiceError.invalidName) == "Enter an item name.")
        for error in [NeedServiceError.storeNotFound, .invalidStoreIdentity] {
            #expect(message(error)
                == "A selected store is unavailable. Choose an active store or Any store and try again.")
        }
        #expect(message(NeedServiceError.categoryNotFound)
            == "This category is unavailable. Choose another category or Uncategorized.")
        #expect(message(NeedServiceError.itemArchived)
            == "This item is archived in Catalog. Restore it there before adding it again.")
        for error in [NeedServiceError.invalidCatalogIdentity, .invalidOccurrenceIdentity] {
            #expect(message(error)
                == "This item has conflicting saved records. Your draft has been kept and nothing was changed.")
        }
        for error in [NeedServiceError.scopeChanged, .householdNotFound, .listNotFound, .itemNotFound, .needNotFound] {
            #expect(message(error)
                == "The item or household changed. Your draft has been kept; close it and reopen the current item.")
        }
        #expect(message(NeedServiceError.personNotFound)
            == "The item could not be saved. Your draft has been kept; try again.")
        #expect(message(CocoaError(.fileWriteUnknown)) == CocoaError(.fileWriteUnknown).localizedDescription)
    }
}
