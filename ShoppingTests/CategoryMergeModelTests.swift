import CoreData
import XCTest
@testable import Shopping

@MainActor
final class CategoryMergeModelTests: XCTestCase {
    private var haptics: [HapticEvent] = []

    func testMergeMessagesNameWhatHappened() async throws {
        let home = try makeHome(categories: ["Produce", "Pantry", "Spare", "Snacks"])
        try addItem("Apples", to: home.categories["Produce"]!, home)
        try addItem("Chips", to: home.categories["Snacks"]!, home)
        let toasts = toastCenter()
        let model = CategoryMergeModel(list: ManagementListModel(entity: .categories))

        await model.merge(sourceID: home.categories["Produce"]!, into: home.categories["Pantry"]!,
                          destinationName: "Pantry", scope: home.scope, context: context(home),
                          toasts: toasts, canUndo: { true }).value
        await model.merge(sourceID: home.categories["Spare"]!, into: home.categories["Pantry"]!,
                          destinationName: "Pantry", scope: home.scope, context: context(home),
                          toasts: toasts, canUndo: { true }).value
        await model.merge(sourceID: home.categories["Snacks"]!, into: nil, destinationName: nil,
                          scope: home.scope, context: context(home), toasts: toasts, canUndo: { true }).value

        XCTAssertEqual(toasts.toasts.map(\.message), [
            "Produce merged into Pantry",
            "Spare deleted",
            "Snacks deleted; items moved to Uncategorized",
        ])
        XCTAssertEqual(try categoryNames(home), ["Pantry"])
        XCTAssertEqual(haptics, [.warning, .warning, .warning])
    }

    func testMergeClearsTheListSelection() async throws {
        let home = try makeHome(categories: ["Produce", "Pantry"])
        let list = ManagementListModel(entity: .categories)
        list.beginSelection(with: home.categories["Produce"]!)
        let model = CategoryMergeModel(list: list)

        await model.merge(sourceID: home.categories["Produce"]!, into: home.categories["Pantry"]!,
                          destinationName: "Pantry", scope: home.scope, context: context(home),
                          toasts: toastCenter(), canUndo: { true }).value

        XCTAssertTrue(list.selectedIDs.isEmpty)
        XCTAssertFalse(list.editMode.isEditing)
    }

    func testDeleteUnusedAsksAgainWhenTheCategoryGainedItems() async throws {
        let home = try makeHome(categories: ["Produce"])
        try addItem("Apples", to: home.categories["Produce"]!, home)
        let toasts = toastCenter()
        let model = CategoryMergeModel(list: ManagementListModel(entity: .categories))

        await model.deleteUnused(sourceID: home.categories["Produce"]!, scope: home.scope,
                                 context: context(home), toasts: toasts, canUndo: { true }).value

        XCTAssertEqual(toasts.toasts.map(\.message),
                       ["Produce now has items. Delete again to choose where to move them."])
        XCTAssertEqual(try categoryNames(home), ["Produce"])
        XCTAssertTrue(haptics.isEmpty)
    }

    func testUndoFromTheToastRestoresTheCategory() async throws {
        let home = try makeHome(categories: ["Produce"])
        let toasts = toastCenter()
        let model = CategoryMergeModel(list: ManagementListModel(entity: .categories))
        await model.deleteUnused(sourceID: home.categories["Produce"]!, scope: home.scope,
                                 context: context(home), toasts: toasts, canUndo: { true }).value
        XCTAssertEqual(try categoryNames(home), [])
        let undo = try XCTUnwrap(toasts.toasts.last?.action)

        let closes = await undo.perform()

        // The toast closes only after the restore returned (SHOPPING-436).
        XCTAssertTrue(closes)
        XCTAssertEqual(try categoryNames(home), ["Produce"])
        XCTAssertEqual(haptics, [.warning, .success])
    }

    func testRefusedUndoClosesItsToastAndSaysSo() async throws {
        let home = try makeHome(categories: ["Produce"])
        let toasts = toastCenter()
        let model = CategoryMergeModel(list: ManagementListModel(entity: .categories))
        await model.deleteUnused(sourceID: home.categories["Produce"]!, scope: home.scope,
                                 context: context(home), toasts: toasts, canUndo: { true }).value
        let undo = try XCTUnwrap(toasts.toasts.last?.action)
        let restored = await undo.perform()
        XCTAssertTrue(restored)

        // The category already exists again, so a second Undo is refused: retrying cannot help.
        let refused = await undo.perform()

        XCTAssertTrue(refused)
        XCTAssertEqual(toasts.toasts.last?.message, "Couldn’t undo. A newer category change was kept.")
        XCTAssertEqual(haptics, [.warning, .success, .warning])
        XCTAssertNil(model.list.error)
    }

    func testUndoIsRefusedWhenTheScreenNoLongerShowsTheList() async throws {
        let home = try makeHome(categories: ["Produce"])
        let toasts = toastCenter()
        let presentation = PersistenceBootstrap.Presentation()
        let model = CategoryMergeModel(list: ManagementListModel(entity: .categories))
        var listShown = true
        await model.deleteUnused(sourceID: home.categories["Produce"]!, scope: home.scope,
                                 context: context(home, presentation: presentation), toasts: toasts,
                                 canUndo: { listShown }).value
        let undo = try XCTUnwrap(toasts.toasts.last?.action)

        listShown = false
        let refusedForList = await undo.perform()
        listShown = true
        presentation.retire()
        let refusedForRetiredScreen = await undo.perform()

        XCTAssertFalse(refusedForList)
        XCTAssertFalse(refusedForRetiredScreen)
        XCTAssertEqual(try categoryNames(home), [])
    }

    // MARK: Fixture

    private struct Home {
        let persistence: PersistenceController
        let service: NeedService
        let scope: ManagementCommandScope
        let categories: [String: UUID]
    }

    private func makeHome(categories names: [String]) throws -> Home {
        haptics = []
        let persistence = try PersistenceController(storeURL: FileManager.default.temporaryDirectory
            .appendingPathComponent("CategoryMergeModelTests-\(UUID().uuidString).sqlite"))
        let service = NeedService(persistence: persistence)
        let selection = try service.createHousehold(name: "Home")
        var categories: [String: UUID] = [:]
        for name in names {
            categories[name] = try service.createCategory(
                name: name, householdID: selection.householdID, listID: selection.listID)
        }
        let context = persistence.simulationContext()
        let scope = try context.performAndWait {
            try XCTUnwrap(ManagementCommandScope(canonicalList: GroceryRowScope.canonicalList(
                try context.fetch(GroceryList.fetchRequest()),
                households: try context.fetch(Household.fetchRequest()),
                selection: PersistenceSelection(householdID: selection.householdID, listID: selection.listID))))
        }
        return Home(persistence: persistence, service: service, scope: scope, categories: categories)
    }

    private func addItem(_ name: String, to categoryID: UUID, _ home: Home) throws {
        _ = try home.service.createCatalogItem(
            values: CatalogItemValues(name: name, notes: "", categoryID: categoryID, anyStore: true, storeIDs: []),
            householdID: home.scope.householdID)
    }

    private func context(_ home: Home,
                         presentation: PersistenceBootstrap.Presentation? = nil) -> ManagementCommandContext {
        ManagementCommandContext(
            service: home.service, presentation: presentation,
            haptics: HapticFeedback { [weak self] in self?.haptics.append($0) },
            drafts: nil, draftScope: nil)
    }

    private func toastCenter() -> ShoppingToastCenter {
        ShoppingToastCenter(sleeper: { _ in try await Task.sleep(for: .seconds(3600)) }, announce: { _ in })
    }

    private func categoryNames(_ home: Home) throws -> [String] {
        let context = home.persistence.simulationContext()
        return try context.performAndWait {
            try context.fetch(Shopping.Category.fetchRequest()).map(\.name).sorted()
        }
    }
}
