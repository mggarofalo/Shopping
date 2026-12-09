import CoreData
import Foundation
import Testing
import XCTest
@testable import Shopping

@Suite("Catalog system actions", .tags(.integration, .critical))
@MainActor
struct CatalogActionTests {
    @Test func exactNamesOutrankSubstringWithoutGuessingDuplicateMatches() {
        let exact = item("Milk"), duplicate = item("ＭÍＬＫ"), partial = item("Oat milk")
        #expect(CatalogActionMatcher.matches("  milk\n", in: [partial, exact]) == [exact])
        #expect(Set(CatalogActionMatcher.matches("milk", in: [partial, exact, duplicate]).map(\.id)) == [exact.id, duplicate.id])
        #expect(CatalogActionMatcher.matches("oat", in: [partial, exact]) == [partial])
        #expect(CatalogActionMatcher.matches(" \n", in: [exact]).isEmpty)
        #expect(CatalogActionMatcher.matches("bread and milk", in: [exact]).isEmpty)
    }

    @Test func catalogSnapshotExcludesOneTimeAndArchivedItems() async throws {
        let (environment, context) = try await fixture()
        let kept = try create("Rice", in: environment)
        let archived = try create("Old rice", in: environment)
        try environment.service.setCatalogItemArchived(itemID: archived, householdID: context.householdID, archived: true)
        _ = try environment.service.addOneTimeNeed(title: "Party rice", listID: context.listID)
        let items = try await context.items()
        #expect(items.map(\.id) == [kept])
        #expect(items.first?.name == "Rice")
    }

    @Test func addIsDurableAndRepeatedAddPreservesNeedMetadataAndRules() async throws {
        let (environment, context) = try await fixture()
        let store = try environment.service.createStore(name: "Corner shop", householdID: context.householdID)
        let id = try environment.service.createCatalogItem(values: CatalogItemValues(
            name: "Rice", notes: "Brown", categoryID: nil, anyStore: false, storeIDs: [store]), householdID: context.householdID)
        let items = try await context.items()
        #expect(items.first?.purchaseRules == "Corner shop")
        let first = try await context.capture(items)
        #expect(try await context.addReceipt(itemID: id, using: first).added)
        let second = try await context.capture(try await context.items())
        #expect(!(try await context.addReceipt(itemID: id, using: second).added))
        let state = try environment.persistence.writer.performAndWait {
            let needs = try environment.persistence.writer.fetch(Need.fetchRequest())
            let need = try #require(needs.first)
            return (needs.count, need.item?.stores?.map(\.id), need.notes, need.urgency)
        }
        #expect(state.0 == 1)
        #expect(state.1 == [store])
        #expect(state.2 == "", "Catalog notes stay on the item (SHOPPING-397)")
        #expect(state.3 == NeedUrgency.normal.rawValue)
    }

    @Test func existingCartedNeedIsNotRenewedOrEdited() async throws {
        let (environment, context) = try await fixture()
        let id = try create("Milk", in: environment)
        let needID = try environment.service.addRememberedNeed(itemID: id, listID: context.listID,
            quantity: 4, notes: "Keep", urgency: .urgent)
        try environment.service.setCarted(true, needID: needID)
        let token = try await context.capture(try await context.items())
        #expect(token.entries.first?.disposition == .needAgain)
        #expect(!(try await context.addReceipt(itemID: id, using: token).added))
        let state = try environment.persistence.writer.performAndWait {
            let need = try #require(environment.persistence.writer.fetch(Need.fetchRequest()).first)
            return (need.carted, need.quantity, need.notes, need.urgency)
        }
        #expect(state.0 && state.1 == 4 && state.2 == "Keep" && state.3 == NeedUrgency.urgent.rawValue)
    }

    @Test func changesDuringDisambiguationRejectCapturedAdd() async throws {
        let (environment, context) = try await fixture()
        let id = try create("Milk", in: environment)
        let items = try await context.items()
        let token = try await context.capture(items)
        try environment.service.saveCatalogItem(itemID: id, householdID: context.householdID,
            values: CatalogItemValues(name: "Oat milk", notes: "", categoryID: nil, anyStore: true, storeIDs: []))
        await #expect(throws: ShoppingActionError.scopeChanged) { try await context.addReceipt(itemID: id, using: token).added }
        await #expect(throws: ShoppingActionError.scopeChanged) { try await context.capture(items) }
        #expect(try environment.service.allActiveNeedIDs(householdID: context.householdID).isEmpty)
    }

    @Test func retiredScopeRejectsReadWriteAndHandoff() async throws {
        let (environment, context) = try await fixture()
        let id = try create("Milk", in: environment)
        let token = try await context.capture(try await context.items())
        context.ready.presentation.retire()
        await #expect(throws: ShoppingActionError.scopeChanged) { try await context.items() }
        await #expect(throws: ShoppingActionError.scopeChanged) { try await context.addReceipt(itemID: id, using: token).added }
        #expect(throws: ShoppingActionError.scopeChanged) { try context.createInApp(name: "Bread") }
        #expect(context.runtime.actions.pending == nil)
    }

    @Test func entityIdentityCannotTransferAcrossHomes() async throws {
        let (_, first) = try await fixture()
        let (_, second) = try await fixture()
        let id = UUID()
        #expect(first.entityID(for: id) != second.entityID(for: id))
    }

    @Test func newItemHandoffAndCancellationCreateNoRecords() async throws {
        let (_, context) = try await fixture()
        try context.createInApp(name: "New rice")
        #expect(context.runtime.actions.pending?.destination == .createItem("New rice"))
        #expect(context.runtime.actions.pending?.presentationID == context.ready.presentation.id)
        context.runtime.actions.cancel()
        #expect(try await context.items().isEmpty)
        #expect(try context.ready.service.allActiveNeedIDs(householdID: context.householdID).isEmpty)
    }

    /// SHOPPING-266: a spoken one-time name already on the list is reported, not handed to the editor.
    @Test func oneTimeNeedOnTheListIsReportedInsteadOfOfferingANewItem() async throws {
        let (environment, context) = try await fixture()
        let needID = try environment.service.addOneTimeNeed(title: "Birthday candles", listID: context.listID)
        try environment.service.setCarted(true, needID: needID)
        let dialogue = try await CatalogAddDialogue(context: context, name: "  birthday CANDLES ")
        #expect(dialogue.existingOneTime?.id == needID)
        #expect(dialogue.existingOneTime?.title == "Birthday candles")
        #expect(dialogue.candidates.isEmpty)
        #expect(throws: CatalogActionError.conflictingSelection) { try dialogue.createInApp() }
        #expect(context.runtime.actions.pending == nil)
        #expect(try await context.items().isEmpty)
        #expect(try environment.service.allActiveNeedIDs(householdID: context.householdID) == [needID])
    }

    @Test func exactCatalogNameOutranksOneTimeNeedButSubstringDoesNot() async throws {
        let (environment, context) = try await fixture()
        let candles = try create("Candles", in: environment)
        _ = try create("Tea lights", in: environment)
        let oneTime = try environment.service.addOneTimeNeed(title: "Candles", listID: context.listID)
        let exact = try await CatalogAddDialogue(context: context, name: "candles")
        #expect(exact.candidates.map(\.id) == [candles])
        #expect(exact.existingOneTime == nil)
        _ = try environment.service.addOneTimeNeed(title: "Tea", listID: context.listID)
        let substring = try await CatalogAddDialogue(context: context, name: "tea")
        #expect(substring.candidates.isEmpty)
        #expect(substring.existingOneTime?.title == "Tea")
        #expect(try environment.service.allActiveNeedIDs(householdID: context.householdID).contains(oneTime))
    }

    /// SHOPPING-358: asking to continue from the foreground stalled the iOS 27 action,
    /// so Add item queues the editor directly when the app is already in front.
    @Test func addItemHandOffAsksOnlyWhenTheAppIsNotInFront() async throws {
        let (_, context) = try await fixture()
        let router = context.runtime.actions
        let unknown = try await CatalogAddDialogue(context: context, name: "Space pears")
        var asked = 0
        try await AddGroceryIntent.handOff(unknown, appInFront: true) { _, _ in asked += 1 }
        #expect(asked == 0)
        #expect(router.pending?.destination == .createItem("Space pears"))
        router.cancel()

        try await AddGroceryIntent.handOff(unknown, appInFront: false) { _, _ in asked += 1 }
        #expect(asked == 1)
        #expect(router.pending == nil, "A declined question queues nothing")
        try await AddGroceryIntent.handOff(unknown, appInFront: false) { _, queue in try queue() }
        #expect(router.pending?.destination == .createItem("Space pears"))
        router.cancel()

        try router.enqueue(.groceries, presentationID: context.ready.presentation.id)
        await #expect(throws: ShoppingActionError.busy) {
            try await AddGroceryIntent.handOff(unknown, appInFront: true) { _, _ in asked += 1 }
        }
        // SHOPPING-430: with another request pending, the handoff fails before it asks.
        await #expect(throws: ShoppingActionError.busy) {
            try await AddGroceryIntent.handOff(unknown, appInFront: false) { _, _ in asked += 1 }
        }
        #expect(asked == 1)
        #expect(router.pending?.destination == .groceries)
        router.cancel()
    }

    /// SHOPPING-357 (user decision: confirm partial matches): a lone partial match asks
    /// `Did you mean <name>?`; exact matches, several matches and saved items do not.
    @Test func onlyALonePartialMatchNeedsConfirmation() async throws {
        let (environment, context) = try await fixture()
        let rice = try create("Rice", in: environment)
        let partial = try await CatalogAddDialogue(context: context, name: "ice")
        #expect(partial.candidates.map(\.id) == [rice])
        #expect(partial.partialMatch?.name == "Rice")
        #expect(try await CatalogAddDialogue(context: context, name: " RICE ").partialMatch == nil)
        #expect(try await CatalogAddDialogue(context: context, name: "ice",
            entityID: context.entityID(for: rice)).partialMatch == nil)
        _ = try create("Oat milk", in: environment)
        _ = try create("Buttermilk", in: environment)
        let several = try await CatalogAddDialogue(context: context, name: "milk")
        #expect(several.candidates.count == 2)
        #expect(several.partialMatch == nil)
        #expect(try environment.service.allActiveNeedIDs(householdID: context.householdID).isEmpty,
            "Nothing is added before the question is answered")
    }

    @Test func unknownNameIgnoresPartialOrOtherHomeOneTimeNeeds() async throws {
        let (environment, context) = try await fixture()
        let other = try environment.service.createHousehold(name: "Cabin")
        _ = try environment.service.addOneTimeNeed(title: "Birthday candles", listID: context.listID)
        _ = try environment.service.addOneTimeNeed(title: "Space pears", listID: other.listID)
        #expect(try await CatalogAddDialogue(context: context, name: "candles").existingOneTime == nil)
        let unknown = try await CatalogAddDialogue(context: context, name: "Space pears")
        #expect(unknown.candidates.isEmpty && unknown.existingOneTime == nil)
        try unknown.createInApp()
        #expect(context.runtime.actions.pending?.destination == .createItem("Space pears"))
        context.runtime.actions.cancel()
    }

    @Test func scopedServiceRejectsRetiredReadEvenWithoutCoordinator() throws {
        let environment = try ShoppingPreviewFixtures.make(.empty)
        let authority = UICommandAuthority()
        let service = environment.service.scoped(to: authority)
        authority.retire()
        #expect(throws: UICommandAuthority.Failure.retired) {
            try service.catalogActionItems(householdID: environment.ids.householdID, listID: environment.ids.listID)
        }
    }

    @Test func cancelledDialogueCannotDispatchAnAddOrEditor() async throws {
        let (environment, context) = try await fixture()
        let id = try create("Milk", in: environment)
        let token = try await context.capture(try await context.items())
        let action = Task { @MainActor in try await context.addReceipt(itemID: id, using: token).added }
        action.cancel()
        await #expect(throws: CancellationError.self) { try await action.value }
        let handoff = Task { @MainActor in try context.createInApp(name: "Rice") }
        handoff.cancel()
        await #expect(throws: CancellationError.self) { try await handoff.value }
        #expect(context.runtime.actions.pending == nil)
        #expect(try environment.service.allActiveNeedIDs(householdID: context.householdID).isEmpty)
    }

    @Test func permissionFailureCannotReportSuccessOrLeaveANeed() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("Shopping.sqlite")
        let ids: ShoppingPreviewIDs
        let itemID: UUID
        do {
            let environment = try ShoppingPreviewFixtures.make(.empty, storeURL: url)
            ids = environment.ids
            itemID = try create("Rice", in: environment)
        }
        let persistence = try PersistenceController(configuration: .local(storeURL: url),
                                                    permissionPolicy: DenyPersistencePermissionPolicy())
        let service = NeedService(persistence: persistence)
        let environment = ShoppingPreviewEnvironment(persistence: persistence, service: service, ids: ids)
        let runtime = ShoppingApplicationRuntime(bootstrap: PersistenceBootstrap(preloadedPreviewEnvironment: environment))
        let context = try await CatalogActionContext(runtime: runtime, ready: runtime.ready())
        let token = try await context.capture(try await context.items())
        // SHOPPING-355: a read-only member hears why, not a generic failure.
        await #expect(throws: ShoppingActionError.readOnly) {
            try await context.addReceipt(itemID: itemID, using: token).added
        }
        #expect(try service.allActiveNeedIDs(householdID: ids.householdID).isEmpty)
        #expect(try await context.items().map(\.id) == [itemID])
    }

    /// SHOPPING-355: every store or account error reaches Siri as a spoken failure.
    @Test func storeErrorsBecomeSpokenFailures() {
        #expect(ShoppingActionError(storeFailure: PersistencePermissionError.insertDenied) == .readOnly)
        #expect(ShoppingActionError(storeFailure: PersistencePermissionError.unresolvedStore) == .unavailable)
        #expect(ShoppingActionError(storeFailure: PersonalCartError.accountChanged) == .scopeChanged)
        #expect(ShoppingActionError(storeFailure: ShopperSessionError.accountChanged) == .scopeChanged)
        #expect(ShoppingActionError(storeFailure: NeedServiceError.scopeChanged) == .scopeChanged)
        #expect(ShoppingActionError(storeFailure: NeedServiceError.invalidName) == .unavailable)
        #expect(ShoppingActionError(storeFailure: CocoaError(.fileReadCorruptFile)) == .unavailable)
        #expect(ShoppingActionError(storeFailure: ShoppingActionError.timedOut) == .timedOut)
        #expect(ShoppingActionError(storeFailure: CocoaError(.fileReadCorruptFile), opening: true) == .storeUnavailable)
        #expect(ShoppingActionError(storeFailure: ShopperSessionError.noAccount, opening: true) == .storeUnavailable)
    }

    @Test func storeThatFailedToOpenIsSpoken() async {
        let runtime = ShoppingApplicationRuntime(bootstrap: PersistenceBootstrap(configuration: {
            throw CocoaError(.fileReadCorruptFile)
        }), donationSink: nil)
        await #expect(throws: ShoppingActionError.storeUnavailable) { try await runtime.ready() }
    }

    @Test func blankNameAddsNothingAndAsksForAName() async throws {
        let (environment, context) = try await fixture()
        _ = try create("Rice", in: environment)
        await #expect(throws: ShoppingActionError.missingName) {
            try await CatalogAddDialogue(context: context, name: " \n\t ")
        }
        #expect(try environment.service.allActiveNeedIDs(householdID: context.householdID).isEmpty)
    }

    @Test func busyStoreFailsTheSystemActionWithinItsBound() async throws {
        let environment = try ShoppingPreviewFixtures.make(.empty)
        _ = try create("Rice", in: environment)
        let runtime = ShoppingApplicationRuntime(bootstrap: PersistenceBootstrap(preloadedPreviewEnvironment: environment))
        let context = try await CatalogActionContext(runtime: runtime, ready: runtime.ready(), storeTimeout: .milliseconds(300))
        let busy = DispatchSemaphore(value: 0), entered = DispatchSemaphore(value: 0)
        let writer = environment.persistence.writer
        DispatchQueue.global().async { writer.performAndWait { entered.signal(); busy.wait() } }
        entered.wait()
        let started = ContinuousClock.now
        await #expect(throws: ShoppingActionError.timedOut) { try await context.items() }
        #expect(ContinuousClock.now - started < .seconds(5))
        busy.signal()
        #expect(try await context.items().map(\.name) == ["Rice"])
    }

    @Test func duplicateNeedsGiveASpokenFailureInsteadOfAPersistenceError() async throws {
        let (environment, context) = try await fixture()
        let itemID = try create("Shaving cream", in: environment)
        let needID = try environment.service.addRememberedNeed(itemID: itemID, listID: context.listID)
        let replica = environment.persistence.simulationContext()
        try replica.performAndWait {
            let request = Need.fetchRequest()
            request.predicate = NSPredicate(format: "id == %@", needID as CVarArg)
            let original = try #require(try replica.fetch(request).first)
            let duplicate = try #require(NSEntityDescription.insertNewObject(forEntityName: "Need", into: replica) as? Need)
            duplicate.id = UUID()
            duplicate.kind = NeedKind.remembered.rawValue
            duplicate.title = original.title
            duplicate.notes = "Replica edit"
            duplicate.quantity = original.quantity
            duplicate.urgency = original.urgency
            duplicate.revision = original.revision
            duplicate.archived = false
            duplicate.oneTimeAnyStore = original.oneTimeAnyStore
            duplicate.list = original.list
            duplicate.item = original.item
            try replica.save()
        }
        let items = try await context.items()
        await #expect(throws: ShoppingActionError.unavailable) { try await context.capture(items) }
        #expect(ShoppingActionError.unavailable.errorDescription?.isEmpty == false)
    }

    @Test func savedEntityUsesCurrentNameAndRejectsArchivedOrForeignIdentity() async throws {
        let (environment, context) = try await fixture()
        let id = try create("Milk", in: environment)
        let entityID = context.entityID(for: id)
        try environment.service.saveCatalogItem(itemID: id, householdID: context.householdID,
            values: CatalogItemValues(name: "Oat milk", notes: "", categoryID: nil, anyStore: true, storeIDs: []))
        #expect(try await context.resolve(entityID: entityID).name == "Oat milk")
        let (_, otherHome) = try await fixture()
        await #expect(throws: ShoppingActionError.scopeChanged) { try await otherHome.resolve(entityID: entityID) }
        try environment.service.setCatalogItemArchived(itemID: id, householdID: context.householdID, archived: true)
        await #expect(throws: ShoppingActionError.scopeChanged) { try await context.resolve(entityID: entityID) }
        #expect(try environment.service.allActiveNeedIDs(householdID: context.householdID).isEmpty)
    }

    @Test func conflictingSavedShortcutInputsFailWithoutAddingAnotherItem() async throws {
        let (environment, context) = try await fixture()
        let milk = try create("Oat milk", in: environment)
        _ = try create("Bread", in: environment)
        let entityID = context.entityID(for: milk)
        #expect(try await context.resolve(entityID: entityID, matching: "milk").id == milk)
        await #expect(throws: CatalogActionError.conflictingSelection) {
            try await context.resolve(entityID: entityID, matching: "Bread")
        }
        _ = try create("Milk", in: environment)
        await #expect(throws: CatalogActionError.conflictingSelection) {
            try await context.resolve(entityID: entityID, matching: "Milk")
        }
        #expect(try environment.service.allActiveNeedIDs(householdID: context.householdID).isEmpty)
    }

    @Test func systemSuggestionsStayEmptyWhileExplicitCatalogLookupStillWorks() async throws {
        let (environment, context) = try await fixture()
        for index in 0..<55 { _ = try create(String(format: "Item %02d", index), in: environment) }
        let zucchini = try create("Zucchini", in: environment)
        let query = CatalogItemEntityQuery(runtime: context.runtime)
        let suggestions = try await query.suggestedEntities()
        #expect(suggestions.isEmpty)
        #expect(try await query.entities(matching: "Zucchini").map(\.id) == [context.entityID(for: zucchini)])
        context.ready.presentation.retire()
        #expect(try await query.suggestedEntities().isEmpty)
        await #expect(throws: ShoppingActionError.homeUnavailable) {
            try await query.entities(for: [context.entityID(for: zucchini)])
        }
    }

    @Test func catalogChangesDoNotTriggerShortcutRegistration() async throws {
        let (environment, context) = try await fixture()
        var updates = 0
        let unexpected = XCTestExpectation(description: "Catalog changes do not publish Siri phrases")
        unexpected.isInverted = true
        let registration = ShoppingShortcutsRegistration {
            updates += 1
            if updates > 1 { unexpected.fulfill() }
        }
        #expect(updates == 1)
        _ = try create("Milk", in: environment)
        context.ready.presentation.retire()
        context.runtime.bootstrap.objectWillChange.send()
        #expect(await XCTWaiter.fulfillment(of: [unexpected], timeout: 0.4) == .completed)
        #expect(updates == 1)
        withExtendedLifetime(registration) {}
    }

    private func fixture() async throws -> (ShoppingPreviewEnvironment, CatalogActionContext) {
        let environment = try ShoppingPreviewFixtures.make(.empty)
        let runtime = ShoppingApplicationRuntime(bootstrap: PersistenceBootstrap(preloadedPreviewEnvironment: environment))
        return try await (environment, CatalogActionContext(runtime: runtime, ready: runtime.ready()))
    }

    private func create(_ name: String, in environment: ShoppingPreviewEnvironment) throws -> UUID {
        try environment.service.createCatalogItem(values: CatalogItemValues(
            name: name, notes: "", categoryID: nil, anyStore: true, storeIDs: []), householdID: environment.ids.householdID)
    }

    private func item(_ name: String) -> CatalogActionItem {
        CatalogActionItem(id: UUID(), revision: 1, name: name, category: "Dairy", purchaseRules: "Any store")
    }
}

@Suite("Catalog editor mode", .tags(.unit, .critical))
struct CatalogEditorModeTests {
    private func confirming() -> CatalogEditorMode {
        let token = CatalogAddToken(id: UUID(), householdID: UUID(), listID: UUID(),
            selectedStoreID: nil, entries: [])
        let preview = CatalogAddPreview(token: token, addCount: 0, existingCount: 0,
            needAgainCount: 1, archivedCount: 0, ineligibleCount: 0)
        return .confirming(CatalogAddConfirmation(preview: preview, itemName: "Blueberries"))
    }

    @Test("Need again keeps the editor open when SwiftUI dismisses after the action")
    func confirmingBeforeDismissalKeepsEditor() throws {
        var phase = confirming()
        let expected = try #require(phase.confirmation?.preview.token)
        let token = phase.confirm()
        #expect(token == expected)
        phase.dialogDismissed()
        let finishedOnDismissal = phase.dismissalSettled()
        #expect(!finishedOnDismissal)
        #expect(phase.isAdding)
        #expect(phase.confirmation == nil)
    }

    @Test("Need again still adds and keeps the editor when SwiftUI dismisses before the action")
    func dismissalBeforeConfirmingStillAdds() throws {
        var phase = confirming()
        let expected = try #require(phase.confirmation?.preview.token)
        phase.dialogDismissed()
        #expect(phase.confirmation == nil, "The dialog stops presenting")
        let token = phase.confirm()
        #expect(token == expected)
        #expect(phase.isAdding)
        let finishedOnDismissal = phase.dismissalSettled()
        #expect(!finishedOnDismissal)
        #expect(phase.isAdding)
    }

    @Test("A failed confirmed add leaves the editor open; a successful one finishes it")
    func addCompletionDecidesFinishing() {
        var failed = confirming()
        _ = failed.confirm()
        failed.dialogDismissed()
        _ = failed.dismissalSettled()
        let failedFinishes = failed.addFinished(added: false)
        #expect(!failedFinishes)
        #expect(!failed.isAdding)
        #expect(failed.confirmation == nil)

        var succeeded = confirming()
        _ = succeeded.confirm()
        succeeded.dialogDismissed()
        _ = succeeded.dismissalSettled()
        let succeededFinishes = succeeded.addFinished(added: true)
        #expect(succeededFinishes)
    }

    @Test("Dismissing the review without a choice finishes; Cancel leaves nothing pending")
    func dismissalWithoutChoiceFinishes() {
        var dismissed = confirming()
        dismissed.dialogDismissed()
        #expect(dismissed.confirmation == nil)
        let dismissalFinishes = dismissed.dismissalSettled()
        #expect(dismissalFinishes)
        let settledAgain = dismissed.dismissalSettled()
        #expect(!settledAgain, "A dismissal finishes the editor once")

        for setterFirst in [false, true] {
            var cancelled = confirming()
            if setterFirst { cancelled.dialogDismissed() }
            cancelled.cancel()
            if !setterFirst { cancelled.dialogDismissed() }
            #expect(cancelled.confirmation == nil)
            let dismissalAfterCancelFinishes = cancelled.dismissalSettled()
            #expect(!dismissalAfterCancelFinishes, "Cancel already finished the editor")
        }
        var idle = CatalogEditorMode.editing
        let idleToken = idle.confirm()
        #expect(idleToken == nil)
    }

    @Test("Saving and archiving lock the editor and refuse a second write")
    func writesLockTheEditor() {
        for begin in [{ (mode: inout CatalogEditorMode) in mode.beginSave() },
                      { (mode: inout CatalogEditorMode) in mode.beginArchive() }] {
            var mode = CatalogEditorMode.editing
            let started = begin(&mode)
            #expect(started)
            #expect(mode.isInFlight)
            #expect(!mode.acceptsEdits)
            let started1 = mode.beginSave()
            #expect(!started1)
            let started2 = mode.beginArchive()
            #expect(!started2)
            let token3 = mode.confirm()
            #expect(token3 == nil)
            mode.writeFinished()
            #expect(mode.acceptsEdits)
            #expect(!mode.isInFlight)
        }
    }

    @Test("A save that needs review presents it; a confirmed add stays in flight")
    func saveThenReviewThenAdd() throws {
        let review = try #require(confirming().confirmation)
        var mode = CatalogEditorMode.editing
        let started4 = mode.beginSave()
        #expect(started4)
        mode.review(review)
        mode.writeFinished()
        #expect(mode.confirmation?.id == review.id, "The save's exit does not drop the review")
        #expect(!mode.isInFlight, "The review can be cancelled")
        let started5 = mode.beginSave()
        #expect(!started5, "No save while the review is pending")
        let token6 = mode.confirm()
        #expect(token6 == review.preview.token)
        #expect(mode.isInFlight)
        let started7 = mode.beginSave()
        #expect(!started7)

        var idle = CatalogEditorMode.editing
        idle.review(review)
        #expect(idle.confirmation == nil, "Only a running save can ask for review")
    }
}

@Suite("Catalog individual add step", .tags(.unit, .critical))
struct CatalogIndividualAddStepTests {
    private func entry(_ disposition: CatalogAddDisposition, needID: UUID? = nil) -> CatalogAddEntry {
        CatalogAddEntry(itemID: UUID(), itemRevision: 1, needID: needID,
            needRevision: needID == nil ? nil : 1, disposition: disposition)
    }

    @Test("Save and Add reports a refused add instead of completing")
    func editorRefusalsCarryReasons() {
        #expect(CatalogIndividualAddStep(entry: nil, opensExisting: true)
            == .refuse("This catalog item is no longer available."))
        #expect(CatalogIndividualAddStep(entry: entry(.archived), opensExisting: true)
            == .refuse("Restore this catalog item before adding it."))
        #expect(CatalogIndividualAddStep(entry: entry(.ineligible), opensExisting: true)
            == .refuse("This item is not available for the selected store."))
    }

    @Test("Save and Add opens an existing grocery; row Add reports it")
    func existingGroceryDependsOnEntryPoint() {
        let existing = entry(.focusExisting, needID: UUID())
        #expect(CatalogIndividualAddStep(entry: existing, opensExisting: true) == .openExisting)
        #expect(CatalogIndividualAddStep(entry: existing, opensExisting: false)
            == .refuse("Already on the grocery list"))
        #expect(CatalogIndividualAddStep(entry: entry(.add), opensExisting: false) == .apply)
        #expect(CatalogIndividualAddStep(entry: entry(.needAgain, needID: UUID()), opensExisting: true)
            == .confirmNeedAgain)
    }
}
