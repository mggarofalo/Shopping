import CoreData
import SwiftUI
import XCTest
@testable import Shopping

@MainActor
final class ManagementListModelTests: XCTestCase {
    private var haptics: [HapticEvent] = []

    func testSecondBatchTapIsIgnoredWhileTheFirstRuns() async throws {
        let home = try makeHome(people: ["Ana", "Ben"])
        let model = ManagementListModel(entity: .people)
        model.beginSelection(with: home.people[0].id)
        let context = context(home)

        let first = model.prepareBatch(.archive, scope: home.scope, context: context)
        XCTAssertTrue(model.batchPending)
        XCTAssertNil(model.prepareBatch(.archive, scope: home.scope, context: context),
                     "A second tap while the batch runs starts nothing")
        await first?.value

        XCTAssertFalse(model.batchPending)
        XCTAssertEqual(try archivedPeople(home), ["Ana"])
        XCTAssertNotNil(model.batchNotice)
        XCTAssertTrue(model.selectedIDs.isEmpty)
        XCTAssertFalse(model.editMode.isEditing)
        XCTAssertEqual(haptics, [.success])
    }

    func testBatchIsDroppedWhenTheSelectionChangedMeanwhile() async throws {
        let home = try makeHome(people: ["Ana", "Ben"])
        let model = ManagementListModel(entity: .people)
        model.beginSelection(with: home.people[0].id)

        let task = model.prepareBatch(.archive, scope: home.scope, context: context(home))
        model.selectedIDs = [home.people[1].id]
        await task?.value

        XCTAssertEqual(try archivedPeople(home), [])
        XCTAssertNil(model.batchNotice)
        XCTAssertEqual(model.selectedIDs, [home.people[1].id], "The newer selection stays")
        XCTAssertTrue(haptics.isEmpty)
    }

    func testDeleteBatchWaitsForConfirmation() async throws {
        let home = try makeHome(people: ["Ana"])
        let model = ManagementListModel(entity: .people)
        model.beginSelection(with: home.people[0].id)
        let context = context(home)

        await model.prepareBatch(.delete, scope: home.scope, context: context)?.value
        let preview = try XCTUnwrap(model.batchPreview)
        XCTAssertEqual(try peopleNames(home), ["Ana"], "Nothing is deleted before confirmation")

        await model.applyBatch(preview.token, context: context)?.value
        XCTAssertNil(model.batchPreview)
        XCTAssertEqual(try peopleNames(home), [])
        XCTAssertEqual(haptics, [.warning])
    }

    func testRetiredScreenAppliesNoBatchAndShowsNothing() async throws {
        let home = try makeHome(people: ["Ana"])
        let model = ManagementListModel(entity: .people)
        model.beginSelection(with: home.people[0].id)
        let presentation = PersistenceBootstrap.Presentation()
        let context = context(home, presentation: presentation)
        await model.prepareBatch(.delete, scope: home.scope, context: context)?.value
        let token = try XCTUnwrap(model.batchPreview).token

        presentation.retire()
        await model.applyBatch(token, context: context)?.value

        XCTAssertEqual(try peopleNames(home), ["Ana"])
        XCTAssertNil(model.batchPreview)
        XCTAssertNil(model.batchNotice)
        XCTAssertNil(model.error)
        XCTAssertTrue(haptics.isEmpty)
    }

    func testSaveAfterTheScreenRetiredKeepsTheWriteButLeavesTheEditor() async throws {
        let home = try makeHome(people: ["Ana"])
        let model = ManagementListModel(entity: .people)
        let presentation = PersistenceBootstrap.Presentation()
        model.beginRename(id: home.people[0].id, objectID: home.people[0].objectID, name: "Ana", scope: home.scope)
        model.editorName = "Anna"
        let session = try XCTUnwrap(model.editor)

        let task = model.save(session, isCurrent: true, context: context(home, presentation: presentation))
        presentation.retire()
        await task?.value

        XCTAssertEqual(try peopleNames(home), ["Anna"])
        XCTAssertNotNil(model.editor)
        XCTAssertTrue(haptics.isEmpty)
    }

    func testFailedSaveKeepsTheEditorAndItsDraft() async throws {
        let home = try makeHome(people: [])
        let suite = "ManagementListModelTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let drafts = HomeEditorDraftStore(defaults: defaults)
        let draftScope = LocalHomeDraftScope(householdID: home.scope.householdID, listID: home.scope.listID)
        try drafts.save("  ", lease: drafts.open(scope: draftScope, editor: "person.new"))
        let model = ManagementListModel(entity: .people)
        let context = context(home, drafts: drafts, draftScope: draftScope)
        model.beginCreate(scope: home.scope)
        model.editorName = "  "
        let session = try XCTUnwrap(model.editor)

        await model.save(session, isCurrent: true, context: context)?.value
        XCTAssertNotNil(model.editorError)
        XCTAssertNotNil(model.editor)
        XCTAssertFalse(model.isSaving)
        XCTAssertEqual(try drafts.load(String.self, scope: draftScope, editor: "person.new"), "  ")

        model.editorName = "Cleo"
        await model.save(session, isCurrent: true, context: context)?.value
        XCTAssertNil(model.editorError)
        XCTAssertNil(model.editor)
        XCTAssertNil(try drafts.load(String.self, scope: draftScope, editor: "person.new"))
        XCTAssertEqual(try peopleNames(home), ["Cleo"])
        XCTAssertEqual(haptics, [.success])
    }

    func testSaveWhoseScopeChangedWritesNothing() throws {
        let home = try makeHome(people: [])
        let model = ManagementListModel(entity: .people)
        model.beginCreate(scope: home.scope)
        model.editorName = "Cleo"
        let session = try XCTUnwrap(model.editor)

        XCTAssertNil(model.save(session, isCurrent: false, context: context(home)))
        XCTAssertFalse(model.isSaving)
    }

    func testDeleteThatBecameAnArchiveExplainsWhy() async throws {
        let home = try makeHome(people: ["Ana"])
        let model = ManagementListModel(entity: .people)
        let context = context(home)
        let person = home.people[0]

        await model.beginRemoval(id: person.id, objectID: person.objectID, name: "Ana",
                                 scope: home.scope, context: context)?.value
        let removal = try XCTUnwrap(model.removal)
        XCTAssertEqual(removal.action, .delete)
        _ = try home.service.addOneTimeNeed(title: "Bread", personID: person.id,
            householdID: home.scope.householdID, listID: home.scope.listID)

        await model.remove(removal, isCurrent: true, context: context)?.value

        XCTAssertNil(model.removal)
        XCTAssertEqual(try archivedPeople(home), ["Ana"])
        XCTAssertEqual(model.batchNotice,
            "A grocery was assigned to Ana, so they were archived instead of permanently deleted.")
        XCTAssertNil(model.removalNotice)
        XCTAssertEqual(haptics, [.warning])
    }

    // MARK: Stores

    func testAddStoreSettlesOnAnExistingStoreWithoutWriting() async throws {
        let home = try makeHome(people: [], stores: ["Aldi"])
        let model = ManagementListModel(entity: .stores)
        model.beginCreate(scope: home.scope)
        model.editorName = "ald"
        let session = try XCTUnwrap(model.editor)

        await model.useExisting(id: home.stores[0].id, archived: false, session: session,
                                isCurrent: true, context: context(home))?.value

        XCTAssertNil(model.editor)
        XCTAssertEqual(try storeStates(home), ["Aldi": false])
        XCTAssertTrue(haptics.isEmpty, "Using an active store changes nothing, so nothing plays")
    }

    func testAddStoreRestoresAnArchivedMatch() async throws {
        let home = try makeHome(people: [], stores: ["Aldi"])
        _ = try home.service.setStoreArchived(true, storeID: home.stores[0].id,
            householdID: home.scope.householdID, listID: home.scope.listID)
        let model = ManagementListModel(entity: .stores)
        model.beginCreate(scope: home.scope)
        let session = try XCTUnwrap(model.editor)

        await model.useExisting(id: home.stores[0].id, archived: true, session: session,
                                isCurrent: true, context: context(home))?.value

        XCTAssertNil(model.editor)
        XCTAssertEqual(try storeStates(home), ["Aldi": false])
        XCTAssertEqual(haptics, [.success])
    }

    func testRenameCannotSettleOnAnExistingStore() throws {
        let home = try makeHome(people: [], stores: ["Aldi", "Lidl"])
        let model = ManagementListModel(entity: .stores)
        model.beginRename(id: home.stores[1].id, objectID: home.stores[1].objectID, name: "Lidl", scope: home.scope)
        let session = try XCTUnwrap(model.editor)

        XCTAssertNil(model.useExisting(id: home.stores[0].id, archived: false, session: session,
                                       isCurrent: true, context: context(home)))
    }

    func testStoreBatchesKeepTodaysUnlockedBehaviour() async throws {
        let home = try makeHome(people: [], stores: ["Aldi", "Lidl"])
        let model = ManagementListModel(entity: .stores)
        model.beginSelection(with: home.stores[0].id)
        let context = context(home)

        let first = model.prepareBatch(.archive, scope: home.scope, context: context)
        XCTAssertFalse(model.batchPending, "Stores do not lock the bar")
        model.selectedIDs = [home.stores[1].id]
        await first?.value

        XCTAssertEqual(try storeStates(home), ["Aldi": true, "Lidl": false],
                       "A changed selection does not drop a Stores batch")
        XCTAssertNotNil(model.batchNotice)
    }

    func testStoreDeleteThatBecameAnArchiveUsesItsOwnNotice() async throws {
        let home = try makeHome(people: [], stores: ["Aldi"])
        let model = ManagementListModel(entity: .stores)
        let store = home.stores[0]
        await model.beginRemoval(id: store.id, objectID: store.objectID, name: "Aldi",
                                 scope: home.scope, context: context(home))?.value
        let removal = try XCTUnwrap(model.removal)
        XCTAssertEqual(removal.action, .delete)
        _ = try home.service.createCatalogItem(
            values: CatalogItemValues(name: "Milk", notes: "", categoryID: nil, anyStore: false, storeIDs: [store.id]),
            householdID: home.scope.householdID)

        await model.remove(removal, isCurrent: true, context: context(home))?.value

        XCTAssertEqual(try storeStates(home), ["Aldi": true])
        XCTAssertEqual(model.removalNotice,
            "A saved item or grocery began using Aldi, so it was archived instead of permanently deleted.")
        XCTAssertNil(model.batchNotice)
    }

    // MARK: Fixture

    private struct Home {
        let persistence: PersistenceController
        let service: NeedService
        let scope: ManagementCommandScope
        let people: [(id: UUID, objectID: NSManagedObjectID)]
        let stores: [(id: UUID, objectID: NSManagedObjectID)]
    }

    private func makeHome(people names: [String], stores storeNames: [String] = []) throws -> Home {
        haptics = []
        let persistence = try PersistenceController(storeURL: FileManager.default.temporaryDirectory
            .appendingPathComponent("ManagementListModelTests-\(UUID().uuidString).sqlite"))
        let service = NeedService(persistence: persistence)
        let selection = try service.createHousehold(name: "Home")
        let ids = try names.map {
            try service.createPerson(name: $0, householdID: selection.householdID, listID: selection.listID)
        }
        let storeIDs = try storeNames.map {
            try service.createStore(name: $0, householdID: selection.householdID, listID: selection.listID)
        }
        let context = persistence.simulationContext()
        let (scope, objectIDs, storeObjectIDs) = try context.performAndWait {
            let list = GroceryRowScope.canonicalList(
                try context.fetch(GroceryList.fetchRequest()),
                households: try context.fetch(Household.fetchRequest()),
                selection: PersistenceSelection(householdID: selection.householdID, listID: selection.listID))
            let people = try context.fetch(Person.fetchRequest())
            let objectIDs = try ids.map { id in try XCTUnwrap(people.first { $0.id == id }).objectID }
            let stores = try context.fetch(Store.fetchRequest())
            let storeObjectIDs = try storeIDs.map { id in try XCTUnwrap(stores.first { $0.id == id }).objectID }
            return (try XCTUnwrap(ManagementCommandScope(canonicalList: list)), objectIDs, storeObjectIDs)
        }
        return Home(persistence: persistence, service: service, scope: scope,
                    people: Array(zip(ids, objectIDs)).map { (id: $0.0, objectID: $0.1) },
                    stores: Array(zip(storeIDs, storeObjectIDs)).map { (id: $0.0, objectID: $0.1) })
    }

    private func context(
        _ home: Home,
        presentation: PersistenceBootstrap.Presentation? = nil,
        drafts: HomeEditorDraftStore? = nil,
        draftScope: (any EditorDraftScope)? = nil
    ) -> ManagementCommandContext {
        ManagementCommandContext(
            service: home.service, presentation: presentation,
            haptics: HapticFeedback { [weak self] in self?.haptics.append($0) },
            drafts: drafts, draftScope: draftScope)
    }

    private func peopleNames(_ home: Home) throws -> [String] {
        let context = home.persistence.simulationContext()
        return try context.performAndWait {
            try context.fetch(Person.fetchRequest()).map(\.name).sorted()
        }
    }

    private func archivedPeople(_ home: Home) throws -> [String] {
        let context = home.persistence.simulationContext()
        return try context.performAndWait {
            try context.fetch(Person.fetchRequest()).filter(\.isArchived).map(\.name).sorted()
        }
    }

    private func storeStates(_ home: Home) throws -> [String: Bool] {
        let context = home.persistence.simulationContext()
        return try context.performAndWait {
            Dictionary(uniqueKeysWithValues: try context.fetch(Store.fetchRequest()).map { ($0.name, $0.isArchived) })
        }
    }
}
