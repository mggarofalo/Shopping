import CloudKit
import XCTest
@testable import Shopping

@MainActor
final class ActiveHomeBootstrapTests: XCTestCase {
    private func makeBootstrap(homeCount: Int, pendingInvitation: Bool = false,
                               invitationInbox: Bool = false,
                               accountStatus: @escaping @Sendable () async -> CKAccountStatus = { .available },
                               accountLookup: ShopperSessionProvider.AccountLookup? = nil,
                               notifications: NotificationCenter = NotificationCenter(),
                               observeProvider: (ShopperSessionProvider) -> Void = { _ in },
                               fixturePrepared: (URL, UserDefaults) -> Void = { _, _ in },
                               discoverHomes: @escaping @Sendable (HomeDiscoveryService) async throws -> HomeDiscovery = { service in
                                   try await Task.detached(priority: .utility) { try service.discover() }.value
                               }) async throws -> PersistenceBootstrap {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let suite = "HomeBootstrap." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        fixturePrepared(root, defaults)
        addTeardownBlock {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: root)
        }
        let accountURL = root.appendingPathComponent("Account.sqlite")
        let persistence = try PersistenceController(storeURL: accountURL)
        for index in 0..<homeCount {
            _ = try NeedService(persistence: persistence).createHousehold(name: "Home \(index + 1)")
        }
        for store in persistence.container.persistentStoreCoordinator.persistentStores {
            try persistence.container.persistentStoreCoordinator.remove(store)
        }
        var invitations: HomeInvitationController?
        if pendingInvitation || invitationInbox {
            let inbox = try HomeInvitationInbox(url: root.appendingPathComponent("invitations.json"),
                containerIdentifier: "iCloud.test.home-bootstrap", environment: "Development")
            if pendingInvitation {
                try inbox.enqueue(identity: HomeInvitationIdentity(containerIdentifier: "iCloud.test.home-bootstrap",
                    environment: "Development", share: HomeShareIdentity(recordName: "share", zoneName: "zone", zoneOwnerName: "owner")),
                    metadataArchive: Data([1]))
            }
            invitations = HomeInvitationController(inbox: inbox)
        }
        let provider = try ShopperSessionProvider(containerIdentifier: "iCloud.test.home-bootstrap", environment: "Development",
            cacheDirectory: root.appendingPathComponent("Bindings"), lookup: accountLookup ?? .init(
                status: accountStatus, recordName: { "account-A" }), notifications: notifications)
        let originalSession = try ShopperSession.authenticated(containerIdentifier: "iCloud.test.home-bootstrap",
            environment: "Development", accountRecordName: "account-A")
        observeProvider(provider)
        let bootstrap = PersistenceBootstrap(
            configuration: { .local(storeURL: root.appendingPathComponent("Legacy.sqlite")) },
            defaults: defaults, invitations: invitations, autoResolveFreshAccount: false,
            autoJoinInvitations: false,
            makeAccountProvider: { _ in provider },
            accountStoreDirectory: { root },
            discoverHomes: discoverHomes,
            activateAccountStore: { _, session, _, _ in
                .local(storeURL: session == originalSession ? accountURL
                    : root.appendingPathComponent(session.accountBinding + ".sqlite"))
            }
        )
        retireBeforeCleanup(bootstrap)
        bootstrap.start()
        try await waitForReady(bootstrap)
        let choice = try await bootstrap.prepareInvitationSetup()
        try await bootstrap.confirmInvitationSetup(choice, copyLocal: false)
        await bootstrap.runLoadingTransition()
        try await waitForReady(bootstrap)
        return bootstrap
    }

    private func retireBeforeCleanup(_ bootstrap: PersistenceBootstrap) {
        addTeardownBlock { @MainActor in
            if case .ready(let ready) = bootstrap.state {
                bootstrap.presentationDidDisappear(ready.presentation.id)
            }
            bootstrap.retireAndFail(ShopperSessionError.temporarilyUnavailable)
            await bootstrap.runLoadingTransition()
            let deadline = ContinuousClock.now.advanced(by: .seconds(5))
            while bootstrap.invitations?.isProcessing == true, ContinuousClock.now < deadline {
                try await Task.sleep(for: .milliseconds(10))
            }
            XCTAssertFalse(bootstrap.invitations?.isProcessing == true,
                "Invitation journal work must drain before its fixture directory is removed")
        }
    }

    private func waitForReady(_ bootstrap: PersistenceBootstrap) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while true {
            if case .ready = bootstrap.state { return }
            if case .failed(let error) = bootstrap.state { throw error }
            guard ContinuousClock.now < deadline else { return XCTFail("Bootstrap did not reach ready state") }
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    private func ready(_ bootstrap: PersistenceBootstrap) throws -> PersistenceBootstrap.ReadyState {
        guard case .ready(let ready) = bootstrap.state else {
            throw NSError(domain: "HomeBootstrapTests", code: 1)
        }
        return ready
    }

    func testInactiveHomeDetailsRenameExactHomeWithoutChangingSelectionAndRejectRetiredActions() async throws {
        let bootstrap = try await makeBootstrap(homeCount: 2)
        let homes = bootstrap.homeCoordinator.homes
        XCTAssertEqual(homes.count, 2)
        try await bootstrap.homeEntryCommands.select(homes[0].graph)
        let selected = try ready(bootstrap)
        let scope = try XCTUnwrap(bootstrap.homeDetailsScope(for: homes[1].graph))
        let actions = bootstrap.homeDetailsActions(scope: scope)
        try await actions.rename("Other renamed")
        XCTAssertEqual(try ready(bootstrap).homeScope, selected.homeScope)
        let persistence = selected.persistence
        let discovery = try await Task.detached {
            try HomeDiscoveryService(persistence: persistence).discover()
        }.value
        XCTAssertEqual(discovery.homes.first(where: { $0.graph == homes[1].graph })?.name, "Other renamed")
        XCTAssertEqual(discovery.homes.first(where: { $0.graph == homes[0].graph })?.name, homes[0].name)
        try await bootstrap.homeEntryCommands.select(homes[1].graph)
        do { try await actions.rename("Stale rename"); XCTFail("Retired detail actions must fail") }
        catch { XCTAssertEqual(error as? HomeMembershipError, .scopeChanged) }
    }

    func testColdInvitationDoesNotCreateAnEmptyLocalHomeBeforeAccountSetup() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let suite = "ColdHomeInvitation." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: root)
        }
        let inbox = try HomeInvitationInbox(url: root.appendingPathComponent("invites/inbox.json"),
            containerIdentifier: "iCloud.test.home-bootstrap", environment: "Development")
        try inbox.enqueue(identity: HomeInvitationIdentity(containerIdentifier: "iCloud.test.home-bootstrap",
            environment: "Development", share: HomeShareIdentity(recordName: "share", zoneName: "zone", zoneOwnerName: "owner")),
            metadataArchive: Data([1]))
        let provider = try ShopperSessionProvider(containerIdentifier: "iCloud.test.home-bootstrap",
            environment: "Development", cacheDirectory: root.appendingPathComponent("Bindings"),
            lookup: .init(status: { .noAccount }, recordName: { "unavailable-account" }),
            notifications: NotificationCenter())
        let bootstrap = PersistenceBootstrap(configuration: { .local(storeURL: root.appendingPathComponent("Local.sqlite")) },
            defaults: defaults, invitations: HomeInvitationController(inbox: inbox),
            makeAccountProvider: { _ in provider })
        retireBeforeCleanup(bootstrap)
        bootstrap.start()
        try await waitForFirstHomeDecision(bootstrap)
        XCTAssertNil(try ready(bootstrap).householdID)
        let service = try ready(bootstrap).service
        let storeIsEmpty = try await Task.detached(priority: .userInitiated) {
            try service.isPersistentStoreEmpty()
        }.value
        XCTAssertTrue(storeIsEmpty)
    }

    private func freshBootstrap(accountStatus: CKAccountStatus,
                                invitations: HomeInvitationController? = nil,
                                accountLookup: ShopperSessionProvider.AccountLookup? = nil,
                                seededDirectory: URL? = nil) throws -> PersistenceBootstrap {
        let root = seededDirectory ?? FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let suite = "FreshHomeBootstrap." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let provider = try ShopperSessionProvider(containerIdentifier: "iCloud.test.first-home",
            environment: "Development", cacheDirectory: root.appendingPathComponent("Bindings"),
            lookup: accountLookup ?? .init(status: { accountStatus }, recordName: { "account-A" }),
            notifications: NotificationCenter())
        let bootstrap = PersistenceBootstrap(
            configuration: { .local(storeURL: root.appendingPathComponent("Local.sqlite")) },
            defaults: defaults, invitations: invitations,
            makeAccountProvider: { _ in provider }, accountStoreDirectory: { root },
            activateAccountStore: { _, _, _, _ in
                .local(storeURL: root.appendingPathComponent("Account.sqlite"))
            })
        addTeardownBlock {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: root)
        }
        retireBeforeCleanup(bootstrap)
        return bootstrap
    }

    private func waitForFirstHomeDecision(_ bootstrap: PersistenceBootstrap) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while true {
            // start() already owns the initial load. Drive only the account
            // transition that first-home resolution requested, so a second
            // initial load cannot publish a stale local Create state.
            if case .loading = bootstrap.state, bootstrap.isResolvingFirstAccount {
                await bootstrap.runLoadingTransition()
            }
            if bootstrap.homeEntry.root == .noHomes, !bootstrap.isResolvingFirstAccount { return }
            if case .failed(let error) = bootstrap.state { throw error }
            guard ContinuousClock.now < deadline else { return XCTFail("First-home account decision did not finish") }
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    func testFreshAvailableAccountDiscoversBeforeOfferingAccountHomeCreation() async throws {
        let bootstrap = try freshBootstrap(accountStatus: .available)
        bootstrap.start()
        try await waitForFirstHomeDecision(bootstrap)
        XCTAssertFalse(bootstrap.homeEntry.isLocalStore)
        XCTAssertTrue(bootstrap.homeCoordinator.homes.isEmpty)
        try await bootstrap.createFirstHome()
        try await waitForPublishedHomes(bootstrap, count: 1)
        XCTAssertEqual(bootstrap.homeEntry.currentHomeName, "My Home")
        XCTAssertEqual(bootstrap.homeCoordinator.homes.count, 1)
    }

    func testFreshUnavailableAccountOffersExplicitLocalHomeWithoutAutoCreating() async throws {
        let bootstrap = try freshBootstrap(accountStatus: .noAccount)
        bootstrap.start()
        try await waitForFirstHomeDecision(bootstrap)
        XCTAssertTrue(bootstrap.homeEntry.isLocalStore)
        XCTAssertNil(try ready(bootstrap).householdID)
        XCTAssertTrue(try ready(bootstrap).service.isPersistentStoreEmpty())
        try await bootstrap.createFirstHome()
        XCTAssertEqual(bootstrap.homeEntry.root, .localHome)
        XCTAssertEqual(bootstrap.homeEntry.currentHomeName, "My Home")
    }

    func testImmediateCreateRetiresDeletedPendingIDsBeforeStatusHydration() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        let seeded = try PersistenceController(storeURL: directory.appendingPathComponent("Local.sqlite"))
        addTeardownBlock {
            seeded.writer.performAndWait { seeded.writer.reset() }
            for store in seeded.container.persistentStoreCoordinator.persistentStores {
                try? seeded.container.persistentStoreCoordinator.remove(store)
            }
        }
        let store = try XCTUnwrap(seeded.primaryStore)
        let url = try XCTUnwrap(store.url)
        let storeIdentifier = try XCTUnwrap(store.identifier)
        let journal = LocalHomeCreationJournal(storeURL: url)
        let oldCreation = try journal.begin(name: "Previous home", storeIdentifier: storeIdentifier)
        _ = try NeedService(persistence: seeded).createLocalHousehold(command: oldCreation)
        let graph = try XCTUnwrap(HomeDiscoveryService(persistence: seeded).discover().homes.first?.graph)
        let deletion = HomeDeletionService(persistence: seeded)
        let command = try await deletion.prepare(graph: graph, scope: nil)
        _ = try await deletion.execute(command)
        // Finish the durable fixture before launching Bootstrap. Its initial
        // asynchronous discovery must never observe the home before deletion.
        XCTAssertEqual(try journal.pending(storeIdentifier: storeIdentifier), oldCreation)
        seeded.writer.performAndWait { seeded.writer.reset() }
        seeded.container.viewContext.performAndWait { seeded.container.viewContext.reset() }
        try seeded.container.persistentStoreCoordinator.remove(store)
        let bootstrap = try freshBootstrap(accountStatus: .noAccount, seededDirectory: directory)
        bootstrap.start()
        try await waitForFirstHomeDecision(bootstrap)
        // No explicit deletion-status hydration precedes the first Create action.
        XCTAssertEqual(bootstrap.homeEntry.root, .noHomes)
        try await bootstrap.createFirstHome()
        let fresh = try ready(bootstrap)
        XCTAssertNotNil(fresh.householdID)
        XCTAssertNotEqual(fresh.householdID, oldCreation.householdID)
        XCTAssertNotEqual(fresh.listID, oldCreation.listID)
        XCTAssertEqual(bootstrap.homeEntry.currentHomeName, "My Home")
        XCTAssertEqual(try HomeDiscoveryService(persistence: fresh.persistence).discover().homes.count, 1)
    }

    func testInterruptedLocalFirstHomeCreationResumesOnRelaunch() async throws {
        // committed == false: the app died after journaling, before the save.
        // committed == true: the save landed but the UI never observed it.
        for committed in [false, true] {
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
            let seeded = try PersistenceController(storeURL: directory.appendingPathComponent("Local.sqlite"))
            let store = try XCTUnwrap(seeded.primaryStore)
            let url = try XCTUnwrap(store.url)
            let storeIdentifier = try XCTUnwrap(store.identifier)
            let journal = LocalHomeCreationJournal(storeURL: url)
            let interrupted = try journal.begin(name: "My Home", storeIdentifier: storeIdentifier)
            if committed { _ = try NeedService(persistence: seeded).createLocalHousehold(command: interrupted) }
            seeded.writer.performAndWait { seeded.writer.reset() }
            seeded.container.viewContext.performAndWait { seeded.container.viewContext.reset() }
            try seeded.container.persistentStoreCoordinator.remove(store)

            let bootstrap = try freshBootstrap(accountStatus: .noAccount, seededDirectory: directory)
            bootstrap.start()
            let deadline = ContinuousClock.now.advanced(by: .seconds(5))
            while (try? ready(bootstrap))?.householdID == nil {
                if case .failed(let error) = bootstrap.state { throw error }
                if bootstrap.homeEntry.root == .noHomes, !bootstrap.isResolvingFirstAccount {
                    return XCTFail("Interrupted creation was offered as a fresh Create (committed=\(committed))")
                }
                guard ContinuousClock.now < deadline else { return XCTFail("Relaunch did not finish (committed=\(committed))") }
                try await Task.sleep(for: .milliseconds(10))
            }
            let relaunched = try ready(bootstrap)
            XCTAssertEqual(bootstrap.homeEntry.root, .localHome, "committed=\(committed)")
            XCTAssertEqual(relaunched.householdID, interrupted.householdID, "committed=\(committed)")
            XCTAssertEqual(relaunched.listID, interrupted.listID, "committed=\(committed)")
            XCTAssertEqual(bootstrap.homeEntry.currentHomeName, "My Home", "committed=\(committed)")
            XCTAssertNil(try journal.pending(storeIdentifier: storeIdentifier), "committed=\(committed)")
            XCTAssertEqual(try HomeDiscoveryService(persistence: relaunched.persistence).discover().homes.count, 1)
        }
    }

    func testRelaunchNeverRecreatesDeletedHomeFromPendingLocalCreation() async throws {
        // completed: an ordinary deletion finished before its creation request was retired.
        // submittedStarter: a starter deletion's atomic delete committed, its record still `submitted`.
        for completedDeletion in [true, false] {
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
            let seeded = try PersistenceController(storeURL: directory.appendingPathComponent("Local.sqlite"))
            let store = try XCTUnwrap(seeded.primaryStore)
            let url = try XCTUnwrap(store.url)
            let storeIdentifier = try XCTUnwrap(store.identifier)
            let journal = LocalHomeCreationJournal(storeURL: url)
            let pending = try journal.begin(name: "My Home", storeIdentifier: storeIdentifier)
            _ = try NeedService(persistence: seeded).createLocalHousehold(command: pending)
            if completedDeletion {
                let graph = try XCTUnwrap(HomeDiscoveryService(persistence: seeded).discover().homes.first?.graph)
                let deletion = HomeDeletionService(persistence: seeded)
                let command = try await deletion.prepare(graph: graph, scope: nil)
                _ = try await deletion.execute(command)
            } else {
                let evidence = try XCTUnwrap(LocalStarterJournal(storeURL: url).load())
                try LocalHomeDeletionJournal(storeURL: url).retain(HomeDeletionCommand(id: UUID(),
                    target: .local(graph: evidence.graph, storeURL: url), homeName: evidence.name, preparedAt: Date(),
                    objectURIs: [evidence.graph.rootURI], starterRequirement: evidence))
                let writer = seeded.writer
                try writer.performAndWait {
                    writer.reset()
                    for list in try writer.fetch(GroceryList.fetchRequest()) { writer.delete(list) }
                    for root in try writer.fetch(Household.fetchRequest()) { writer.delete(root) }
                    try writer.save()
                }
            }
            XCTAssertEqual(try journal.pending(storeIdentifier: storeIdentifier), pending)
            seeded.writer.performAndWait { seeded.writer.reset() }
            seeded.container.viewContext.performAndWait { seeded.container.viewContext.reset() }
            try seeded.container.persistentStoreCoordinator.remove(store)

            let bootstrap = try freshBootstrap(accountStatus: .noAccount, seededDirectory: directory)
            bootstrap.start()
            try await waitForFirstHomeDecision(bootstrap)
            let relaunched = try ready(bootstrap)
            XCTAssertEqual(bootstrap.homeEntry.root, .noHomes, "completed=\(completedDeletion)")
            XCTAssertNil(relaunched.householdID, "completed=\(completedDeletion)")
            XCTAssertTrue(try HomeDiscoveryService(persistence: relaunched.persistence).discover().homes.isEmpty,
                          "completed=\(completedDeletion)")
        }
    }

    func testDeferredUnboundInvitationAllowsExplicitOfflineFirstHome() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        let inbox = try HomeInvitationInbox(url: directory.appendingPathComponent("Invitations.json"),
            containerIdentifier: "iCloud.test.first-home", environment: "Development")
        let entry = try inbox.enqueue(identity: HomeInvitationIdentity(containerIdentifier: "iCloud.test.first-home",
            environment: "Development", share: HomeShareIdentity(recordName: "shared-home",
                zoneName: "zone", zoneOwnerName: "owner")), metadataArchive: Data([1]))
        let bootstrap = try freshBootstrap(accountStatus: .noAccount,
            invitations: HomeInvitationController(inbox: inbox))
        bootstrap.start()
        try await waitForFirstHomeDecision(bootstrap)
        XCTAssertTrue(bootstrap.homeEntry.hasPendingInvitation)
        try await bootstrap.dismissJoin(entry.id)
        XCTAssertFalse(bootstrap.homeEntry.invitations.first?.mayAutoOpen == true)
        // Not Now may coincide with the already-started connection. Wait for
        // that exact task and the visible Create state before tapping it.
        if let connection = bootstrap.automaticJoinConnectionTask(for: entry.id) {
            let settled = expectation(description: "Deferred invitation connection settled")
            Task { await connection.value; settled.fulfill() }
            await fulfillment(of: [settled], timeout: 5)
        }
        try await waitForFirstHomeDecision(bootstrap)
        do { try await bootstrap.createFirstHome() }
        catch {
            let entryState = bootstrap.homeEntry
            XCTFail("Create rejected after Not Now: \(error); root=\(entryState.root); local=\(entryState.isLocalStore); "
                + "resolving=\(entryState.isResolvingFirstAccount); pending=\(entryState.hasPendingInvitation); "
                + "open=\(entryState.invitations.first?.mayAutoOpen == true); state=\(bootstrap.state)")
            return
        }
        XCTAssertEqual(bootstrap.homeEntry.root, .localHome)
        XCTAssertEqual(bootstrap.homeEntry.currentHomeName, "My Home")
        XCTAssertEqual(bootstrap.homeEntry.invitations.first?.id, entry.id)
        XCTAssertFalse(bootstrap.invitations?.allEntries.first?.openRequested == true)
    }

    func testDismissingInviteDuringHeldAccountLookupAllowsFirstLocalHome() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        let inbox = try HomeInvitationInbox(url: directory.appendingPathComponent("Invitations.json"),
            containerIdentifier: "iCloud.test.first-home", environment: "Development")
        let entry = try inbox.enqueue(identity: HomeInvitationIdentity(containerIdentifier: "iCloud.test.first-home",
            environment: "Development", share: HomeShareIdentity(recordName: "held-share",
                zoneName: "zone", zoneOwnerName: "owner")), metadataArchive: Data([1]))
        let lookup = HeldSecondAccountLookup()
        addTeardownBlock { await lookup.release() }
        let bootstrap = try freshBootstrap(accountStatus: .noAccount,
            invitations: HomeInvitationController(inbox: inbox),
            accountLookup: .init(status: { await lookup.status() }, recordName: { "account-A" }))
        bootstrap.start()
        try await waitForFirstHomeDecision(bootstrap)
        let heldDeadline = ContinuousClock.now.advanced(by: .seconds(5))
        while !(await lookup.hasHeld()), ContinuousClock.now < heldDeadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        let reachedHeldLookup = await lookup.hasHeld()
        XCTAssertTrue(reachedHeldLookup, "The invitation connection must reach its held account lookup")
        XCTAssertEqual(bootstrap.homeEntry.root, .noHomes)

        try await bootstrap.dismissJoin(entry.id)
        try await bootstrap.createFirstHome()
        XCTAssertEqual(bootstrap.homeEntry.root, .localHome)
        XCTAssertEqual(bootstrap.homeEntry.currentHomeName, "My Home")
        XCTAssertFalse(bootstrap.invitations?.allEntries.first?.openRequested == true)
        let connection = try XCTUnwrap(bootstrap.automaticJoinConnectionTask(for: entry.id))
        let settled = expectation(description: "Dismissed invitation connection settled")
        Task { await connection.value; settled.fulfill() }
        await lookup.release()
        await fulfillment(of: [settled], timeout: 5)
        XCTAssertEqual(bootstrap.homeEntry.root, .localHome)
        XCTAssertEqual(bootstrap.homeEntry.currentHomeName, "My Home")
    }

    func testColdInvitationRestoresSelectionHoldBeforeFirstHomeDiscovery() async throws {
        let bootstrap = try await makeBootstrap(homeCount: 1, pendingInvitation: true)
        XCTAssertTrue(bootstrap.homeCoordinator.pendingInvitation)
        XCTAssertNil(try ready(bootstrap).homeScope)
        XCTAssertEqual(bootstrap.homeCoordinator.readiness, .choiceRequired)
        XCTAssertEqual(bootstrap.homeCoordinator.homes.count, 1)
        XCTAssertTrue(try XCTUnwrap(bootstrap.invitations).hasPendingActivation)
    }

    func testTwoHomesRequireChoiceAndSwitchRetiresCapturedCommands() async throws {
        let bootstrap = try await makeBootstrap(homeCount: 2)
        XCTAssertEqual(bootstrap.homeCoordinator.readiness, .choiceRequired)
        XCTAssertNil(try ready(bootstrap).householdID)
        let homes = bootstrap.homeCoordinator.homes
        try await bootstrap.selectHome(homes[0].graph)
        let old = try ready(bootstrap)
        let originalScope = try XCTUnwrap(old.homeScope)
        let cart = try XCTUnwrap(old.personalCartService)
        let needID = try old.service.addOneTimeNeed(title: "Original groceries", quantity: 2,
            householdID: originalScope.graph.householdID, listID: originalScope.graph.listID)
        try cart.cart(needID: needID, householdID: originalScope.graph.householdID, listID: originalScope.graph.listID)
        let entries = try cart.entries(householdID: originalScope.graph.householdID, listID: originalScope.graph.listID)
        let checkout = try cart.prepareCheckout(tokens: entries.map(\.token))
        let draft = CatalogEditorDraft(itemID: nil, name: "Unfinished bread", notes: "Keep this draft",
            categoryID: nil, anyStore: true, storeIDs: [])
        let lease = bootstrap.editorDrafts.open(scope: originalScope, editor: "catalog.new")
        try bootstrap.editorDrafts.save(draft, lease: lease)

        try await bootstrap.selectHome(homes[1].graph)
        let other = try ready(bootstrap)
        let otherScope = try XCTUnwrap(other.homeScope)
        XCTAssertFalse(old.presentation.isActive)
        XCTAssertEqual(other.householdID, homes[1].graph.householdID)
        XCTAssertThrowsError(try old.service.createCategory(name: "Stale", householdID: homes[0].graph.householdID))
        XCTAssertThrowsError(try cart.checkout(checkout)) { error in
            XCTAssertEqual(error as? UICommandAuthority.Failure, .retired)
        }
        XCTAssertNil(try bootstrap.editorDrafts.load(CatalogEditorDraft.self, scope: otherScope, editor: "catalog.new"))
        let otherCart = try XCTUnwrap(other.personalCartService)
        XCTAssertTrue(try otherCart.entries(householdID: otherScope.graph.householdID, listID: otherScope.graph.listID).isEmpty)
        XCTAssertTrue(try otherCart.history(householdID: originalScope.graph.householdID, listID: originalScope.graph.listID).isEmpty)
        XCTAssertTrue(try otherCart.history(householdID: otherScope.graph.householdID, listID: otherScope.graph.listID).isEmpty)

        try await bootstrap.selectHome(originalScope.graph)
        let returned = try ready(bootstrap)
        let returnedScope = try XCTUnwrap(returned.homeScope)
        let returnedCart = try XCTUnwrap(returned.personalCartService)
        XCTAssertEqual(returnedScope, originalScope)
        XCTAssertNotEqual(returned.presentation.id, old.presentation.id)
        XCTAssertEqual(try returnedCart.entries(householdID: originalScope.graph.householdID, listID: originalScope.graph.listID), entries)
        XCTAssertEqual(try returnedCart.outstandingNeedIDs(householdID: originalScope.graph.householdID, listID: originalScope.graph.listID), [needID])
        XCTAssertEqual(try bootstrap.editorDrafts.load(CatalogEditorDraft.self, scope: returnedScope, editor: "catalog.new"), draft)
        let reopenedLease = bootstrap.editorDrafts.open(scope: returnedScope, editor: "catalog.new")
        bootstrap.editorDrafts.finish(lease)
        XCTAssertEqual(try bootstrap.editorDrafts.load(CatalogEditorDraft.self, scope: returnedScope, editor: "catalog.new"), draft,
            "Completion from the retired editor must not remove its reopened draft")
        bootstrap.editorDrafts.finish(reopenedLease)
        XCTAssertEqual(bootstrap.homeCoordinator.homes.count, 2)
    }

    func testTemporaryAccountUnavailabilityKeepsMountedHomeCartCheckoutAndDraft() async throws {
        let account = BootstrapAccountAvailability()
        var observedProvider: ShopperSessionProvider?
        let bootstrap = try await makeBootstrap(homeCount: 2, accountStatus: { await account.status },
            observeProvider: { observedProvider = $0 })
        let provider = try XCTUnwrap(observedProvider)
        try await bootstrap.selectHome(try XCTUnwrap(bootstrap.homeCoordinator.homes.first).graph)
        let original = try ready(bootstrap)
        let scope = try XCTUnwrap(original.homeScope)
        let session = try provider.currentSession()
        let cart = try XCTUnwrap(original.personalCartService)
        let needID = try original.service.addOneTimeNeed(title: "Retained groceries", quantity: 3,
            householdID: scope.graph.householdID, listID: scope.graph.listID)
        try cart.cart(needID: needID, householdID: scope.graph.householdID, listID: scope.graph.listID)
        let entries = try cart.entries(householdID: scope.graph.householdID, listID: scope.graph.listID)
        let checkout = try cart.prepareCheckout(tokens: entries.map(\.token))
        let draft = CatalogEditorDraft(itemID: nil, name: "Still editing", notes: "Account A notes",
            categoryID: nil, anyStore: true, storeIDs: [])
        try bootstrap.editorDrafts.save(draft, scope: scope, editor: "catalog.new")

        // Apple: for temporarilyUnavailable, don't delete cached data. The saved account keeps shopping.
        await account.setUnavailable(true)
        await provider.refresh()
        XCTAssertEqual(provider.state, .cached(session))
        await Task.yield()
        XCTAssertTrue(original.presentation.isActive, "A transient answer must not retire the mounted home")
        XCTAssertEqual(try ready(bootstrap).presentation.id, original.presentation.id)
        XCTAssertEqual(bootstrap.homeCoordinator.activeScope, scope)
        XCTAssertEqual(bootstrap.homeSharingStatus.summary.title, "Using saved account")
        XCTAssertFalse(original.persistence.container.persistentStoreCoordinator.persistentStores.isEmpty)
        XCTAssertEqual(try bootstrap.editorDrafts.load(CatalogEditorDraft.self, scope: scope, editor: "catalog.new"), draft)
        _ = try cart.checkout(checkout)
        XCTAssertTrue(try cart.entries(householdID: scope.graph.householdID, listID: scope.graph.listID).isEmpty)
        XCTAssertFalse(try cart.history(householdID: scope.graph.householdID, listID: scope.graph.listID).isEmpty)

        await account.setUnavailable(false)
        bootstrap.applicationDidEnterForeground()
        try await waitForState("foreground re-verification") { provider.state == .ready(session) }
        XCTAssertEqual(try ready(bootstrap).presentation.id, original.presentation.id)
        XCTAssertTrue(original.presentation.isActive)
    }

    func testAccountStatusNotificationForSameAccountKeepsMountedHomeCartAndDraft() async throws {
        let center = NotificationCenter()
        let account = BootstrapMutableAccount()
        var observedProvider: ShopperSessionProvider?
        let bootstrap = try await makeBootstrap(homeCount: 1, accountLookup: account.lookup,
            notifications: center, observeProvider: { observedProvider = $0 })
        let provider = try XCTUnwrap(observedProvider)
        let original = try ready(bootstrap)
        let scope = try XCTUnwrap(original.homeScope)
        let session = try provider.currentSession()
        let cart = try XCTUnwrap(original.personalCartService)
        let needID = try original.service.addOneTimeNeed(title: "Retained groceries", quantity: 3,
            householdID: scope.graph.householdID, listID: scope.graph.listID)
        try cart.cart(needID: needID, householdID: scope.graph.householdID, listID: scope.graph.listID)
        let entries = try cart.entries(householdID: scope.graph.householdID, listID: scope.graph.listID)
        let checkout = try cart.prepareCheckout(tokens: entries.map(\.token))
        let draft = CatalogEditorDraft(itemID: nil, name: "Retained draft", notes: "Keep this",
            categoryID: nil, anyStore: true, storeIDs: [])
        try bootstrap.editorDrafts.save(draft, scope: scope, editor: "catalog.new")
        bootstrap.presentationDidAppear(original.presentation.id)

        // A burst is a prompt to re-check. The saved account stays usable meanwhile.
        for _ in 0..<3 { center.post(name: .CKAccountChanged, object: nil) }
        XCTAssertEqual(try provider.currentSession(), session)
        try await waitForState("same-account re-verification") { provider.state == .ready(session) }
        await Task.yield()
        XCTAssertTrue(original.presentation.isActive, "Re-verifying the same account must not retire the home")
        XCTAssertEqual(try ready(bootstrap).presentation.id, original.presentation.id)
        XCTAssertFalse(original.persistence.container.persistentStoreCoordinator.persistentStores.isEmpty)
        XCTAssertEqual(try bootstrap.editorDrafts.load(CatalogEditorDraft.self, scope: scope, editor: "catalog.new"), draft)
        XCTAssertEqual(try cart.outstandingNeedIDs(householdID: scope.graph.householdID,
            listID: scope.graph.listID), [needID])
        _ = try cart.checkout(checkout)
        XCTAssertTrue(try cart.entries(householdID: scope.graph.householdID, listID: scope.graph.listID).isEmpty)
    }

    func testAccountStatusNotificationSwitchesStoresAndReturningPreservesOriginalCart() async throws {
        let center = NotificationCenter()
        let account = BootstrapMutableAccount()
        let bootstrap = try await makeBootstrap(homeCount: 1, accountLookup: account.lookup, notifications: center)
        let original = try ready(bootstrap)
        let scope = try XCTUnwrap(original.homeScope)
        let cart = try XCTUnwrap(original.personalCartService)
        let needID = try original.service.addOneTimeNeed(title: "Account A groceries", quantity: 1,
            householdID: scope.graph.householdID, listID: scope.graph.listID)
        try cart.cart(needID: needID, householdID: scope.graph.householdID, listID: scope.graph.listID)
        let entries = try cart.entries(householdID: scope.graph.householdID, listID: scope.graph.listID)
        let checkout = try cart.prepareCheckout(tokens: entries.map(\.token))
        let originalURL = original.persistence.primaryStore?.url
        await account.setName("account-B")
        center.post(name: .CKAccountChanged, object: nil)
        try await waitForRetirement(original, in: bootstrap)
        await bootstrap.runLoadingTransition()
        try await waitForReady(bootstrap)
        let other = try ready(bootstrap)
        XCTAssertNil(other.homeScope)
        XCTAssertNotEqual(other.persistence.primaryStore?.url, originalURL)
        XCTAssertThrowsError(try cart.checkout(checkout))
        XCTAssertTrue(try XCTUnwrap(other.personalCartService).entries(householdID: scope.graph.householdID,
            listID: scope.graph.listID).isEmpty)

        await account.setName("account-A")
        center.post(name: .CKAccountChanged, object: nil)
        try await waitForRetirement(other, in: bootstrap)
        await bootstrap.runLoadingTransition()
        try await waitForReady(bootstrap)
        let returned = try ready(bootstrap)
        XCTAssertEqual(returned.homeScope, scope)
        XCTAssertEqual(try XCTUnwrap(returned.personalCartService).entries(householdID: scope.graph.householdID,
            listID: scope.graph.listID), entries)
        XCTAssertThrowsError(try cart.checkout(checkout))
    }

    func testAccountChangeDefersQueuedNavigationBeforeNewMountAndColdReturnKeepsPriorHome() async throws {
        let center = NotificationCenter()
        let account = BootstrapMutableAccount()
        var root: URL?
        var defaults: UserDefaults?
        let bootstrap = try await makeBootstrap(homeCount: 1, invitationInbox: true,
            accountLookup: account.lookup, notifications: center,
            fixturePrepared: { root = $0; defaults = $1 })
        let original = try ready(bootstrap)
        let originalScope = try XCTUnwrap(original.homeScope)
        let controller = try XCTUnwrap(bootstrap.invitations)
        let originalSession = try ShopperSession.authenticated(containerIdentifier: "iCloud.test.home-bootstrap",
            environment: "Development", accountRecordName: "account-A")
        let entry = try await controller.enqueue(identity: HomeInvitationIdentity(
            containerIdentifier: "iCloud.test.home-bootstrap", environment: "Development",
            share: HomeShareIdentity(recordName: "share", zoneName: "zone", zoneOwnerName: "owner")),
            metadataArchive: Data([1]))
        XCTAssertEqual(entry.session, originalSession)
        XCTAssertTrue(entry.openRequested)

        let held = expectation(description: "Replacement account verification held")
        await account.setName("account-B")
        await account.holdNextRecord { held.fulfill() }
        addTeardownBlock { await account.releaseRecord() }
        center.post(name: .CKAccountChanged, object: nil)
        await fulfillment(of: [held], timeout: 5)
        XCTAssertTrue(original.presentation.isActive, "An unanswered re-check does not retire the mounted home")
        await account.releaseRecord()
        try await waitForRetirement(original, in: bootstrap)
        await bootstrap.runLoadingTransition()
        try await waitForReady(bootstrap)
        XCTAssertFalse(controller.allEntries.first { $0.id == entry.id }?.openRequested == true,
            "The old intent is committed before the replacement account mounts")
        XCTAssertNil(try ready(bootstrap).homeScope)

        bootstrap.retireAndFail(ShopperSessionError.temporarilyUnavailable)
        await bootstrap.runLoadingTransition()
        let relaunchCenter = NotificationCenter()
        let relaunchRoot = try XCTUnwrap(root)
        let relaunchDefaults = try XCTUnwrap(defaults)
        let restoredInbox = try HomeInvitationInbox(url: relaunchRoot.appendingPathComponent("invitations.json"),
            containerIdentifier: "iCloud.test.home-bootstrap", environment: "Development")
        XCTAssertFalse(restoredInbox.entries.first { $0.id == entry.id }?.openRequested == true)
        let restoredProvider = try ShopperSessionProvider(containerIdentifier: "iCloud.test.home-bootstrap",
            environment: "Development", cacheDirectory: relaunchRoot.appendingPathComponent("Bindings"),
            lookup: account.lookup, notifications: relaunchCenter)
        let relaunched = PersistenceBootstrap(
            configuration: { .local(storeURL: relaunchRoot.appendingPathComponent("Legacy.sqlite")) },
            defaults: relaunchDefaults, invitations: HomeInvitationController(inbox: restoredInbox),
            autoResolveFreshAccount: false, autoJoinInvitations: true,
            makeAccountProvider: { _ in restoredProvider }, accountStoreDirectory: { relaunchRoot },
            activateAccountStore: { _, session, _, _ in
                .local(storeURL: session == originalSession
                    ? relaunchRoot.appendingPathComponent("Account.sqlite")
                    : relaunchRoot.appendingPathComponent(session.accountBinding + ".sqlite"))
            }
        )
        retireBeforeCleanup(relaunched)
        relaunched.activatePersonalCarts(importLegacy: false)
        await relaunched.runLoadingTransition()
        try await waitForReady(relaunched)
        XCTAssertNil(try ready(relaunched).homeScope)
        await account.setName("account-A")
        let beforeReturn = try ready(relaunched)
        relaunchCenter.post(name: .CKAccountChanged, object: nil)
        try await waitForRetirement(beforeReturn, in: relaunched)
        await relaunched.runLoadingTransition()
        try await waitForReady(relaunched)
        XCTAssertEqual(try ready(relaunched).homeScope, originalScope)
        XCTAssertFalse(relaunched.invitations?.allEntries.first { $0.id == entry.id }?.openRequested == true)
        try await relaunched.invitations?.requestOpen(entry.id)
        XCTAssertTrue(relaunched.invitations?.allEntries.first { $0.id == entry.id }?.openRequested == true,
            "A deliberate Open still owns navigation")
    }

    func testCachedOtherAccountDefersOldIntentWhenVerifiedBeforeReturning() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let suite = "CachedHomeNavigation." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        DeviceHomeModeStore(defaults: defaults).save(.account)
        addTeardownBlock {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: root)
        }
        let namespace = "iCloud.test.home-bootstrap"
        let originalSession = try ShopperSession.authenticated(containerIdentifier: namespace,
            environment: "Development", accountRecordName: "account-A")
        let inboxURL = root.appendingPathComponent("invitations.json")
        let inbox = try HomeInvitationInbox(url: inboxURL, containerIdentifier: namespace, environment: "Development")
        try inbox.setSession(originalSession)
        let old = try inbox.enqueue(identity: HomeInvitationIdentity(containerIdentifier: namespace,
            environment: "Development", share: HomeShareIdentity(recordName: "old-share",
                zoneName: "zone", zoneOwnerName: "owner")), metadataArchive: Data([1]))
        let controller = HomeInvitationController(inbox: try HomeInvitationInbox(url: inboxURL,
            containerIdentifier: namespace, environment: "Development"))
        await controller.prepare()
        let bindings = root.appendingPathComponent("Bindings")
        let warming = try ShopperSessionProvider(containerIdentifier: namespace, environment: "Development",
            cacheDirectory: bindings, lookup: .init(status: { .available }, recordName: { "account-B" }))
        await warming.refresh()
        let cachedB = try warming.currentSession()
        let account = BootstrapMutableAccount()
        await account.setName("account-B")
        await account.setStatus(.available, networkUnavailable: true)
        let center = NotificationCenter()
        let provider = try ShopperSessionProvider(containerIdentifier: namespace, environment: "Development",
            cacheDirectory: bindings, lookup: account.lookup, notifications: center)
        let bootstrap = PersistenceBootstrap(
            configuration: { .local(storeURL: root.appendingPathComponent("Legacy.sqlite")) },
            defaults: defaults, invitations: controller, autoResolveFreshAccount: false,
            autoJoinInvitations: true, makeAccountProvider: { _ in provider }, accountStoreDirectory: { root },
            activateAccountStore: { _, session, _, _ in
                .local(storeURL: root.appendingPathComponent(session.accountBinding + ".sqlite"))
            })
        retireBeforeCleanup(bootstrap)
        bootstrap.activatePersonalCarts(importLegacy: false)
        await bootstrap.runLoadingTransition()
        _ = try await waitForReady(bootstrap)
        XCTAssertEqual(provider.state, .cached(cachedB))
        XCTAssertTrue(controller.allEntries.first { $0.id == old.id }?.openRequested == true,
            "A cached pointer alone must not retire another account's intent")

        await account.setStatus(.available, networkUnavailable: false)
        bootstrap.applicationDidEnterForeground()
        try await waitForState("verified account B to retire its old intent") {
            if case .ready(let session) = provider.state {
                return session == cachedB
                    && controller.allEntries.first { $0.id == old.id }?.openRequested == false
            }
            return false
        }
        XCTAssertFalse(try HomeInvitationInbox(url: inboxURL, containerIdentifier: namespace,
            environment: "Development").entries.first { $0.id == old.id }?.openRequested == true)

        await account.setName("account-A")
        let previous = try ready(bootstrap)
        center.post(name: .CKAccountChanged, object: nil)
        try await waitForRetirement(previous, in: bootstrap)
        await bootstrap.runLoadingTransition()
        _ = try await waitForReady(bootstrap)
        XCTAssertFalse(controller.allEntries.first { $0.id == old.id }?.openRequested == true)
    }

    func testAccountStatusNotificationSignOutCannotReopenCachedAccount() async throws {
        try await assertAccountNotificationFails(status: .noAccount, networkUnavailable: false, expected: .noAccount)
    }

    func testAccountStatusNotificationNetworkFailureKeepsSavedAccountMounted() async throws {
        let center = NotificationCenter()
        let account = BootstrapMutableAccount()
        var observedProvider: ShopperSessionProvider?
        let bootstrap = try await makeBootstrap(homeCount: 1, accountLookup: account.lookup,
            notifications: center, observeProvider: { observedProvider = $0 })
        let provider = try XCTUnwrap(observedProvider)
        let original = try ready(bootstrap)
        let session = try provider.currentSession()
        await account.setStatus(.available, networkUnavailable: true)
        // The notification announces the unverified state synchronously; the re-check announces its answer.
        let answered = expectation(description: "Demotion and re-check answer")
        answered.expectedFulfillmentCount = 2
        let observer = provider.observeSessionChanges { state, _ in
            if state == .cached(session) { answered.fulfill() }
        }
        center.post(name: .CKAccountChanged, object: nil)
        await fulfillment(of: [answered], timeout: 5)
        provider.removeSessionObserver(observer)
        await Task.yield()
        XCTAssertEqual(provider.state, .cached(session), "A network failure keeps the saved account")
        XCTAssertTrue(original.presentation.isActive)
        XCTAssertEqual(try ready(bootstrap).presentation.id, original.presentation.id)
        XCTAssertFalse(original.persistence.container.persistentStoreCoordinator.persistentStores.isEmpty)
        _ = try original.service.createCategory(name: "Saved offline", householdID: try XCTUnwrap(original.householdID))
    }

    func testAccountNotificationDuringReverificationIgnoresLateIdentity() async throws {
        let center = NotificationCenter()
        let account = BootstrapMutableAccount()
        var observedProvider: ShopperSessionProvider?
        let bootstrap = try await makeBootstrap(homeCount: 1, accountLookup: account.lookup,
            notifications: center, observeProvider: { observedProvider = $0 })
        let provider = try XCTUnwrap(observedProvider)
        let original = try ready(bootstrap)
        let scope = try XCTUnwrap(original.homeScope)
        let session = try provider.currentSession()
        let requested = expectation(description: "Reverification suspended")
        let lookupsBefore = await account.recordLookupCount
        await account.setName("account-B")
        await account.holdNextRecord { requested.fulfill() }
        addTeardownBlock { await account.releaseRecord() }
        center.post(name: .CKAccountChanged, object: nil)
        await fulfillment(of: [requested], timeout: 5)
        await account.setName("account-A")
        center.post(name: .CKAccountChanged, object: nil)
        try await waitForState("newer re-check verifies account A") { provider.state == .ready(session) }
        // The first re-check now answers with account B; it is older than the notification that followed it.
        await account.releaseRecord()
        try await waitForLookup("both re-checks answered") { await account.recordLookupCount >= lookupsBefore + 2 }
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(provider.state, .ready(session), "A late identity cannot replace a newer answer")
        XCTAssertTrue(original.presentation.isActive)
        XCTAssertEqual(try ready(bootstrap).homeScope, scope)
    }

    private func assertAccountNotificationFails(status: CKAccountStatus, networkUnavailable: Bool,
                                                expected: ShopperSessionError) async throws {
        let center = NotificationCenter()
        let account = BootstrapMutableAccount()
        var provider: ShopperSessionProvider?
        let bootstrap = try await makeBootstrap(homeCount: 1, accountLookup: account.lookup,
            notifications: center, observeProvider: { provider = $0 })
        let original = try ready(bootstrap)
        let originalURL = try XCTUnwrap(original.persistence.primaryStore?.url)
        await account.setStatus(status, networkUnavailable: networkUnavailable)
        center.post(name: .CKAccountChanged, object: nil)
        try await waitForRetirement(original, in: bootstrap)
        await bootstrap.runLoadingTransition()
        try await waitForState("bootstrap failure") {
            if case .failed = bootstrap.state { return true }
            return false
        }
        guard case .failed(let error) = bootstrap.state else { return XCTFail("Must stay blocked") }
        XCTAssertEqual(error as? ShopperSessionError, expected)
        XCTAssertThrowsError(try XCTUnwrap(provider).currentSession())
        XCTAssertNil(bootstrap.homeCoordinator.activeScope)
        XCTAssertTrue(original.persistence.container.persistentStoreCoordinator.persistentStores.isEmpty)
        XCTAssertTrue(FileManager.default.fileExists(atPath: originalURL.path))
    }

    private func waitForLookup(_ description: String, until condition: () async -> Bool) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while await !condition() {
            guard ContinuousClock.now < deadline else { return XCTFail("Timed out waiting for \(description)") }
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    private func waitForRetirement(_ ready: PersistenceBootstrap.ReadyState, in bootstrap: PersistenceBootstrap,
                                   file: StaticString = #filePath, line: UInt = #line) async throws {
        // Discovery can also retire a presentation. Wait for the account
        // transition itself, which runLoadingTransition then consumes.
        try await waitForState("presentation retirement by a pending transition", file: file, line: line) {
            guard !ready.presentation.isActive, case .loading = bootstrap.state else { return false }
            return true
        }
    }

    private actor DiscoveryFailureSwitch {
        private(set) var failing = false
        func fail() { failing = true }
    }

    func testRediscoveryFailureAfterHistoryPassKeepsStoresOpen() async throws {
        let failure = DiscoveryFailureSwitch()
        let startupDiscovery = expectation(description: "Startup discovery succeeded")
        startupDiscovery.assertForOverFulfill = false
        let bootstrap = try await makeBootstrap(homeCount: 1, discoverHomes: { service in
            if await failure.failing { throw CocoaError(.fileReadUnknown) }
            let snapshot = try await Task.detached(priority: .utility) { try service.discover() }.value
            startupDiscovery.fulfill()
            return snapshot
        })
        await fulfillment(of: [startupDiscovery], timeout: 5)
        let opened = try ready(bootstrap)
        await failure.fail()
        // The history pass's rediscovery records the failure instead of
        // throwing it into the history failure path (SHOPPING-465).
        try await bootstrap.applyHistoryPass(PersistentHistoryConsumer.Summary(transactionCount: 1))
        XCTAssertEqual(bootstrap.homeDiscoveryError as? CocoaError, CocoaError(.fileReadUnknown))
        XCTAssertTrue(bootstrap.homeEntry.homeDiscoveryFailed)
        XCTAssertTrue(opened.presentation.isActive)
        XCTAssertEqual(try ready(bootstrap).presentation.id, opened.presentation.id)
    }

    private actor IncompleteDiscoverySwitch {
        private(set) var incomplete = false
        func set(_ value: Bool) { incomplete = value }
    }

    /// SHOPPING-464: on a cold launch the stores open before discovery finishes. Siri
    /// waits through `Loading Homes…` and fails at once only when loading ends.
    func testSiriReadinessWaitsWhileHomesAreStillLoading() async throws {
        let discovery = IncompleteDiscoverySwitch()
        let bootstrap = try await makeBootstrap(homeCount: 0, discoverHomes: { service in
            if await discovery.incomplete { return HomeDiscovery(homes: [], hasIncompleteRoots: true) }
            return try await Task.detached(priority: .utility) { try service.discover() }.value
        })
        let runtime = ShoppingApplicationRuntime(bootstrap: bootstrap, donationSink: nil)
        await discovery.set(true)
        try await bootstrap.refreshHomes()
        XCTAssertEqual(bootstrap.homeEntry.root, .waitingForHomes)
        XCTAssertNil(try ready(bootstrap).householdID)
        do { _ = try await runtime.ready(timeout: .milliseconds(300)); XCTFail("No home is open yet") }
        catch { XCTAssertEqual(error as? ShoppingActionError, .loading) }

        await discovery.set(false)
        try await bootstrap.refreshHomes()
        XCTAssertEqual(bootstrap.homeEntry.root, .noHomes)
        let started = ContinuousClock.now
        do { _ = try await runtime.ready(timeout: .seconds(5)); XCTFail("No home exists") }
        catch { XCTAssertEqual(error as? ShoppingActionError, .homeUnavailable) }
        XCTAssertLessThan(ContinuousClock.now - started, .seconds(2))
    }

    func testNewHomeKeepsTypedNameAfterFinishingPendingCreation() async throws {
        let startupDiscovery = expectation(description: "Startup discovery finished")
        startupDiscovery.assertForOverFulfill = false
        let bootstrap = try await makeBootstrap(homeCount: 0, discoverHomes: { service in
            let snapshot = try await Task.detached(priority: .utility) { try service.discover() }.value
            startupDiscovery.fulfill()
            return snapshot
        })
        await fulfillment(of: [startupDiscovery], timeout: 5)
        // Saved but never acknowledged, as after a kill during creation.
        let interrupted = try await bootstrap.createHome(name: "My Home")
        let pendingBefore = try await bootstrap.pendingHomeCreation()
        XCTAssertEqual(pendingBefore, interrupted.command)

        let cabin = try await bootstrap.createHomeFinishingPending(name: "Cabin")
        XCTAssertEqual(cabin.command.name, "Cabin")
        XCTAssertNotEqual(cabin.householdID, interrupted.householdID)
        XCTAssertTrue(cabin.selected)
        XCTAssertEqual(try ready(bootstrap).householdID, cabin.householdID)
        try await waitForPublishedHomes(bootstrap, count: 2)
        XCTAssertEqual(Set(bootstrap.homeCoordinator.homes.map(\.name)), ["My Home", "Cabin"])
        XCTAssertTrue(bootstrap.homeCoordinator.homes.contains { $0.graph.householdID == interrupted.householdID },
            "The pending creation finishes with its original IDs")
        let pendingAfter = try await bootstrap.pendingHomeCreation()
        XCTAssertEqual(pendingAfter, cabin.command)
        try await bootstrap.acknowledgeHomeCreation(cabin)
        let acknowledged = try await bootstrap.pendingHomeCreation()
        XCTAssertNil(acknowledged)
    }

    func testExplicitCreationWorksFromEmptyImportWithoutReplacingAnotherHome() async throws {
        let startupDiscovery = expectation(description: "Startup access replay fetched its home discovery")
        let bootstrap = try await makeBootstrap(homeCount: 0, discoverHomes: { service in
            let snapshot = try await Task.detached(priority: .utility) { try service.discover() }.value
            startupDiscovery.fulfill()
            return snapshot
        })
        // Ready state precedes startup access replay. Establish its discovery
        // request before exercising creation without a competing refresh.
        await fulfillment(of: [startupDiscovery], timeout: 5)
        XCTAssertNil(try ready(bootstrap).householdID)
        XCTAssertTrue(bootstrap.homeCoordinator.homes.isEmpty)
        let first = try await bootstrap.createHome(name: "Our home")
        XCTAssertTrue(first.selected)
        XCTAssertEqual(try ready(bootstrap).householdID, first.householdID)
        XCTAssertEqual(try ready(bootstrap).listID, first.listID)
        try await bootstrap.acknowledgeHomeCreation(first)
        let previous = try ready(bootstrap)
        let second = try await bootstrap.createHome(name: "Other home")
        XCTAssertTrue(second.selected)
        XCTAssertEqual(try ready(bootstrap).householdID, second.householdID)
        XCTAssertEqual(try ready(bootstrap).listID, second.listID)
        XCTAssertFalse(previous.presentation.isActive)
        XCTAssertNotEqual(first.householdID, second.householdID)
        XCTAssertEqual(Set(bootstrap.homeCoordinator.homes.map(\.graph.householdID)), [first.householdID, second.householdID])
        try await bootstrap.selectHome(XCTUnwrap(bootstrap.homeCoordinator.homes.first { $0.graph.householdID == first.householdID }).graph)
        XCTAssertEqual(try ready(bootstrap).householdID, first.householdID)
    }

    private func waitForPublishedHomes(_ bootstrap: PersistenceBootstrap, count: Int) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while bootstrap.homeCoordinator.homes.count != count, ContinuousClock.now < deadline {
            // A newer startup/history request can supersede the awaited refresh.
            // Observe its publication without issuing another discovery action.
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(bootstrap.homeCoordinator.homes.count, count)
    }

    func testConcurrentDiscoveryCannotReportCommittedCreationAsFailure() async throws {
        let bootstrap = try await makeBootstrap(homeCount: 1)
        var reachedBoundary = false
        let created = try await bootstrap.createHome(name: "Created during refresh") {
            // The creation's discovery request exists and its snapshot was fetched.
            // Force another request to supersede it before it can reconcile.
            do {
                try await bootstrap.refreshHomes()
                try await waitForPublishedHomes(bootstrap, count: 2)
            } catch { XCTFail("Intervening discovery failed: \(error)") }
            reachedBoundary = true
        }
        XCTAssertTrue(reachedBoundary)
        XCTAssertFalse(created.selected)
        try await bootstrap.refreshHomes()
        try await waitForPublishedHomes(bootstrap, count: 2)
        XCTAssertEqual(bootstrap.homeCoordinator.homes.filter { $0.graph.householdID == created.householdID }.count, 1)
        XCTAssertFalse(bootstrap.isCreatingHome)
    }
}

private actor BootstrapAccountAvailability {
    var status: CKAccountStatus = .available
    func setUnavailable(_ unavailable: Bool) { status = unavailable ? .temporarilyUnavailable : .available }
}

private actor HeldSecondAccountLookup {
    private var requests = 0
    private var held = false
    private var released = false
    private var resume: CheckedContinuation<Void, Never>?

    func status() async -> CKAccountStatus {
        requests += 1
        if requests == 2 {
            held = true
            if !released { await withCheckedContinuation { resume = $0 } }
        }
        return .noAccount
    }

    func hasHeld() -> Bool { held }

    func release() {
        released = true
        resume?.resume()
        resume = nil
    }
}

private actor BootstrapMutableAccount {
    private var status: CKAccountStatus = .available
    private var name = "account-A"
    private var networkUnavailable = false
    private(set) var recordLookupCount = 0
    private var onHeldRecord: (@Sendable () -> Void)?
    private var heldRecord: (String, CheckedContinuation<String, Never>)?

    nonisolated var lookup: ShopperSessionProvider.AccountLookup {
        .init(status: { try await self.readStatus() }, recordName: { await self.readName() })
    }

    func setName(_ name: String) { self.name = name }
    func setStatus(_ status: CKAccountStatus, networkUnavailable: Bool) {
        self.status = status
        self.networkUnavailable = networkUnavailable
    }
    private func readStatus() throws -> CKAccountStatus {
        if networkUnavailable { throw CKError(.networkUnavailable) }
        return status
    }
    func holdNextRecord(_ started: @escaping @Sendable () -> Void) { onHeldRecord = started }
    func releaseRecord() {
        guard let record = heldRecord else { return }
        heldRecord = nil
        record.1.resume(returning: record.0)
    }
    private func readName() async -> String {
        recordLookupCount += 1
        guard let started = onHeldRecord else { return name }
        onHeldRecord = nil
        let capturedName = name
        return await withCheckedContinuation { continuation in
            heldRecord = (capturedName, continuation)
            started()
        }
    }
}
