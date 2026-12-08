import CloudKit
import Combine
import CoreData
import XCTest
@testable import Shopping

@MainActor
final class HomeAdoptionBootstrapTests: XCTestCase {
    private actor CopyDiscoveryGate {
        private var firstCopyDiscoveryHeld = false
        private var accessChanged = false
        private var released = false
        private var releaseContinuations: [CheckedContinuation<Void, Never>] = []

        func discover(_ service: HomeDiscoveryService, accessChange: Bool,
                      onHold: @Sendable () -> Void) async throws -> HomeDiscovery {
            // A simulated access change belongs to the source, including newer
            // history refreshes that supersede the requesting refresh.
            if accessChange { accessChanged = true }
            let snapshot = try await Task.detached(priority: .utility) { try service.discover() }.value
            guard snapshot.homes.count == 2 else { return snapshot }
            if accessChanged {
                let account = snapshot.homes.filter { $0.name == "Account home" }.map {
                    HomeCandidate(graph: $0.graph, name: $0.name, access: .restricted)
                }
                return HomeDiscovery(homes: account, hasIncompleteRoots: false)
            }
            guard !released else { return snapshot }
            if !firstCopyDiscoveryHeld {
                firstCopyDiscoveryHeld = true
                onHold()
            }
            await withCheckedContinuation { releaseContinuations.append($0) }
            return snapshot
        }

        func release() {
            released = true
            accessChanged = false
            for continuation in releaseContinuations { continuation.resume() }
            releaseContinuations.removeAll()
        }
    }

    private actor CopyProviderRefreshGate {
        private var armed = false
        private var continuation: CheckedContinuation<Void, Never>?

        func arm() { armed = true }

        func status(onHold: @Sendable () -> Void) async -> CKAccountStatus {
            guard armed else { return .available }
            armed = false
            onHold()
            await withCheckedContinuation { continuation = $0 }
            return .available
        }

        func release() {
            continuation?.resume()
            continuation = nil
        }
    }

    private actor AccountIdentity {
        var name = "account-A"
        func current() -> String { name }
        func change() { name = "account-B" }
        func set(_ name: String) { self.name = name }
    }

    private struct Fixture {
        let directory: URL
        let source: URL
        let destination: URL
        let defaults: UserDefaults
        let provider: ShopperSessionProvider
        let homeID: UUID
    }

    private func fixture() throws -> Fixture {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let source = directory.appendingPathComponent("Original.sqlite")
        let destination = directory.appendingPathComponent("ExistingAccount.sqlite")
        let local = try PersistenceController(storeURL: source)
        let home = try NeedService(persistence: local).createHousehold(name: "Original home")
        _ = try NeedService(persistence: local).createCategory(name: "Keep this category", householdID: home.householdID)
        for store in local.container.persistentStoreCoordinator.persistentStores {
            try local.container.persistentStoreCoordinator.remove(store)
        }
        let account = try PersistenceController(storeURL: destination)
        _ = try NeedService(persistence: account).createHousehold(name: "Account home")
        for store in account.container.persistentStoreCoordinator.persistentStores {
            try account.container.persistentStoreCoordinator.remove(store)
        }
        let suite = "HomeAdoptionBootstrap." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let provider = try ShopperSessionProvider(containerIdentifier: "iCloud.test.adoption-bootstrap",
            environment: "Development", cacheDirectory: directory.appendingPathComponent("Bindings"),
            lookup: .init(status: { .available }, recordName: { "account-A" }))
        addTeardownBlock {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: directory)
        }
        return Fixture(directory: directory, source: source, destination: destination,
            defaults: defaults, provider: provider, homeID: home.householdID)
    }

    private func bootstrap(_ fixture: Fixture, offline: Bool = false,
                           provider replacementProvider: ShopperSessionProvider? = nil,
                           accountStore: (@Sendable (ShopperSession) -> URL)? = nil,
                           invitations: HomeInvitationController? = nil,
                           discoverHomes: @escaping @Sendable (HomeDiscoveryService) async throws -> HomeDiscovery = { service in
                               try await Task.detached(priority: .utility) { try service.discover() }.value
                           }) -> PersistenceBootstrap {
        let destination = fixture.destination
        let bootstrap = PersistenceBootstrap(configuration: { .local(storeURL: fixture.source) }, defaults: fixture.defaults,
            invitations: invitations, autoJoinInvitations: false,
            makeAccountProvider: { _ in
                if offline { throw ShopperSessionError.temporarilyUnavailable }
                return replacementProvider ?? fixture.provider
            }, accountStoreDirectory: { fixture.directory },
            discoverHomes: discoverHomes,
            activateAccountStore: { source, session, _, importing in
                XCTAssertNil(source, "Keeping a local home must never copy or merge it into account data")
                XCTAssertFalse(importing)
                return .local(storeURL: accountStore?(session) ?? destination)
            })
        retireBeforeCleanup(bootstrap)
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

    private func waitForReady(_ bootstrap: PersistenceBootstrap) async throws -> PersistenceBootstrap.ReadyState {
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while true {
            if case .ready(let ready) = bootstrap.state { return ready }
            if case .failed(let error) = bootstrap.state { throw error }
            guard ContinuousClock.now < deadline else { throw CocoaError(.fileReadUnknown) }
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    func testFailedAccountVerificationLeavesMountedOriginalUsable() async throws {
        let fixture = try fixture()
        let bootstrap = bootstrap(fixture, offline: true)
        bootstrap.start()
        let original = try await waitForReady(bootstrap)
        bootstrap.presentationDidAppear(original.presentation.id)
        do {
            _ = try await bootstrap.prepareInvitationSetup()
            XCTFail("Offline identity must not approve adoption")
        } catch { XCTAssertEqual(error as? ShopperSessionError, .temporarilyUnavailable) }
        XCTAssertTrue(original.presentation.isActive)
        XCTAssertTrue(bootstrap.isPresentationMounted(original.presentation.id))
        XCTAssertEqual(original.persistence.container.persistentStoreCoordinator.persistentStores.count, 1)
        XCTAssertNotEqual(DeviceHomeModeStore(defaults: fixture.defaults).load(), .account)
        XCTAssertFalse(FileManager.default.fileExists(atPath: fixture.directory.appendingPathComponent("HomeAdoption.json").path))
        _ = try original.service.createCategory(name: "Still editable", householdID: fixture.homeID)
    }

    func testPreparedChoiceCannotRetireAReplacementPresentation() async throws {
        let fixture = try fixture()
        let bootstrap = bootstrap(fixture)
        bootstrap.start()
        _ = try await waitForReady(bootstrap)
        let choice = try await bootstrap.prepareInvitationSetup()
        XCTAssertEqual(choice.currentHomeName, "Original home")
        bootstrap.retry()
        await bootstrap.runLoadingTransition()
        let replacement = try await waitForReady(bootstrap)
        do {
            try await bootstrap.confirmInvitationSetup(choice, copyLocal: false)
            XCTFail("Old presentation must not authorize a new retirement")
        } catch { }
        XCTAssertTrue(replacement.presentation.isActive)
        XCTAssertNotEqual(DeviceHomeModeStore(defaults: fixture.defaults).load(), .account)
        XCTAssertFalse(FileManager.default.fileExists(atPath: fixture.directory.appendingPathComponent("HomeAdoption.json").path))
    }

    func testAccountChangeAfterPreparationCannotApproveOrRetireLocalHome() async throws {
        let fixture = try fixture()
        let identity = AccountIdentity()
        let provider = try ShopperSessionProvider(containerIdentifier: "iCloud.test.changed-adoption",
            environment: "Development", cacheDirectory: fixture.directory.appendingPathComponent("ChangingBinding"),
            lookup: .init(status: { .available }, recordName: { await identity.current() }))
        let bootstrap = PersistenceBootstrap(configuration: { .local(storeURL: fixture.source) },
            defaults: fixture.defaults, makeAccountProvider: { _ in provider },
            accountStoreDirectory: { fixture.directory })
        retireBeforeCleanup(bootstrap)
        bootstrap.start()
        let original = try await waitForReady(bootstrap)
        let choice = try await bootstrap.prepareInvitationSetup()
        await identity.change()
        await provider.refresh()
        do {
            try await bootstrap.confirmInvitationSetup(choice, copyLocal: false)
            XCTFail("Account B must not reuse account A’s adoption choice")
        } catch { XCTAssertEqual(error as? ShopperSessionError, .accountChanged) }
        XCTAssertTrue(original.presentation.isActive)
        XCTAssertNotEqual(DeviceHomeModeStore(defaults: fixture.defaults).load(), .account)
        XCTAssertFalse(FileManager.default.fileExists(atPath: fixture.directory.appendingPathComponent("HomeAdoption.json").path))
    }

    func testKeepLocalRetainsNamedOriginalAndRestoresItOfflineAfterRelaunch() async throws {
        let fixture = try fixture()
        let bootstrap = bootstrap(fixture)
        bootstrap.start()
        let original = try await waitForReady(bootstrap)
        let choice = try await bootstrap.prepareInvitationSetup()
        try await bootstrap.confirmInvitationSetup(choice, copyLocal: false)
        XCTAssertFalse(original.presentation.isActive)
        XCTAssertEqual(original.persistence.container.persistentStoreCoordinator.persistentStores.count, 1)
        await bootstrap.runLoadingTransition()
        let account = try await waitForReady(bootstrap)
        XCTAssertEqual(bootstrap.retainedLocalHomeName, "Original home")
        XCTAssertNotEqual(account.householdID, fixture.homeID)
        XCTAssertEqual(bootstrap.currentHomeName, "Account home")
        XCTAssertTrue(original.persistence.container.persistentStoreCoordinator.persistentStores.isEmpty)
        try await bootstrap.openRetainedLocalHome()
        await bootstrap.runLoadingTransition()
        let retained = try await waitForReady(bootstrap)
        XCTAssertEqual(retained.householdID, fixture.homeID)
        XCTAssertTrue(bootstrap.isShowingRetainedLocalHome)
        XCTAssertNil(retained.personalCart)
        XCTAssertNil(retained.homeScope)
        _ = try retained.service.createCategory(name: "Offline addition", householdID: fixture.homeID)
        // Retire all handles before a new bootstrap opens the same SQLite source.
        bootstrap.retireAndFail(ShopperSessionError.temporarilyUnavailable)
        await bootstrap.runLoadingTransition()
        let relaunched = self.bootstrap(fixture, offline: true)
        relaunched.start()
        let restored = try await waitForReady(relaunched)
        XCTAssertEqual(restored.householdID, fixture.homeID)
        XCTAssertEqual(relaunched.currentHomeName, "Original home")
        XCTAssertEqual(relaunched.retainedLocalHomeName, "Original home")
        XCTAssertTrue(relaunched.isShowingRetainedLocalHome)
        XCTAssertNil(restored.personalCart)
        do {
            try await relaunched.connectBackToAccount()
            XCTFail("Offline account setup must leave the local home open")
        } catch { XCTAssertEqual(error as? ShopperSessionError, .temporarilyUnavailable) }
        XCTAssertTrue(restored.presentation.isActive)
        XCTAssertEqual(restored.persistence.container.persistentStoreCoordinator.persistentStores.count, 1)
    }

    /// Rewrites the saved mode as a pre-SHOPPING-307 build left it: only the two
    /// legacy Bools, with no single-mode key.
    private func seedPreMigrationDefaults(_ defaults: UserDefaults, account: Bool, retained: Bool) {
        defaults.removeObject(forKey: DeviceHomeModeStore.key)
        defaults.set(account, forKey: DeviceHomeModeStore.legacyAccountKey)
        defaults.set(retained, forKey: DeviceHomeModeStore.legacyRetainedLocalKey)
    }

    /// Keeps the original local home, then retires that bootstrap, so the
    /// journals and device-local record exist exactly as on a real device.
    private func keepLocalAndRetire(_ fixture: Fixture, openRetained: Bool) async throws {
        let bootstrap = bootstrap(fixture)
        bootstrap.start()
        _ = try await waitForReady(bootstrap)
        let choice = try await bootstrap.prepareInvitationSetup()
        try await bootstrap.confirmInvitationSetup(choice, copyLocal: false)
        await bootstrap.runLoadingTransition()
        _ = try await waitForReady(bootstrap)
        if openRetained {
            try await bootstrap.openRetainedLocalHome()
            await bootstrap.runLoadingTransition()
            _ = try await waitForReady(bootstrap)
            XCTAssertTrue(bootstrap.isShowingRetainedLocalHome)
        }
        bootstrap.retireAndFail(ShopperSessionError.temporarilyUnavailable)
        await bootstrap.runLoadingTransition()
    }

    func testSignedOutAccountLaunchOffersKeptDeviceHomeAndRelaunchesIntoIt() async throws {
        let fixture = try fixture()
        try await keepLocalAndRetire(fixture, openRetained: false)
        XCTAssertEqual(DeviceHomeModeStore(defaults: fixture.defaults).load(), .account)
        let signedOut = try ShopperSessionProvider(containerIdentifier: "iCloud.test.adoption-bootstrap",
            environment: "Development", cacheDirectory: fixture.directory.appendingPathComponent("Bindings"),
            lookup: .init(status: { .noAccount }, recordName: { "account-A" }))

        let relaunched = bootstrap(fixture, provider: signedOut)
        relaunched.restoreSavedHomeMode()
        relaunched.start()
        await relaunched.runLoadingTransition()
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while case .loading = relaunched.state, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        guard case .failed(let failure) = relaunched.state else { return XCTFail("A signed-out account must not open") }
        XCTAssertEqual(failure as? ShopperSessionError, .noAccount)
        XCTAssertEqual(PersistenceRecoveryPresentation(failure).title, "iCloud account unavailable")
        let offered = await relaunched.deviceLocalHomeNameAfterAccountFailure()
        XCTAssertEqual(offered, "Original home")

        relaunched.openDeviceLocalHomeAfterAccountFailure()
        await relaunched.runLoadingTransition()
        let opened = try await waitForReady(relaunched)
        XCTAssertEqual(opened.householdID, fixture.homeID)
        XCTAssertTrue(relaunched.isShowingRetainedLocalHome)
        XCTAssertNil(opened.personalCart)
        XCTAssertEqual(DeviceHomeModeStore(defaults: fixture.defaults).load(), .retainedLocal)

        relaunched.retireAndFail(ShopperSessionError.temporarilyUnavailable)
        await relaunched.runLoadingTransition()
        let again = bootstrap(fixture, provider: signedOut)
        again.restoreSavedHomeMode()
        again.start()
        let restored = try await waitForReady(again)
        XCTAssertEqual(restored.householdID, fixture.homeID, "A relaunch without an account opens the kept home")
        XCTAssertTrue(again.isShowingRetainedLocalHome)
    }

    func testPreMigrationRetainedRouteFlagRelaunchesIntoRetainedHome() async throws {
        let fixture = try fixture()
        try await keepLocalAndRetire(fixture, openRetained: true)
        seedPreMigrationDefaults(fixture.defaults, account: false, retained: true)

        let relaunched = bootstrap(fixture, offline: true)
        relaunched.restoreSavedHomeMode()
        relaunched.start()
        let restored = try await waitForReady(relaunched)
        XCTAssertTrue(relaunched.isShowingRetainedLocalHome)
        XCTAssertEqual(restored.householdID, fixture.homeID)
        XCTAssertNil(restored.personalCart)
        XCTAssertEqual(fixture.defaults.string(forKey: DeviceHomeModeStore.key), "retainedLocal")
        XCTAssertFalse(fixture.defaults.bool(forKey: DeviceHomeModeStore.legacyAccountKey))
        XCTAssertTrue(fixture.defaults.bool(forKey: DeviceHomeModeStore.legacyRetainedLocalKey),
            "The legacy projection still opens the retained home after a downgrade")
    }

    func testPreMigrationAccountFlagRelaunchesIntoAccountEvenWithStaleRetainedFlag() async throws {
        let fixture = try fixture()
        try await keepLocalAndRetire(fixture, openRetained: false)
        // Older builds could leave both set; account mode won at launch.
        seedPreMigrationDefaults(fixture.defaults, account: true, retained: true)

        let relaunched = bootstrap(fixture)
        relaunched.restoreSavedHomeMode()
        relaunched.start()
        // Account mode opens its store through the loading transition.
        await relaunched.runLoadingTransition()
        let account = try await waitForReady(relaunched)
        XCTAssertFalse(relaunched.homeEntry.isLocalStore)
        XCTAssertFalse(relaunched.requiresHomeAccountSetup, "The account store is mounted")
        XCTAssertFalse(relaunched.isShowingRetainedLocalHome)
        XCTAssertNotEqual(account.householdID, fixture.homeID)
        XCTAssertEqual(relaunched.retainedLocalHomeName, "Original home")
        XCTAssertEqual(fixture.defaults.string(forKey: DeviceHomeModeStore.key), "account")
        XCTAssertTrue(fixture.defaults.bool(forKey: DeviceHomeModeStore.legacyAccountKey))
        XCTAssertFalse(fixture.defaults.bool(forKey: DeviceHomeModeStore.legacyRetainedLocalKey),
            "Migration clears the stale retained flag instead of preserving both")
    }

    func testRetainedDeviceHomeStaysReachableAcrossAccountChangeWithoutCopyingToNewAccount() async throws {
        let fixture = try fixture()
        let identity = AccountIdentity()
        let provider = try ShopperSessionProvider(containerIdentifier: "iCloud.test.adoption-bootstrap",
            environment: "Development", cacheDirectory: fixture.directory.appendingPathComponent("SwitchingBindings"),
            lookup: .init(status: { .available }, recordName: { await identity.current() }),
            notifications: NotificationCenter())
        let expectedA = try ShopperSession.authenticated(containerIdentifier: "iCloud.test.adoption-bootstrap",
            environment: "Development", accountRecordName: "account-A")
        let firstAccountURL = fixture.destination
        let otherAccountURL = fixture.directory.appendingPathComponent("OtherAccount.sqlite")
        let otherAccount = try PersistenceController(storeURL: otherAccountURL)
        let otherHome = try NeedService(persistence: otherAccount).createHousehold(name: "Other account home")
        for store in otherAccount.container.persistentStoreCoordinator.persistentStores {
            try otherAccount.container.persistentStoreCoordinator.remove(store)
        }
        let bootstrap = PersistenceBootstrap(configuration: { .local(storeURL: fixture.source) },
            defaults: fixture.defaults, makeAccountProvider: { _ in provider },
            accountStoreDirectory: { fixture.directory },
            activateAccountStore: { source, session, _, importing in
                XCTAssertNil(source)
                XCTAssertFalse(importing)
                return .local(storeURL: session == expectedA
                    ? firstAccountURL : otherAccountURL)
            })
        retireBeforeCleanup(bootstrap)
        bootstrap.start()
        _ = try await waitForReady(bootstrap)
        let choice = try await bootstrap.prepareInvitationSetup()
        try await bootstrap.confirmInvitationSetup(choice, copyLocal: false)
        await bootstrap.runLoadingTransition()
        let firstAccount = try await waitForReady(bootstrap)
        let sessionA = try provider.currentSession()
        XCTAssertEqual(bootstrap.retainedLocalHomeName, "Original home")
        await identity.change()
        await provider.refresh()
        let retirementDeadline = ContinuousClock.now.advanced(by: .seconds(5))
        while firstAccount.presentation.isActive, ContinuousClock.now < retirementDeadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertFalse(firstAccount.presentation.isActive)
        await bootstrap.runLoadingTransition()
        let secondAccount = try await waitForReady(bootstrap)
        let sessionB = try provider.currentSession()
        XCTAssertNotEqual(sessionA, sessionB)
        XCTAssertEqual(secondAccount.householdID, otherHome.householdID)
        XCTAssertEqual(bootstrap.currentHomeName, "Other account home")
        XCTAssertEqual(bootstrap.homeEntry.retainedLocalHomeName, "Original home")
        XCTAssertEqual(bootstrap.homeEntry.homes.count, 1)
        // Simulate an approved A copy interrupted before opening its target.
        // Stage it after A's startup recovery has settled so only B's reload
        // can observe the durable command.
        let retainedRecord = try XCTUnwrap(HomeAdoptionJournal(baseDirectory: fixture.directory).retainedLocalRecord())
        let detachedSource = try PersistenceController(storeURL: fixture.source)
        let proposed = try RetainedHomeConversionService(persistence: detachedSource)
            .capture(record: retainedRecord, session: sessionA)
        for store in detachedSource.container.persistentStoreCoordinator.persistentStores {
            try detachedSource.container.persistentStoreCoordinator.remove(store)
        }
        let journalA = RetainedHomeConversionJournal(baseDirectory: fixture.directory, session: sessionA)
        let pendingA = try journalA.begin(proposed)

        try await bootstrap.openRetainedLocalHome()
        await bootstrap.runLoadingTransition()
        let local = try await waitForReady(bootstrap)
        XCTAssertEqual(local.householdID, fixture.homeID)
        XCTAssertEqual(bootstrap.homeEntry.retainedLocalCopyState, .unavailable)
        let categories = try local.persistence.container.viewContext.fetch(Category.fetchRequest())
        XCTAssertTrue(categories.contains { $0.name == "Keep this category" })
        do {
            try await bootstrap.useICloudForRetainedLocalHome()
            XCTFail("Account B must not reuse account A’s explicit copy approval")
        } catch { XCTAssertEqual(error as? ShopperSessionError, .accountChanged) }
        XCTAssertEqual(try journalA.read(session: sessionA)?.id, pendingA.id)
        XCTAssertFalse(try XCTUnwrap(journalA.read(session: sessionA)).copied)
        XCTAssertNil(try RetainedHomeConversionJournal(baseDirectory: fixture.directory, session: sessionB)
            .read(session: sessionB))

        try await bootstrap.connectBackToAccount()
        await bootstrap.runLoadingTransition()
        let returned = try await waitForReady(bootstrap)
        XCTAssertEqual(returned.householdID, otherHome.householdID)
        XCTAssertEqual(bootstrap.currentHomeName, "Other account home")
        XCTAssertEqual(bootstrap.retainedLocalHomeName, "Original home")
        XCTAssertEqual(bootstrap.homeEntry.homes.count, 1)
        XCTAssertFalse(try XCTUnwrap(journalA.read(session: sessionA)).copied)
    }

    func testCopyFailingAfterSwitchIsExplainedAcrossStoreSwitches() async throws {
        let fixture = try fixture()
        let bootstrap = bootstrap(fixture)
        bootstrap.start()
        _ = try await waitForReady(bootstrap)
        let choice = try await bootstrap.prepareInvitationSetup()
        try await bootstrap.confirmInvitationSetup(choice, copyLocal: false)
        await bootstrap.runLoadingTransition()
        _ = try await waitForReady(bootstrap)
        try await bootstrap.openRetainedLocalHome()
        await bootstrap.runLoadingTransition()
        _ = try await waitForReady(bootstrap)

        try await bootstrap.homeEntryCommands.useICloudForRetainedLocalHome()
        XCTAssertNil(bootstrap.retainedCopyFailure)
        // Occupy the journalled copy's home identity in the account store so
        // applying it fails after the switch.
        let session = try fixture.provider.currentSession()
        let pending = try XCTUnwrap(RetainedHomeConversionJournal(baseDirectory: fixture.directory, session: session)
            .read(session: session))
        let blocker = try PersistenceController(storeURL: fixture.destination)
        let created = try NeedService(persistence: blocker).createHousehold(name: "Blocker")
        var occupied: Result<Void, Error>!
        blocker.writer.performAndWait {
            occupied = Result {
                let request = Household.fetchRequest()
                request.predicate = NSPredicate(format: "id == %@", created.householdID as CVarArg)
                try XCTUnwrap(blocker.writer.fetch(request).first).id = pending.graph.householdID
                try blocker.writer.save()
            }
        }
        try occupied.get()
        blocker.writer.performAndWait { blocker.writer.reset() }
        for store in blocker.container.persistentStoreCoordinator.persistentStores {
            try blocker.container.persistentStoreCoordinator.remove(store)
        }

        await bootstrap.runLoadingTransition()
        _ = try await waitForReady(bootstrap)
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while bootstrap.retainedCopyFailure == nil, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        let failure = try XCTUnwrap(bootstrap.retainedCopyFailure)
        XCTAssertTrue(failure.hasPrefix("The copy to iCloud didn’t finish: "), failure)
        XCTAssertTrue(failure.hasSuffix(" Tap Use iCloud on this home to try again."), failure)
        XCTAssertEqual(bootstrap.homeEntry.retainedLocalCopyState, .available)

        try await bootstrap.openRetainedLocalHome()
        await bootstrap.runLoadingTransition()
        _ = try await waitForReady(bootstrap)
        XCTAssertTrue(bootstrap.isShowingRetainedLocalHome)
        XCTAssertEqual(bootstrap.retainedCopyFailure, failure, "Switching stores must not hide the failure")
        XCTAssertFalse(try XCTUnwrap(RetainedHomeConversionJournal(baseDirectory: fixture.directory, session: session)
            .read(session: session, id: pending.id)).copied, "The copy stays journalled")

        // The message belongs to that kept home: deleting it, then keeping a new
        // home on this iPhone, never shows it under the new home (SHOPPING-484).
        let actions = try XCTUnwrap(bootstrap.localHomeDeletionActions())
        let deleted = try await actions.confirm(try await actions.prepare())
        XCTAssertTrue(deleted.completed)
        XCTAssertNil(bootstrap.retainedCopyFailure, "Deleting the kept home removes its copy failure")
        try await bootstrap.createFirstHome()
        _ = try await waitForReady(bootstrap)
        try await bootstrap.connectForJoiningKeepingLocalHome()
        await bootstrap.runLoadingTransition()
        _ = try await waitForReady(bootstrap)
        XCTAssertEqual(bootstrap.homeEntry.retainedLocalHomeName, "My Home")
        XCTAssertNil(bootstrap.retainedCopyFailure, "A new kept home was never copied")
    }

    func testExplicitRetainedCopyCreatesOwnedAccountHomeAndKeepsOriginal() async throws {
        let fixture = try fixture()
        let bootstrap = bootstrap(fixture)
        bootstrap.start()
        _ = try await waitForReady(bootstrap)
        let choice = try await bootstrap.prepareInvitationSetup()
        try await bootstrap.confirmInvitationSetup(choice, copyLocal: false)
        await bootstrap.runLoadingTransition()
        let account = try await waitForReady(bootstrap)
        XCTAssertEqual(account.householdID == fixture.homeID, false)
        try await bootstrap.openRetainedLocalHome()
        await bootstrap.runLoadingTransition()
        let retained = try await waitForReady(bootstrap)
        XCTAssertEqual(retained.householdID, fixture.homeID)
        XCTAssertEqual(bootstrap.homeEntry.retainedLocalCopyState, .available)

        try await bootstrap.homeEntryCommands.useICloudForRetainedLocalHome()
        XCTAssertEqual(bootstrap.homeEntry.retainedLocalCopyState, .copying)
        await bootstrap.runLoadingTransition()
        _ = try await waitForReady(bootstrap)
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while bootstrap.homeEntry.retainedLocalCopyState != .copied, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(bootstrap.homeEntry.retainedLocalCopyState, .copied,
            bootstrap.homeSetupError?.localizedDescription ?? "Copy did not complete")
        while !bootstrap.homeEntry.homes.contains(where: { $0.name == "Original home" && $0.isSelected }),
              ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        let homes = bootstrap.homeEntry.homes
        XCTAssertEqual(homes.count, 2)
        let copied = try XCTUnwrap(homes.first { $0.name == "Original home" })
        XCTAssertNotEqual(copied.id.householdID, fixture.homeID)
        XCTAssertEqual(copied.access, .owner)
        XCTAssertEqual(bootstrap.homeEntry.currentHomeName, "Original home")
        XCTAssertTrue(copied.isSelected)
        XCTAssertEqual(bootstrap.homeEntry.retainedLocalHomeName, "Original home")

        try await bootstrap.openRetainedLocalHome()
        await bootstrap.runLoadingTransition()
        let original = try await waitForReady(bootstrap)
        XCTAssertEqual(original.householdID, fixture.homeID)
        XCTAssertEqual(bootstrap.homeEntry.retainedLocalCopyState, .copied)
        let categories = try original.persistence.container.viewContext.fetch(Category.fetchRequest())
        XCTAssertTrue(categories.contains { $0.name == "Keep this category" })
    }

    private func waitForRetainedConversionCompletion(_ bootstrap: PersistenceBootstrap) async {
        let completed = expectation(description: "Retained copy consumer completed")
        let waiter = Task {
            await bootstrap.awaitRetainedConversionCompletion()
            completed.fulfill()
        }
        await fulfillment(of: [completed], timeout: 5)
        waiter.cancel()
    }

    private func waitForCopiedHomeRoster(_ bootstrap: PersistenceBootstrap) async throws {
        // Copy completion drains its consumer chain. A newer startup or history
        // discovery may still own publication of the account and copied homes.
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while bootstrap.homeEntry.homes.count != 2, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    private func waitForCopyPreparation(_ copy: Task<Void, Error>) async -> Result<Void, Error>? {
        let completed = expectation(description: "Copy preparation completed")
        var outcome: Result<Void, Error>?
        let waiter = Task {
            outcome = await copy.result
            completed.fulfill()
        }
        await fulfillment(of: [completed], timeout: 5)
        waiter.cancel()
        return outcome
    }

    func testRetainedCopyOpensAfterSameAccountAccessRefreshAndLateDiscovery() async throws {
        let fixture = try fixture()
        let gate = CopyDiscoveryGate()
        let held = expectation(description: "Copied graph discovery held after durable write")
        let bootstrap = bootstrap(fixture, discoverHomes: { service in
            try await gate.discover(service, accessChange: CopyDiscoveryRequest.accessChange,
                onHold: { held.fulfill() })
        })
        addTeardownBlock {
            await gate.release()
            await self.waitForRetainedConversionCompletion(bootstrap)
        }
        bootstrap.start()
        _ = try await waitForReady(bootstrap)
        let choice = try await bootstrap.prepareInvitationSetup()
        try await bootstrap.confirmInvitationSetup(choice, copyLocal: false)
        await bootstrap.runLoadingTransition()
        _ = try await waitForReady(bootstrap)
        try await bootstrap.openRetainedLocalHome()
        await bootstrap.runLoadingTransition()
        _ = try await waitForReady(bootstrap)
        try await bootstrap.useICloudForRetainedLocalHome()
        await bootstrap.runLoadingTransition()
        _ = try await waitForReady(bootstrap)
        await fulfillment(of: [held], timeout: 5)

        let choiceRevision = bootstrap.homeCoordinator.choiceRevision
        let writeGeneration = bootstrap.homeCoordinator.generation
        try await CopyDiscoveryRequest.$accessChange.withValue(true) {
            try await bootstrap.refreshHomes()
        }
        // The requested read may be superseded by an automatic history refresh.
        // Wait for the changed source access to be published by the current read.
        let accessDeadline = ContinuousClock.now.advanced(by: .seconds(5))
        while bootstrap.homeCoordinator.generation == writeGeneration,
              ContinuousClock.now < accessDeadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertNotEqual(bootstrap.homeCoordinator.generation, writeGeneration)
        XCTAssertEqual(bootstrap.homeCoordinator.homes.first { $0.name == "Account home" }?.access, .restricted)
        XCTAssertEqual(bootstrap.homeCoordinator.choiceRevision, choiceRevision)
        XCTAssertEqual(bootstrap.homeEntry.currentHomeName, "Account home")

        await gate.release()
        try await bootstrap.refreshHomes()
        await self.waitForRetainedConversionCompletion(bootstrap)
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while !bootstrap.homeEntry.homes.contains(where: { $0.name == "Original home" && $0.isSelected }),
              ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(bootstrap.homeEntry.currentHomeName, "Original home")
        XCTAssertEqual(bootstrap.homeEntry.homes.count, 2)
        let copied = try XCTUnwrap(bootstrap.homeEntry.homes.first { $0.name == "Original home" })
        XCTAssertNotEqual(copied.id.householdID, fixture.homeID)
        XCTAssertTrue(copied.isSelected)
        XCTAssertEqual(bootstrap.homeEntry.retainedLocalHomeName, "Original home")
    }

    func testReaffirmingCurrentHomeDuringHeldCopyPreventsLateAutomaticOpen() async throws {
        let fixture = try fixture()
        let gate = CopyDiscoveryGate()
        let held = expectation(description: "Copied graph discovery held after durable write")
        let bootstrap = bootstrap(fixture, discoverHomes: { service in
            try await gate.discover(service, accessChange: CopyDiscoveryRequest.accessChange,
                onHold: { held.fulfill() })
        })
        addTeardownBlock {
            await gate.release()
            await self.waitForRetainedConversionCompletion(bootstrap)
        }
        bootstrap.start()
        _ = try await waitForReady(bootstrap)
        let choice = try await bootstrap.prepareInvitationSetup()
        try await bootstrap.confirmInvitationSetup(choice, copyLocal: false)
        await bootstrap.runLoadingTransition()
        _ = try await waitForReady(bootstrap)
        try await bootstrap.openRetainedLocalHome()
        await bootstrap.runLoadingTransition()
        _ = try await waitForReady(bootstrap)
        try await bootstrap.useICloudForRetainedLocalHome()
        await bootstrap.runLoadingTransition()
        _ = try await waitForReady(bootstrap)
        await fulfillment(of: [held], timeout: 5)

        let account = try XCTUnwrap(bootstrap.homeEntry.homes.first { $0.name == "Account home" })
        let choiceRevision = bootstrap.homeCoordinator.choiceRevision
        try await bootstrap.selectHome(account.id)
        XCTAssertNotEqual(bootstrap.homeCoordinator.choiceRevision, choiceRevision)
        await gate.release()
        try await bootstrap.refreshHomes()
        await self.waitForRetainedConversionCompletion(bootstrap)
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while (bootstrap.homeEntry.homes.count != 2 || bootstrap.retainedLocalCopyState != .copied),
              ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(bootstrap.homeEntry.homes.count, 2)
        XCTAssertEqual(bootstrap.retainedLocalCopyState, .copied)
        XCTAssertEqual(bootstrap.homeEntry.currentHomeName, "Account home")
        XCTAssertTrue(bootstrap.homeEntry.homes.first { $0.id == account.id }?.isSelected == true)
        XCTAssertFalse(bootstrap.homeEntry.homes.first { $0.name == "Original home" }?.isSelected == true)
    }

    func testAcceptedInvitationDuringHeldCopyKeepsNewerNavigationIntent() async throws {
        let fixture = try fixture()
        let inbox = try HomeInvitationInbox(url: fixture.directory.appendingPathComponent("CopyIngress.json"),
            containerIdentifier: "iCloud.test.adoption-bootstrap", environment: "Development")
        let invitations = HomeInvitationController(inbox: inbox)
        await invitations.prepare()
        let gate = CopyDiscoveryGate()
        let held = expectation(description: "Copied graph discovery held before invitation ingress")
        let bootstrap = bootstrap(fixture, invitations: invitations, discoverHomes: { service in
            try await gate.discover(service, accessChange: CopyDiscoveryRequest.accessChange,
                onHold: { held.fulfill() })
        })
        addTeardownBlock {
            await gate.release()
            await self.waitForRetainedConversionCompletion(bootstrap)
        }
        bootstrap.start()
        _ = try await waitForReady(bootstrap)
        let choice = try await bootstrap.prepareInvitationSetup()
        try await bootstrap.confirmInvitationSetup(choice, copyLocal: false)
        await bootstrap.runLoadingTransition()
        _ = try await waitForReady(bootstrap)
        try await bootstrap.openRetainedLocalHome()
        await bootstrap.runLoadingTransition()
        _ = try await waitForReady(bootstrap)
        try await bootstrap.useICloudForRetainedLocalHome()
        await bootstrap.runLoadingTransition()
        _ = try await waitForReady(bootstrap)
        await fulfillment(of: [held], timeout: 5)

        let entry = try await invitations.enqueue(identity: HomeInvitationIdentity(
            containerIdentifier: "iCloud.test.adoption-bootstrap", environment: "Development",
            share: HomeShareIdentity(recordName: "new-invitation", zoneName: "new-zone", zoneOwnerName: "owner")),
            metadataArchive: Data([1]))
        XCTAssertEqual(bootstrap.homeEntry.invitations.first?.id, entry.id)
        await gate.release()
        try await bootstrap.refreshHomes()
        await self.waitForRetainedConversionCompletion(bootstrap)
        try await waitForCopiedHomeRoster(bootstrap)
        XCTAssertEqual(bootstrap.homeEntry.homes.count, 2)
        XCTAssertEqual(bootstrap.retainedLocalCopyState, .copied)
        XCTAssertEqual(bootstrap.homeEntry.currentHomeName, "Account home")
        XCTAssertFalse(bootstrap.homeEntry.homes.first { $0.name == "Original home" }?.isSelected == true)
        XCTAssertTrue(bootstrap.invitations?.allEntries.contains { $0.id == entry.id && $0.openRequested } == true)
    }

    func testAcceptedInvitationDuringCopyAccountLookupCannotBeOverwrittenByLateCopyIntent() async throws {
        let fixture = try fixture()
        let held = expectation(description: "Copy account verification held before conversion journal")
        let gate = CopyProviderRefreshGate()
        let provider = try ShopperSessionProvider(containerIdentifier: "iCloud.test.adoption-bootstrap",
            environment: "Development", cacheDirectory: fixture.directory.appendingPathComponent("HeldCopyBinding"),
            lookup: .init(status: { await gate.status(onHold: { held.fulfill() }) },
                recordName: { "account-A" }), notifications: NotificationCenter())
        let inbox = try HomeInvitationInbox(url: fixture.directory.appendingPathComponent("CopyLookupIngress.json"),
            containerIdentifier: "iCloud.test.adoption-bootstrap", environment: "Development")
        let invitations = HomeInvitationController(inbox: inbox)
        await invitations.prepare()
        let bootstrap = bootstrap(fixture, provider: provider, invitations: invitations)
        bootstrap.start()
        _ = try await waitForReady(bootstrap)
        let choice = try await bootstrap.prepareInvitationSetup()
        try await bootstrap.confirmInvitationSetup(choice, copyLocal: false)
        await bootstrap.runLoadingTransition()
        _ = try await waitForReady(bootstrap)
        try await bootstrap.openRetainedLocalHome()
        await bootstrap.runLoadingTransition()
        _ = try await waitForReady(bootstrap)

        await gate.arm()
        let copy = Task { try await bootstrap.useICloudForRetainedLocalHome() }
        addTeardownBlock {
            await gate.release()
            _ = await self.waitForCopyPreparation(copy)
            await self.waitForRetainedConversionCompletion(bootstrap)
        }
        await fulfillment(of: [held], timeout: 5)
        let entry = try await invitations.enqueue(identity: HomeInvitationIdentity(
            containerIdentifier: "iCloud.test.adoption-bootstrap", environment: "Development",
            share: HomeShareIdentity(recordName: "newer-accepted-share", zoneName: "zone", zoneOwnerName: "owner")),
            metadataArchive: Data([1]))
        await gate.release()
        let prepared = await self.waitForCopyPreparation(copy)
        try XCTUnwrap(prepared).get()
        await bootstrap.runLoadingTransition()
        _ = try await waitForReady(bootstrap)
        await self.waitForRetainedConversionCompletion(bootstrap)
        try await waitForCopiedHomeRoster(bootstrap)
        XCTAssertEqual(bootstrap.retainedLocalCopyState, .copied)
        XCTAssertEqual(bootstrap.homeEntry.homes.count, 2)
        XCTAssertEqual(bootstrap.homeEntry.currentHomeName, "Account home")
        XCTAssertFalse(bootstrap.homeEntry.homes.first { $0.name == "Original home" }?.isSelected == true)
        XCTAssertTrue(invitations.allEntries.contains { $0.id == entry.id && $0.openRequested })
    }

    func testSameAccountChangeNotificationDuringCopyLookupKeepsCopyApproval() async throws {
        let fixture = try fixture()
        let held = expectation(description: "Copy account lookup held before invalidation")
        let gate = CopyProviderRefreshGate()
        let center = NotificationCenter()
        let provider = try ShopperSessionProvider(containerIdentifier: "iCloud.test.adoption-bootstrap",
            environment: "Development", cacheDirectory: fixture.directory.appendingPathComponent("InvalidatedCopyBinding"),
            lookup: .init(status: { await gate.status(onHold: { held.fulfill() }) },
                recordName: { "account-A" }), notifications: center)
        let sessionA = try ShopperSession.authenticated(containerIdentifier: "iCloud.test.adoption-bootstrap",
            environment: "Development", accountRecordName: "account-A")
        let bootstrap = bootstrap(fixture, provider: provider)
        bootstrap.start()
        _ = try await waitForReady(bootstrap)
        let choice = try await bootstrap.prepareInvitationSetup()
        try await bootstrap.confirmInvitationSetup(choice, copyLocal: false)
        await bootstrap.runLoadingTransition()
        _ = try await waitForReady(bootstrap)
        try await bootstrap.openRetainedLocalHome()
        await bootstrap.runLoadingTransition()
        _ = try await waitForReady(bootstrap)

        await gate.arm()
        let copy = Task { try await bootstrap.useICloudForRetainedLocalHome() }
        addTeardownBlock {
            await gate.release()
            _ = await self.waitForCopyPreparation(copy)
            await self.waitForRetainedConversionCompletion(bootstrap)
        }
        await fulfillment(of: [held], timeout: 5)
        XCTAssertTrue(bootstrap.hasPendingLocalCopyPreparation)
        // A change notification is only a prompt to re-check; the same account keeps its approval.
        let reverified = expectation(description: "Re-check verifies the same account")
        let observer = provider.observeSessionChanges { state, _ in
            if state == .ready(sessionA) { reverified.fulfill() }
        }
        center.post(name: .CKAccountChanged, object: nil)
        await fulfillment(of: [reverified], timeout: 5)
        provider.removeSessionObserver(observer)
        XCTAssertTrue(bootstrap.hasPendingLocalCopyPreparation,
            "Re-verifying the same account must not retire the in-flight copy approval")

        await gate.release()
        let prepared = await self.waitForCopyPreparation(copy)
        try XCTUnwrap(prepared).get()
        await bootstrap.runLoadingTransition()
        _ = try await waitForReady(bootstrap)
        await self.waitForRetainedConversionCompletion(bootstrap)
        try await waitForCopiedHomeRoster(bootstrap)
        XCTAssertEqual(bootstrap.retainedLocalCopyState, .copied)
        XCTAssertEqual(bootstrap.homeEntry.homes.count, 2)
        try await waitForState("copied home to open") {
            bootstrap.homeEntry.homes.contains { $0.name == "Original home" && $0.isSelected }
        }
        XCTAssertEqual(bootstrap.homeEntry.currentHomeName, "Original home")
    }

    func testInterruptedCopyAfterAccountChangeCompletesWithoutRearmingOldSelection() async throws {
        let fixture = try fixture()
        let identity = AccountIdentity()
        let center = NotificationCenter()
        let provider = try ShopperSessionProvider(containerIdentifier: "iCloud.test.adoption-bootstrap",
            environment: "Development", cacheDirectory: fixture.directory.appendingPathComponent("ChangingBindings"),
            lookup: .init(status: { .available }, recordName: { await identity.current() }), notifications: center)
        let accountA = try ShopperSession.authenticated(containerIdentifier: "iCloud.test.adoption-bootstrap",
            environment: "Development", accountRecordName: "account-A")
        let accountAURL = fixture.destination
        let accountBURL = fixture.directory.appendingPathComponent("AccountB.sqlite")
        let bootstrap = bootstrap(fixture, provider: provider,
            accountStore: { $0 == accountA ? accountAURL : accountBURL })
        bootstrap.start()
        _ = try await waitForReady(bootstrap)
        let choice = try await bootstrap.prepareInvitationSetup()
        try await bootstrap.confirmInvitationSetup(choice, copyLocal: false)
        await bootstrap.runLoadingTransition()
        let originalAccount = try await waitForReady(bootstrap)
        let originalScope = try XCTUnwrap(originalAccount.homeScope)
        try await bootstrap.openRetainedLocalHome()
        await bootstrap.runLoadingTransition()
        let retained = try await waitForReady(bootstrap)
        XCTAssertEqual(retained.householdID, fixture.homeID)

        try await bootstrap.homeEntryCommands.useICloudForRetainedLocalHome()
        await identity.change()
        center.post(name: .CKAccountChanged, object: nil)
        await bootstrap.runLoadingTransition()
        try await waitForState("bootstrap failure") {
            if case .failed = bootstrap.state { return true }
            return false
        }
        bootstrap.retry()
        await bootstrap.runLoadingTransition()
        let otherAccount = try await waitForReady(bootstrap)
        XCTAssertNil(otherAccount.homeScope,
            "The account-B store must not receive account-A's pending copy")

        await identity.set("account-A")
        let beforeReturn = otherAccount
        center.post(name: .CKAccountChanged, object: nil)
        try await waitForState("presentation retirement by a pending transition") {
            guard !beforeReturn.presentation.isActive, case .loading = bootstrap.state else { return false }
            return true
        }
        await bootstrap.runLoadingTransition()
        _ = try await waitForReady(bootstrap)
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while bootstrap.homeEntry.retainedLocalCopyState != .copied
            || bootstrap.homeEntry.homes.count != 2, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(bootstrap.homeEntry.retainedLocalCopyState, .copied)
        XCTAssertEqual(bootstrap.homeEntry.homes.count, 2)
        XCTAssertEqual(bootstrap.homeCoordinator.activeScope, originalScope,
            "The copy history can recover, but an old account's navigation intent cannot")
        XCTAssertFalse(bootstrap.homeEntry.homes.first { $0.name == "Original home" }?.isSelected == true)
    }

    func testPendingRetainedLocalDeletionReconcilesWhileAccountHomeIsOpen() async throws {
        let fixture = try fixture()
        let bootstrap = bootstrap(fixture)
        bootstrap.start()
        _ = try await waitForReady(bootstrap)
        let choice = try await bootstrap.prepareInvitationSetup()
        try await bootstrap.confirmInvitationSetup(choice, copyLocal: false)
        await bootstrap.runLoadingTransition()
        let account = try await waitForReady(bootstrap)
        let accountHomeID = try XCTUnwrap(account.householdID)

        let local = try PersistenceController(storeURL: fixture.source)
        let sourceGraph = try XCTUnwrap(HomeDiscoveryService(persistence: local).discover().homes
            .first { $0.graph.householdID == fixture.homeID }?.graph)
        let deletion = try await HomeDeletionService(persistence: local)
            .prepare(graph: sourceGraph, scope: nil)
        try LocalHomeDeletionJournal(storeURL: fixture.source).retain(deletion)
        for store in local.container.persistentStoreCoordinator.persistentStores {
            try local.container.persistentStoreCoordinator.remove(store)
        }
        XCTAssertNotNil(try HomeAdoptionJournal(baseDirectory: fixture.directory).retainedLocalRecord(),
            "A pending sidecar must keep the exact source available for replay")

        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while !bootstrap.homeDeletionStatuses.contains(where: { $0.command == deletion && $0.completed }),
              ContinuousClock.now < deadline {
            await bootstrap.refreshHomeDeletionStatuses()
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertTrue(bootstrap.homeDeletionStatuses.contains { $0.command == deletion && $0.completed },
            bootstrap.homeDeletionStatusError ?? "Retained deletion did not finish")
        XCTAssertNil(bootstrap.retainedLocalHomeName)
        if case .ready(let current) = bootstrap.state { XCTAssertEqual(current.householdID, accountHomeID) }
        else { XCTFail("The selected account home should remain open") }
        XCTAssertNil(try HomeAdoptionJournal(baseDirectory: fixture.directory).retainedLocalRecord())
        let reopened = try PersistenceController(storeURL: fixture.source)
        XCTAssertFalse(try HomeDiscoveryService(persistence: reopened).discover().homes
            .contains { $0.graph.householdID == fixture.homeID })
        for store in reopened.container.persistentStoreCoordinator.persistentStores {
            try reopened.container.persistentStoreCoordinator.remove(store)
        }
    }

    func testCompletedCopiedHomeDeletionPermitsOneNewExplicitCopy() async throws {
        let fixture = try fixture()
        let bootstrap = bootstrap(fixture)
        bootstrap.start()
        _ = try await waitForReady(bootstrap)
        let choice = try await bootstrap.prepareInvitationSetup()
        try await bootstrap.confirmInvitationSetup(choice, copyLocal: false)
        await bootstrap.runLoadingTransition()
        _ = try await waitForReady(bootstrap)
        try await bootstrap.openRetainedLocalHome()
        await bootstrap.runLoadingTransition()
        _ = try await waitForReady(bootstrap)
        try await bootstrap.homeEntryCommands.useICloudForRetainedLocalHome()
        await bootstrap.runLoadingTransition()
        _ = try await waitForReady(bootstrap)
        let firstDeadline = ContinuousClock.now.advanced(by: .seconds(5))
        while (bootstrap.retainedLocalCopyState != .copied
               || bootstrap.homeEntry.homes.count != 2
               || bootstrap.homeEntry.currentHomeName != "Original home"),
              ContinuousClock.now < firstDeadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(bootstrap.retainedLocalCopyState, .copied,
            bootstrap.homeSetupError?.localizedDescription ?? "First copy did not finish")
        let first = try XCTUnwrap(bootstrap.homeEntry.homes.first { $0.name == "Original home" })
        let account = try await waitForReady(bootstrap)
        let scope = try XCTUnwrap(account.homeScope)
        XCTAssertEqual(scope.graph, first.id)
        let cart = try XCTUnwrap(account.personalCartService)
        let deletion = HomeDeletionService(persistence: account.persistence, cart: cart)
        let command = try await deletion.prepare(graph: first.id, scope: scope)
        let deleted = try await deletion.execute(command)
        XCTAssertTrue(deleted.completed)

        let deletionDeadline = ContinuousClock.now.advanced(by: .seconds(5))
        while bootstrap.retainedLocalCopyState != .available, ContinuousClock.now < deletionDeadline {
            await bootstrap.refreshHomeDeletionStatuses()
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(bootstrap.retainedLocalCopyState, .available,
            bootstrap.homeDeletionStatusError ?? "Completed deletion was not observed")
        XCTAssertTrue(bootstrap.homeDeletionStatuses.contains { $0.command == command && $0.completed })
        try await bootstrap.openRetainedLocalHome()
        await bootstrap.runLoadingTransition()
        let original = try await waitForReady(bootstrap)
        XCTAssertEqual(original.householdID, fixture.homeID)
        XCTAssertEqual(bootstrap.retainedLocalCopyState, .available)

        try await bootstrap.homeEntryCommands.useICloudForRetainedLocalHome()
        await bootstrap.runLoadingTransition()
        _ = try await waitForReady(bootstrap)
        let secondDeadline = ContinuousClock.now.advanced(by: .seconds(5))
        while (bootstrap.retainedLocalCopyState != .copied
               || bootstrap.homeEntry.homes.count != 2
               || bootstrap.homeEntry.currentHomeName != "Original home"),
              ContinuousClock.now < secondDeadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(bootstrap.retainedLocalCopyState, .copied,
            bootstrap.homeSetupError?.localizedDescription ?? "Second copy did not finish")
        let second = try XCTUnwrap(bootstrap.homeEntry.homes.first { $0.name == "Original home" })
        XCTAssertNotEqual(first.id.householdID, second.id.householdID)
        XCTAssertNotEqual(second.id.householdID, fixture.homeID)
        XCTAssertEqual(bootstrap.homeEntry.homes.count, 2, "The unrelated account home remains")
        XCTAssertTrue(second.isSelected)
    }

    func testDeletedRetainedSourceCanCreateAndCopyNewLocalHomeWithoutRewritingAdoption() async throws {
        let fixture = try fixture()
        let bootstrap = bootstrap(fixture)
        bootstrap.start()
        _ = try await waitForReady(bootstrap)
        let choice = try await bootstrap.prepareInvitationSetup()
        try await bootstrap.confirmInvitationSetup(choice, copyLocal: false)
        await bootstrap.runLoadingTransition()
        _ = try await waitForReady(bootstrap)
        let adoption = try XCTUnwrap(HomeAdoptionJournal(baseDirectory: fixture.directory).verifiedRecord())
        try await bootstrap.openRetainedLocalHome()
        await bootstrap.runLoadingTransition()
        _ = try await waitForReady(bootstrap)

        let actions = try XCTUnwrap(bootstrap.localHomeDeletionActions())
        let deletion = try await actions.prepare()
        let deleted = try await actions.confirm(deletion)
        XCTAssertTrue(deleted.completed)
        XCTAssertEqual(bootstrap.homeEntry.root, .noHomes)
        try await bootstrap.createFirstHome()
        let fresh = try await waitForReady(bootstrap)
        let freshID = try XCTUnwrap(fresh.householdID)
        XCTAssertNotEqual(freshID, fixture.homeID)
        _ = try fresh.service.createCategory(name: "New local category", householdID: freshID)
        XCTAssertEqual(bootstrap.homeEntry.root, .localHome)

        try await bootstrap.homeEntryCommands.useICloudForLocalHome()
        await bootstrap.runLoadingTransition()
        _ = try await waitForReady(bootstrap)
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while (bootstrap.retainedLocalCopyState != .copied
               || bootstrap.homeEntry.homes.count != 2
               || bootstrap.homeEntry.currentHomeName != "My Home"),
              ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(bootstrap.retainedLocalCopyState, .copied,
            bootstrap.homeSetupError?.localizedDescription ?? "New local copy did not complete")
        XCTAssertEqual(bootstrap.homeEntry.homes.count, 2)
        XCTAssertEqual(bootstrap.homeEntry.retainedLocalHomeName, "My Home")
        let copied = try XCTUnwrap(bootstrap.homeEntry.homes.first { $0.name == "My Home" })
        XCTAssertNotEqual(copied.id.householdID, freshID)
        XCTAssertTrue(copied.isSelected)
        XCTAssertEqual(try HomeAdoptionJournal(baseDirectory: fixture.directory).verifiedRecord(), adoption)

        try await bootstrap.openRetainedLocalHome()
        await bootstrap.runLoadingTransition()
        let returned = try await waitForReady(bootstrap)
        XCTAssertEqual(returned.householdID, freshID)
        let categories = try returned.persistence.container.viewContext.fetch(Category.fetchRequest())
        XCTAssertTrue(categories.contains { $0.name == "New local category" })
        XCTAssertFalse(categories.contains { $0.name == "Keep this category" })
    }

    func testJoiningAfterReplacingDeletedLocalSourceKeepsNewHomeReachable() async throws {
        let fixture = try fixture()
        let bootstrap = bootstrap(fixture)
        bootstrap.start()
        _ = try await waitForReady(bootstrap)
        let choice = try await bootstrap.prepareInvitationSetup()
        try await bootstrap.confirmInvitationSetup(choice, copyLocal: false)
        await bootstrap.runLoadingTransition()
        _ = try await waitForReady(bootstrap)
        let adoption = try XCTUnwrap(HomeAdoptionJournal(baseDirectory: fixture.directory).verifiedRecord())
        try await bootstrap.openRetainedLocalHome()
        await bootstrap.runLoadingTransition()
        _ = try await waitForReady(bootstrap)
        let actions = try XCTUnwrap(bootstrap.localHomeDeletionActions())
        let deletion = try await actions.prepare()
        _ = try await actions.confirm(deletion)
        try await bootstrap.createFirstHome()
        let replacement = try await waitForReady(bootstrap)
        let replacementID = try XCTUnwrap(replacement.householdID)
        _ = try replacement.service.createCategory(name: "Replacement groceries", householdID: replacementID)

        try await bootstrap.connectForJoiningKeepingLocalHome()
        await bootstrap.runLoadingTransition()
        let account = try await waitForReady(bootstrap)
        XCTAssertEqual(account.householdID == fixture.homeID, false)
        XCTAssertEqual(bootstrap.homeEntry.retainedLocalHomeName, "My Home")
        XCTAssertEqual(try HomeAdoptionJournal(baseDirectory: fixture.directory).verifiedRecord(), adoption)

        try await bootstrap.openRetainedLocalHome()
        await bootstrap.runLoadingTransition()
        let restored = try await waitForReady(bootstrap)
        XCTAssertEqual(restored.householdID, replacementID)
        let categories = try restored.persistence.container.viewContext.fetch(Category.fetchRequest())
        XCTAssertTrue(categories.contains { $0.name == "Replacement groceries" })
        XCTAssertFalse(categories.contains { $0.name == "Keep this category" })
    }

    func testNotNowDuringLocalJoinReturnsOriginalAndDeferredInviteStaysSafeAfterRelaunch() async throws {
        let fixture = try fixture()
        let inboxURL = fixture.directory.appendingPathComponent("Invitations.json")
        let namespace = "iCloud.test.adoption-bootstrap"
        let inbox = try HomeInvitationInbox(url: inboxURL, containerIdentifier: namespace,
            environment: "Development")
        let entry = try inbox.enqueue(identity: HomeInvitationIdentity(containerIdentifier: namespace,
            environment: "Development", share: HomeShareIdentity(recordName: "invited-share",
                zoneName: "zone", zoneOwnerName: "owner")), metadataArchive: Data([1]))
        let accountURL = fixture.directory.appendingPathComponent("EmptyAccount.sqlite")
        let makeBootstrap: (Bool) throws -> PersistenceBootstrap = { autoJoin in
            let controller = try HomeInvitationInbox(url: inboxURL, containerIdentifier: namespace,
                environment: "Development")
            return PersistenceBootstrap(configuration: { .local(storeURL: fixture.source) },
                defaults: fixture.defaults, invitations: HomeInvitationController(inbox: controller),
                autoJoinInvitations: autoJoin, makeAccountProvider: { _ in fixture.provider },
                accountStoreDirectory: { fixture.directory },
                activateAccountStore: { source, _, _, copying in
                    XCTAssertNil(source)
                    XCTAssertFalse(copying)
                    return .local(storeURL: accountURL)
                })
        }
        let bootstrap = try makeBootstrap(false)
        retireBeforeCleanup(bootstrap)
        bootstrap.start()
        _ = try await waitForReady(bootstrap)
        try await bootstrap.joinInvitation(entry.id)
        XCTAssertEqual(bootstrap.homeEntry.invitations.first?.id, entry.id,
            "The same accepted invitation stays visible during account retirement")
        try await bootstrap.dismissJoin(entry.id)
        XCTAssertFalse(bootstrap.invitations?.allEntries.first { $0.id == entry.id }?.openRequested == true)

        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while !bootstrap.isShowingRetainedLocalHome, ContinuousClock.now < deadline {
            if case .loading = bootstrap.state { await bootstrap.runLoadingTransition() }
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertTrue(bootstrap.isShowingRetainedLocalHome)
        if case .loading = bootstrap.state { await bootstrap.runLoadingTransition() }
        let original = try await waitForReady(bootstrap)
        XCTAssertEqual(original.householdID, fixture.homeID)
        XCTAssertNil(original.homeScope)

        // Reopen the account, then reconstruct the bootstrap as though the app
        // relaunched after the durable Not Now but before returning locally.
        try await bootstrap.connectBackToAccount()
        await bootstrap.runLoadingTransition()
        let accountBeforeRelaunch = try await waitForReady(bootstrap)
        XCTAssertNil(accountBeforeRelaunch.householdID)
        bootstrap.retireAndFail(ShopperSessionError.temporarilyUnavailable)
        await bootstrap.runLoadingTransition()
        let relaunched = try makeBootstrap(true)
        retireBeforeCleanup(relaunched)
        // The application factory restores this saved account-mode preference
        // before start(); direct test bootstraps use the same activation entry.
        XCTAssertEqual(DeviceHomeModeStore(defaults: fixture.defaults).load(), .account)
        relaunched.activatePersonalCarts(importLegacy: false)
        await relaunched.runLoadingTransition()
        let account = try await waitForReady(relaunched)
        XCTAssertNil(account.householdID)
        XCTAssertFalse(relaunched.invitations?.allEntries.first { $0.id == entry.id }?.openRequested == true)
        XCTAssertEqual(relaunched.homeEntry.invitations.first?.id, entry.id)
        XCTAssertEqual(relaunched.retainedLocalHomeName, "Original home")
        try await relaunched.openRetainedLocalHome()
        await relaunched.runLoadingTransition()
        let restored = try await waitForReady(relaunched)
        XCTAssertEqual(restored.householdID, fixture.homeID)
    }

    private struct ImportedInvitationFixture {
        let directory: URL
        let privateURL: URL
        let participantURL: URL
        let inboxURL: URL
        let defaults: UserDefaults
        let provider: ShopperSessionProvider
        let original: HomeGraphIdentity?
        let invited: HomeGraphIdentity
        let secondInvited: HomeGraphIdentity?
        let entryID: UUID
        let unrelatedEntryID: UUID?
        let originalNeedID: UUID?
    }

    private func saveOriginalHomeSelection(_ fixture: ImportedInvitationFixture) throws -> HomeGraphIdentity {
        let original = try XCTUnwrap(fixture.original)
        let session = try fixture.provider.currentSession()
        let saved = ActiveHomeCoordinator(defaults: fixture.defaults)
        saved.bind(session)
        let request = try XCTUnwrap(saved.beginDiscovery())
        _ = saved.reconcile(HomeDiscovery(homes: [
            HomeCandidate(graph: original, name: "Original account home", access: .owner),
            HomeCandidate(graph: fixture.invited, name: "Invited home", access: .contributor)
        ], hasIncompleteRoots: false), request: request)
        try saved.select(original)
        return original
    }

    /// These are two plain SQLite stores. The participant-store lookup and native
    /// rejoin verification boundary are substituted; no CloudKit result is proven.
    private func importedInvitation(originalHome: Bool = true, ready: Bool = true,
                                    unrelatedInvitation: Bool = false, secondImportedHome: Bool = false,
                                    notifications: NotificationCenter = NotificationCenter()) async throws -> ImportedInvitationFixture {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let privateURL = directory.appendingPathComponent("Private.sqlite")
        let participantURL = directory.appendingPathComponent("Participant.sqlite")
        let inboxURL = directory.appendingPathComponent("Invitations.json")
        let suite = "ImportedHomeChoice." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: directory)
        }
        let provider = try ShopperSessionProvider(containerIdentifier: "iCloud.test.imported-choice",
            environment: "Development", cacheDirectory: directory.appendingPathComponent("Bindings"),
            lookup: .init(status: { .available }, recordName: { "account-A" }), notifications: notifications)
        await provider.refresh()
        let session = try provider.currentSession()
        let originalStore = try PersistenceController(storeURL: privateURL)
        var original: HomeGraphIdentity?
        var needID: UUID?
        if originalHome {
            let service = NeedService(persistence: originalStore)
            let home = try service.createHousehold(name: "Original account home")
            let need = try service.addOneTimeNeed(title: "Original groceries", quantity: 2,
                householdID: home.householdID, listID: home.listID)
            let cart = PersonalCartService(persistence: originalStore, sessionProvider: provider)
            try cart.cart(needID: need, householdID: home.householdID, listID: home.listID)
            needID = need
            original = try XCTUnwrap(HomeDiscoveryService(persistence: originalStore).discover().homes.first?.graph)
        }
        for store in originalStore.container.persistentStoreCoordinator.persistentStores {
            try originalStore.container.persistentStoreCoordinator.remove(store)
        }
        let invitedStore = try PersistenceController(storeURL: participantURL)
        _ = try NeedService(persistence: invitedStore).createHousehold(name: "Invited home")
        let invited = try XCTUnwrap(HomeDiscoveryService(persistence: invitedStore).discover().homes.first?.graph)
        var secondInvited: HomeGraphIdentity?
        if secondImportedHome {
            let second = try NeedService(persistence: invitedStore).createHousehold(name: "Second invited home")
            secondInvited = try XCTUnwrap(HomeDiscoveryService(persistence: invitedStore).discover().homes
                .first { $0.graph.householdID == second.householdID }?.graph)
        }
        for store in invitedStore.container.persistentStoreCoordinator.persistentStores {
            try invitedStore.container.persistentStoreCoordinator.remove(store)
        }
        let inbox = try HomeInvitationInbox(url: inboxURL,
            containerIdentifier: session.containerIdentifier, environment: session.environment)
        try inbox.setSession(session)
        let entry = try inbox.enqueue(identity: HomeInvitationIdentity(containerIdentifier: session.containerIdentifier,
            environment: session.environment, share: HomeShareIdentity(recordName: "invited-share", zoneName: "zone", zoneOwnerName: "owner")),
            metadataArchive: Data([1]))
        try inbox.finishAcceptance(inbox.beginAcceptance(id: entry.id, sharedStoreIdentifier: invited.storeIdentifier))
        if ready {
            try inbox.markReady(inbox.beginImportResolution(id: entry.id,
                sharedStoreIdentifier: invited.storeIdentifier), graph: invited)
        }
        var unrelatedID: UUID?
        if unrelatedInvitation || secondImportedHome {
            unrelatedID = try inbox.enqueue(identity: HomeInvitationIdentity(containerIdentifier: session.containerIdentifier,
                environment: session.environment, share: HomeShareIdentity(recordName: "other-share", zoneName: "zone", zoneOwnerName: "owner")),
                metadataArchive: Data([2])).id
            if let secondInvited, let unrelatedID {
                try inbox.finishAcceptance(inbox.beginAcceptance(id: unrelatedID,
                    sharedStoreIdentifier: secondInvited.storeIdentifier))
            }
        }
        return ImportedInvitationFixture(directory: directory, privateURL: privateURL,
            participantURL: participantURL, inboxURL: inboxURL, defaults: defaults, provider: provider,
            original: original, invited: invited, secondInvited: secondInvited, entryID: entry.id,
            unrelatedEntryID: unrelatedID, originalNeedID: needID)
    }

    private func openImportedFixture(_ fixture: ImportedInvitationFixture,
                                     autoJoinInvitations: Bool = false,
                                     accountProvider: ShopperSessionProvider? = nil,
                                     accountStoreForSession: (@Sendable (ShopperSession) -> PersistenceConfiguration)? = nil,
                                     detectedShare: HomeShareIdentity = HomeShareIdentity(recordName: "invited-share", zoneName: "zone", zoneOwnerName: "owner"),
                                     verifyMembership: @escaping @Sendable (HomeNativeAccessIdentity) async throws -> Void = { _ in },
                                     observeInvitationWorker: (HomeInvitationWorker) -> Void = { _ in },
                                     discoverHomes: @escaping @Sendable (HomeDiscoveryService) async throws -> HomeDiscovery = { discovery in
                                         try await Task.detached(priority: .utility) { try discovery.discover() }.value
                                     }) async throws -> PersistenceBootstrap {
        let inbox = try HomeInvitationInbox(url: fixture.inboxURL,
            containerIdentifier: "iCloud.test.imported-choice", environment: "Development")
        let worker = HomeInvitationWorker(inbox: inbox)
        observeInvitationWorker(worker)
        let invitations = HomeInvitationController(worker: worker)
        await invitations.prepare()
        let privateURL = fixture.privateURL
        let participantURL = fixture.participantURL
        let bootstrap = PersistenceBootstrap(defaults: fixture.defaults, invitations: invitations,
            autoJoinInvitations: autoJoinInvitations,
            makeAccountProvider: { _ in accountProvider ?? fixture.provider }, accountStoreDirectory: { fixture.directory },
            participantStoreForHomeChoice: { persistence in
                persistence.container.persistentStoreCoordinator.persistentStores.first { $0.url == participantURL }
            }, invitationShareIdentity: { _, _, graph in
                if graph == fixture.secondInvited {
                    return HomeShareIdentity(recordName: "other-share", zoneName: "zone", zoneOwnerName: "owner")
                }
                return detectedShare
            },
            makeHomeRejoinVerifier: { _ in LocalRejoinVerifier(refreshMembership: verifyMembership) },
            discoverHomes: discoverHomes,
            activateAccountStore: { source, session, _, importing in
                XCTAssertNil(source)
                XCTAssertFalse(importing)
                return accountStoreForSession?(session)
                    ?? .local(storeURL: privateURL, additionalStoreURLs: [participantURL])
            })
        retireBeforeCleanup(bootstrap)
        bootstrap.activatePersonalCarts(importLegacy: false)
        await bootstrap.runLoadingTransition()
        _ = try await waitForReady(bootstrap)
        return bootstrap
    }

    private struct LocalRejoinVerifier: HomeRejoinVerifying {
        let refreshMembership: @Sendable (HomeNativeAccessIdentity) async throws -> Void
        func validate(_ identity: HomeNativeAccessIdentity, in repository: PersonalCartRepository) throws {
            guard let provider = repository.persistence.personalCartSessionProvider as? ShopperSessionProvider,
                  case .ready(let session) = provider.state, session == repository.session else {
                throw PersonalCartError.accountChanged
            }
        }
        func refresh(_ identity: HomeNativeAccessIdentity) async throws { try await refreshMembership(identity) }
    }

    private func blockedInvitedHome(_ fixture: ImportedInvitationFixture, bootstrap: PersistenceBootstrap) async throws -> PersonalCartService {
        try await bootstrap.selectHome(try XCTUnwrap(fixture.original))
        let ready = try await waitForReady(bootstrap)
        let cart = try XCTUnwrap(ready.personalCartService)
        try cart.blockHomeEffects(householdID: fixture.invited.householdID, listID: fixture.invited.listID,
            share: HomeEffectShare(recordName: "invited-share", zoneName: "zone", zoneOwnerName: "owner"),
            reason: .revoked, operationID: UUID())
        try await bootstrap.refreshHomes()
        // Startup replay can already own a newer discovery request. Wait for its
        // publication instead of assuming this refresh necessarily won that race.
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while bootstrap.homeCoordinator.homes.first(where: { $0.graph == fixture.invited })?.access != .unresolved,
              ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(bootstrap.homeCoordinator.homes.first { $0.graph == fixture.invited }?.access, .unresolved)
        return cart
    }

    private func access(_ cart: PersonalCartService, graph: HomeGraphIdentity) throws -> HomeEffectAccess {
        try cart.transact(save: false) { try $0.homeEffectAccess(householdID: graph.householdID, listID: graph.listID) }
    }

    func testExplicitOpenRejoinsBlockedHomeButResolvedEntryCannotGrantAgain() async throws {
        let fixture = try await importedInvitation()
        let verification = RejoinVerificationProbe()
        let bootstrap = try await openImportedFixture(fixture, verifyMembership: { await verification.record($0) })
        let originalCart = try await blockedInvitedHome(fixture, bootstrap: bootstrap)
        let blocked = try access(originalCart, graph: fixture.invited).capturedAuthority
        let before = try await waitForReady(bootstrap)
        try await bootstrap.activateInvitedHome(entryID: fixture.entryID, graph: fixture.invited)
        let opened = try await waitForReady(bootstrap)
        XCTAssertEqual(opened.homeScope?.graph, fixture.invited)
        XCTAssertFalse(before.presentation.isActive)
        let current = try access(try XCTUnwrap(opened.personalCartService), graph: fixture.invited)
        XCTAssertFalse(current.requiresExplicitRejoin)
        XCTAssertFalse(current.permitsPublication(blocked), "Pre-rejoin private changes keep their old authority")
        let calls = await verification.identities
        XCTAssertEqual(calls.count, 1)
        XCTAssertEqual(calls.first?.rootURI, fixture.invited.rootURI)
        XCTAssertEqual(calls.first?.share.recordName, "invited-share")
        do {
            try await bootstrap.activateInvitedHome(entryID: fixture.entryID, graph: fixture.invited)
            XCTFail("A resolved entry cannot mint another grant")
        } catch { }
        XCTAssertEqual(try access(try XCTUnwrap(opened.personalCartService), graph: fixture.invited).currentGrants.count, 1)
    }


    private func retainedStarter(_ fixture: ImportedInvitationFixture) throws -> (URL, LocalStarterEvidence) {
        let url = fixture.directory.appendingPathComponent("Starter.sqlite")
        let local = try PersistenceController(storeURL: url)
        let store = try XCTUnwrap(local.primaryStore)
        let command = try LocalHomeCreationJournal(storeURL: url).begin(name: "My Home", storeIdentifier: store.identifier)
        _ = try NeedService(persistence: local).createLocalHousehold(command: command)
        let evidence = try XCTUnwrap(LocalStarterJournal(storeURL: url).load())
        local.writer.performAndWait { local.writer.reset() }
        local.container.viewContext.performAndWait { local.container.viewContext.reset() }
        for store in local.container.persistentStoreCoordinator.persistentStores {
            try local.container.persistentStoreCoordinator.remove(store)
        }
        let session = try fixture.provider.currentSession()
        let source = DeviceLocalHomeSelection(sourceURL: url, graph: evidence.graph, homeName: evidence.name, session: session)
        try DeviceLocalHomeSelectionJournal(baseDirectory: fixture.directory).select(source)
        let inbox = try HomeInvitationInbox(url: fixture.inboxURL, containerIdentifier: session.containerIdentifier, environment: session.environment)
        let entry = try XCTUnwrap(inbox.entries.first { $0.id == fixture.entryID })
        try HomeReplacementOriginJournal(base: fixture.directory, session: session).save(
            HomeReplacementOrigin(source: source, invitationID: entry.id, invitation: entry.identity))
        return (url, evidence)
    }

    private func waitForReplacementOffer(_ bootstrap: PersistenceBootstrap) async throws -> HomeReplacementProposal {
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while bootstrap.replacementOffer == nil, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        return try XCTUnwrap(bootstrap.replacementOffer)
    }

    func testRelaunchRetainsExactPendingReplacementUntilExplicitRetry() async throws {
        try await assertReplacementRecovery(stage: .cleanupPending)
    }

    func testResolvedInvitationRecoversInterruptedActivationOnExplicitRetry() async throws {
        try await assertReplacementRecovery(stage: .activating)
    }

    func testInterruptedReplacementCanKeepMountedStarterVisibleAndEditable() async throws {
        try await assertReplacementRecovery(stage: .cleanupPending, keepMounted: true)
    }

    func testRelaunchFinishesKeepInterruptedBeforeDeletionEntryWasRemoved() async throws {
        try await assertReplacementRecovery(stage: .sourceKept)
    }

    func testInterruptedReplacementCanKeepRetainedStarterWithoutMountingIt() async throws {
        try await assertReplacementRecovery(stage: .cleanupPending, keepRetained: true)
    }

    /// `.sourceKept` models a crash after Keep was recorded with the prepared
    /// deletion retained but before its local deletion entry was removed.
    /// SHOPPING-329: Keep tapped while a retained-store status read still owns
    /// the starter waits for that read, then keeps the starter.
    func testKeepWaitsForRetainedStatusReadInsteadOfFailing() async throws {
        try await assertReplacementRecovery(stage: .cleanupPending, keepRetained: true, holdStatusRead: true)
    }

    private func assertReplacementRecovery(stage: HomeReplacementRecord.Stage, keepMounted: Bool = false,
                                           keepRetained: Bool = false, holdStatusRead: Bool = false) async throws {
        let fixture = try await importedInvitation()
        let (url, evidence) = try retainedStarter(fixture)
        let session = try fixture.provider.currentSession()
        let inbox = try HomeInvitationInbox(url: fixture.inboxURL, containerIdentifier: session.containerIdentifier, environment: session.environment)
        let entry = try XCTUnwrap(inbox.entries.first { $0.id == fixture.entryID })
        let proposal = HomeReplacementProposal(id: UUID(), source: evidence, sourceURL: url,
            invitationID: entry.id, invitation: entry.identity, session: session, navigationIntent: UUID())
        let local = try PersistenceController(storeURL: url)
        var command = try await HomeDeletionService(persistence: local).prepare(graph: evidence.graph, scope: nil)
        command.starterRequirement = evidence
        local.writer.performAndWait { local.writer.reset() }
        local.container.viewContext.performAndWait { local.container.viewContext.reset() }
        for store in local.container.persistentStoreCoordinator.persistentStores {
            try local.container.persistentStoreCoordinator.remove(store)
        }
        let journal = HomeReplacementJournal(url: try session.storeDirectory(in: fixture.directory)
            .appendingPathComponent("home-replacement.json"), session: session)
        var record = try journal.confirm(proposal)
        var next = record
        next.stage = .joining
        try journal.update(next, replacing: record); record = next
        next.stage = .activating
        next.target = ActiveHomeScope(session: session, graph: fixture.invited)
        try journal.update(next, replacing: record); record = next
        if stage == .cleanupPending || stage == .sourceKept {
            next.stage = .targetActivated
            try journal.update(next, replacing: record); record = next
            next.stage = .cleanupPending
            next.deletion = command
            try journal.update(next, replacing: record)
            // Crash after retaining exact deletion, before its SQLite save.
            try LocalHomeDeletionJournal(storeURL: url).retain(command)
            if stage == .sourceKept {
                record = next
                next.stage = .sourceKept
                try journal.update(next, replacing: record)
            }
        }
        let bootstrap = try await openImportedFixture(fixture, autoJoinInvitations: true)
        try await FixtureReadiness.wait(changes: [
            bootstrap.objectWillChange.eraseToAnyPublisher(),
            try XCTUnwrap(bootstrap.invitations).objectWillChange.eraseToAnyPublisher()
        ]) {
            if case .failed(let error) = bootstrap.state { throw error }
            guard try fixture.provider.currentSession() == session else { throw PersonalCartError.accountChanged }
            return self.replacementRecoveryPrerequisites(bootstrap, fixture: fixture,
                session: session, recordID: record.id, stage: stage)
        }
        XCTAssertEqual(bootstrap.replacementRecord?.stage, stage)
        XCTAssertFalse(try LocalHomeDeletionJournal(storeURL: url).statuses().contains { $0.completed },
                       "Generic recovery must not execute replacement cleanup")
        if stage == .sourceKept {
            XCTAssertEqual(bootstrap.replacementRecord?.deletion, command)
            XCTAssertTrue(try LocalHomeDeletionJournal(storeURL: url).statuses().isEmpty,
                          "Recovery finishes the interrupted Keep")
            try assertStarterSurvives(url, householdID: evidence.graph.householdID)
            return
        }
        if keepRetained {
            if holdStatusRead {
                try await keepWhileStatusReadHoldsStarter(bootstrap, journal: journal, command: command, url: url)
            } else {
                try await bootstrap.keepStarterAfterInterruptedReplacement()
            }
            XCTAssertEqual(bootstrap.replacementRecord?.stage, .sourceKept)
            XCTAssertEqual(bootstrap.replacementRecord?.deletion, command)
            XCTAssertTrue(try LocalHomeDeletionJournal(storeURL: url).statuses().isEmpty)
            try assertStarterSurvives(url, householdID: evidence.graph.householdID)
            return
        }
        if keepMounted {
            try await bootstrap.openRetainedLocalHome()
            await bootstrap.runLoadingTransition()
            let localReady = try await waitForReady(bootstrap)
            await bootstrap.refreshHomeDeletionStatuses()
            XCTAssertEqual(localReady.householdID, evidence.graph.householdID)
            XCTAssertEqual(bootstrap.homeEntry.currentHomeName, evidence.name)
            try localReady.service.renameLocalHome(name: "Keep this Home", graph: evidence.graph)
            try await bootstrap.keepStarterAfterInterruptedReplacement()
            XCTAssertEqual(bootstrap.replacementRecord?.stage, .sourceKept)
            XCTAssertTrue(try LocalHomeDeletionJournal(storeURL: url).statuses().isEmpty)
            return
        }
        try await bootstrap.retryStarterReplacement()
        XCTAssertEqual(bootstrap.replacementRecord?.stage, .completed)
        if stage == .cleanupPending {
            XCTAssertEqual(bootstrap.replacementRecord?.deletion, command)
            XCTAssertEqual(try LocalHomeDeletionJournal(storeURL: url).statuses().first?.command, command)
        }
        XCTAssertTrue(try LocalHomeDeletionJournal(storeURL: url).statuses().first?.completed == true)
    }

    private func keepWhileStatusReadHoldsStarter(_ bootstrap: PersistenceBootstrap, journal: HomeReplacementJournal,
                                                 command: HomeDeletionCommand, url: URL) async throws {
        let access = bootstrap.retainedLocalStoreAccess
        let entered = expectation(description: "Status read owns the starter")
        let release = AsyncStream<Void>.makeStream()
        let statusRead = Task {
            try await access.performAfterCurrent(admit: {}) {
                entered.fulfill()
                for await _ in release.stream { break }
            }
        }
        await fulfillment(of: [entered], timeout: 5)
        let keep = Task { try await bootstrap.keepStarterAfterInterruptedReplacement() }
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while access.waitingOperations < 1, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(access.waitingOperations, 1, "Keep waits for the status read")
        XCTAssertEqual(try journal.records().last?.stage, .cleanupPending, "Keep has not run while the read owns the starter")
        XCTAssertEqual(try LocalHomeDeletionJournal(storeURL: url).statuses().first?.command, command)
        release.continuation.yield(())
        release.continuation.finish()
        try await statusRead.value
        try await keep.value
    }

    private func assertStarterSurvives(_ url: URL, householdID: UUID) throws {
        let starter = try PersistenceController(storeURL: url)
        defer {
            for store in starter.container.persistentStoreCoordinator.persistentStores {
                try? starter.container.persistentStoreCoordinator.remove(store)
            }
        }
        let householdIDs = try starter.writer.performAndWait {
            try starter.writer.fetch(Household.fetchRequest()).map(\.id)
        }
        XCTAssertTrue(householdIDs.contains(householdID), "The kept starter Home survives")
    }

    private func replacementRecoveryPrerequisites(
        _ bootstrap: PersistenceBootstrap, fixture: ImportedInvitationFixture,
        session: ShopperSession, recordID: UUID, stage: HomeReplacementRecord.Stage
    ) -> [String] {
        let scope = ActiveHomeScope(session: session, graph: fixture.invited)
        let entry = bootstrap.invitations?.allEntries.first { $0.id == fixture.entryID }
        return [
            FixtureReadiness.mismatch("selected account/Home", actual: bootstrap.homeCoordinator.activeScope, expected: scope),
            FixtureReadiness.mismatch("replacement identity", actual: bootstrap.replacementRecord?.id, expected: recordID),
            FixtureReadiness.mismatch("replacement target", actual: bootstrap.replacementRecord?.target, expected: scope),
            FixtureReadiness.mismatch("replacement stage", actual: bootstrap.replacementRecord?.stage, expected: stage),
            FixtureReadiness.mismatch("invitation account", actual: entry?.session, expected: session),
            FixtureReadiness.mismatch("invitation imported Home", actual: entry?.state, expected: .ready(fixture.invited)),
            FixtureReadiness.mismatch("invitation \(fixture.entryID) durable acknowledgement", actual: entry?.activationResolved, expected: true)
        ].compactMap { $0 }
    }

    func testConfirmedStarterReplacementActivatesInvitedHomeBeforeRemovingOnlyLocalStarter() async throws {
        let fixture = try await importedInvitation()
        let (url, evidence) = try retainedStarter(fixture)
        let bootstrap = try await openImportedFixture(fixture, autoJoinInvitations: true)
        let offer = try await waitForReplacementOffer(bootstrap)
        XCTAssertEqual(offer.source, evidence)
        XCTAssertNotEqual(bootstrap.homeCoordinator.activeScope?.graph, fixture.invited)
        try await bootstrap.confirmStarterReplacement()
        XCTAssertEqual(bootstrap.replacementRecord?.stage, .completed)
        XCTAssertEqual(bootstrap.homeCoordinator.activeScope?.graph, fixture.invited)
        XCTAssertNil(bootstrap.homeEntry.retainedLocalHomeName)
        let status = try XCTUnwrap(LocalHomeDeletionJournal(storeURL: url).statuses().first)
        XCTAssertTrue(status.completed)
        XCTAssertEqual(status.command.graph, evidence.graph)
        XCTAssertTrue(bootstrap.homeCoordinator.homes.contains { $0.graph == fixture.original })
    }

    func testConcurrentStarterConfirmationHasOneBootstrapOwner() async throws {
        let fixture = try await importedInvitation()
        let (url, _) = try retainedStarter(fixture)
        let bootstrap = try await openImportedFixture(fixture, autoJoinInvitations: true)
        _ = try await waitForReplacementOffer(bootstrap)
        let first = Task { try await bootstrap.confirmStarterReplacement() }
        let second = Task { try await bootstrap.confirmStarterReplacement() }
        var successes = 0
        var rejectedDuplicates = 0
        for result in [await first.result, await second.result] {
            switch result {
            case .success: successes += 1
            case .failure(HomeReplacementError.operationInProgress): rejectedDuplicates += 1
            case .failure(let error): throw error
            }
        }
        XCTAssertEqual(successes, 1)
        XCTAssertEqual(rejectedDuplicates, 1)
        XCTAssertEqual(try LocalHomeDeletionJournal(storeURL: url).statuses().count, 1)
    }

    func testUnrelatedRetainedStarterIsNotOfferedForReplacement() async throws {
        let fixture = try await importedInvitation()
        let (url, evidence) = try retainedStarter(fixture)
        let session = try fixture.provider.currentSession()
        // This retained source belongs to a different invitation journey.
        try HomeReplacementOriginJournal(base: fixture.directory, session: session).save(.init(
            source: .init(sourceURL: url, graph: evidence.graph, homeName: evidence.name, session: session),
            invitationID: UUID(), invitation: .init(containerIdentifier: session.containerIdentifier,
                environment: session.environment, share: .init(recordName: "unrelated", zoneName: "other", zoneOwnerName: "owner"))))
        let bootstrap = try await openImportedFixture(fixture, autoJoinInvitations: true)
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while bootstrap.homeCoordinator.activeScope?.graph != fixture.invited, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertNil(bootstrap.replacementOffer)
        XCTAssertEqual(bootstrap.homeCoordinator.activeScope?.graph, fixture.invited)
        XCTAssertTrue(try LocalHomeDeletionJournal(storeURL: url).statuses().isEmpty)
    }

    func testKeepStarterOpensInvitationAndNeverWritesDeletion() async throws {
        let fixture = try await importedInvitation()
        let (url, _) = try retainedStarter(fixture)
        let bootstrap = try await openImportedFixture(fixture, autoJoinInvitations: true)
        _ = try await waitForReplacementOffer(bootstrap)
        bootstrap.keepStarterAndOpenInvitation()
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while bootstrap.homeCoordinator.activeScope?.graph != fixture.invited, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(bootstrap.homeCoordinator.activeScope?.graph, fixture.invited)
        XCTAssertEqual(bootstrap.homeEntry.retainedLocalHomeName, "My Home")
        XCTAssertTrue(try LocalHomeDeletionJournal(storeURL: url).statuses().isEmpty)
    }

    func testDeferredReplacementCanReopenFromRetainedLocalStarter() async throws {
        let fixture = try await importedInvitation()
        let (url, _) = try retainedStarter(fixture)
        let bootstrap = try await openImportedFixture(fixture, autoJoinInvitations: true)
        _ = try await waitForReplacementOffer(bootstrap)
        try await bootstrap.dismissJoin(fixture.entryID)
        try await bootstrap.openRetainedLocalHome()
        await bootstrap.runLoadingTransition()
        _ = try await waitForReady(bootstrap)
        XCTAssertTrue(bootstrap.isShowingRetainedLocalHome)
        try await bootstrap.reopenInvitation(fixture.entryID, graph: fixture.invited)
        if case .loading = bootstrap.state { await bootstrap.runLoadingTransition() }
        _ = try await waitForReady(bootstrap)
        let offer = try await waitForReplacementOffer(bootstrap)
        XCTAssertEqual(offer.invitationID, fixture.entryID)
        XCTAssertTrue(try LocalHomeDeletionJournal(storeURL: url).statuses().isEmpty)
    }

    func testDifferentHomeChoiceInvalidatesOfferedReplacement() async throws {
        let fixture = try await importedInvitation()
        let (url, _) = try retainedStarter(fixture)
        let bootstrap = try await openImportedFixture(fixture, autoJoinInvitations: true)
        _ = try await waitForReplacementOffer(bootstrap)
        try await bootstrap.selectHome(XCTUnwrap(fixture.original))
        do { try await bootstrap.confirmStarterReplacement(); XCTFail("New Home choice owns navigation") }
        catch HomeReplacementError.invalidProposal {}
        XCTAssertTrue(try LocalHomeDeletionJournal(storeURL: url).statuses().isEmpty)
        XCTAssertEqual(bootstrap.homeCoordinator.activeScope?.graph, fixture.original)
    }

    func testAcceptedInvitationOpensImportedHomeWithoutAnotherOpenChoice() async throws {
        let fixture = try await importedInvitation()
        let bootstrap = try await openImportedFixture(fixture, autoJoinInvitations: true)
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while bootstrap.homeCoordinator.activeScope?.graph != fixture.invited,
              ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(bootstrap.homeCoordinator.activeScope?.graph, fixture.invited)
        while bootstrap.invitations?.allEntries.first(where: { $0.id == fixture.entryID })?.activationResolved != true,
              ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertTrue(bootstrap.invitations?.allEntries.first { $0.id == fixture.entryID }?.activationResolved == true)
    }

    func testReopenedAcceptedInvitationAfterRelaunchHonorsNewerChoiceThenOpensWithoutAcceptance() async throws {
        let fixture = try await importedInvitation()
        let original = try XCTUnwrap(fixture.original)
        let first = try await openImportedFixture(fixture)
        try await first.activateInvitedHome(entryID: fixture.entryID, graph: fixture.invited)
        let initialEntry = try XCTUnwrap(first.invitations?.allEntries.first { $0.id == fixture.entryID })
        XCTAssertTrue(initialEntry.activationResolved)
        XCTAssertEqual(initialEntry.state, .ready(fixture.invited))
        try await first.selectHome(original)
        let originalReady = try await waitForReady(first)
        let originalCart = try XCTUnwrap(originalReady.personalCartService).entries(
            householdID: original.householdID, listID: original.listID)
        XCTAssertEqual(originalCart.map(\.needID), [try XCTUnwrap(fixture.originalNeedID)])
        first.retireAndFail(ShopperSessionError.temporarilyUnavailable)
        await first.runLoadingTransition()

        // A cold process has a new provider. Sharing the first provider would
        // notify the retired bootstrap when this process refreshes its account,
        // letting two bootstrap instances compete over one invitation journal.
        let session = try fixture.provider.currentSession()
        let relaunchedProvider = try ShopperSessionProvider(containerIdentifier: session.containerIdentifier,
            environment: session.environment, cacheDirectory: fixture.directory.appendingPathComponent("Bindings"),
            lookup: .init(status: { .available }, recordName: { "account-A" }),
            notifications: NotificationCenter())
        let held = RejoinVerificationProbe()
        let verifying = expectation(description: "Reopened accepted invitation reaches membership verification")
        let reopened = try await openImportedFixture(fixture, autoJoinInvitations: true,
            accountProvider: relaunchedProvider,
            verifyMembership: { await held.hold($0) { verifying.fulfill() } })
        addTeardownBlock { await held.release() }
        XCTAssertEqual(reopened.homeCoordinator.activeScope?.graph, original)
        let controller = try XCTUnwrap(reopened.invitations)
        let saved = try XCTUnwrap(controller.allEntries.first { $0.id == fixture.entryID })
        XCTAssertTrue(saved.activationResolved)
        XCTAssertFalse(saved.openRequested)
        let transport = AcceptedInvitationIngressProbe()
        controller.configure(session: try relaunchedProvider.currentSession(),
            sharedStoreIdentifier: fixture.invited.storeIdentifier, transport: transport)
        let fresh = try await controller.enqueue(identity: saved.identity,
            metadataArchive: Data([3]), participantPending: false)
        XCTAssertEqual(fresh.id, initialEntry.id)
        XCTAssertEqual(fresh.identity, initialEntry.identity)
        XCTAssertEqual(fresh.state, .ready(fixture.invited))
        XCTAssertTrue(fresh.openRequested)
        XCTAssertFalse(fresh.activationResolved)
        XCTAssertFalse(fresh.requiresNativeAcceptance)
        await fulfillment(of: [verifying], timeout: 5)

        // A later explicit choice retires this new Open without discarding the
        // already accepted invitation or changing either persisted home.
        try await reopened.selectHome(original)
        await held.release()
        let retiredDeadline = ContinuousClock.now.advanced(by: .seconds(5))
        while reopened.autoOpeningInvitationID != nil, ContinuousClock.now < retiredDeadline {
            await Task.yield()
        }
        XCTAssertNil(reopened.autoOpeningInvitationID)
        XCTAssertEqual(reopened.homeCoordinator.activeScope?.graph, original)
        let deferred = try XCTUnwrap(controller.allEntries.first { $0.id == fixture.entryID })
        XCTAssertEqual(deferred.state, .ready(fixture.invited))
        XCTAssertFalse(deferred.openRequested)
        XCTAssertFalse(deferred.activationResolved)
        let deferredReady = try await waitForReady(reopened)
        XCTAssertEqual(try XCTUnwrap(deferredReady.personalCartService).entries(
            householdID: original.householdID, listID: original.listID), originalCart)

        let opened = expectation(description: "Another fresh accepted ingress opens the imported home")
        let previousChange = controller.onChange
        var fulfilled = false
        controller.onChange = {
            previousChange?()
            if !fulfilled, !controller.hasPendingChoiceChange(for: saved.identity),
               reopened.homeCoordinator.activeScope?.graph == fixture.invited,
               controller.allEntries.first(where: { $0.id == fixture.entryID })?.activationResolved == true {
                fulfilled = true
                opened.fulfill()
            }
        }
        defer { controller.onChange = previousChange }
        let secondIngress = try await controller.enqueue(identity: saved.identity,
            metadataArchive: Data([4]), participantPending: false)
        XCTAssertEqual(secondIngress.id, initialEntry.id)
        XCTAssertEqual(secondIngress.state, .ready(fixture.invited))
        await fulfillment(of: [opened], timeout: 5)
        let invitedReady = try await waitForReady(reopened)
        XCTAssertEqual(invitedReady.homeScope?.graph, fixture.invited)
        XCTAssertEqual(Set(reopened.homeCoordinator.homes.map(\.graph)), [original, fixture.invited])
        XCTAssertEqual(controller.allEntries.count, 1)
        XCTAssertTrue(try XCTUnwrap(controller.allEntries.first).activationResolved)
        XCTAssertFalse(try XCTUnwrap(controller.allEntries.first).openRequested)
        let acceptanceCalls = await transport.acceptanceCalls
        XCTAssertEqual(acceptanceCalls, 0)
        XCTAssertTrue(try XCTUnwrap(invitedReady.personalCartService).entries(
            householdID: fixture.invited.householdID, listID: fixture.invited.listID).isEmpty)
        try await reopened.selectHome(original)
        let returned = try await waitForReady(reopened)
        XCTAssertEqual(returned.homeScope?.graph, original)
        XCTAssertEqual(try XCTUnwrap(returned.personalCartService).entries(
            householdID: original.householdID, listID: original.listID), originalCart)
    }

    func testAccountChangeDuringHeldAcceptedOpenDoesNotReviveItAfterColdReturn() async throws {
        let fixture = try await importedInvitation()
        let original = try saveOriginalHomeSelection(fixture)
        let accountA = try fixture.provider.currentSession()

        let account = AccountIdentity()
        let center = NotificationCenter()
        let provider = try ShopperSessionProvider(containerIdentifier: accountA.containerIdentifier,
            environment: accountA.environment, cacheDirectory: fixture.directory.appendingPathComponent("ChangingBindings"),
            lookup: .init(status: { .available }, recordName: { await account.current() }), notifications: center)
        let privateURL = fixture.privateURL
        let participantURL = fixture.participantURL
        let otherURL = fixture.directory.appendingPathComponent("OtherAccount.sqlite")
        let stores: @Sendable (ShopperSession) -> PersistenceConfiguration = { session in
            session == accountA ? .local(storeURL: privateURL, additionalStoreURLs: [participantURL])
                : .local(storeURL: otherURL)
        }
        let held = RejoinVerificationProbe()
        let started = expectation(description: "Automatic Open held during native verification")
        addTeardownBlock { await held.release() }
        let bootstrap = try await openImportedFixture(fixture, autoJoinInvitations: true,
            accountProvider: provider, accountStoreForSession: stores,
            verifyMembership: { await held.hold($0) { started.fulfill() } })
        XCTAssertEqual(bootstrap.homeCoordinator.activeScope?.graph, original)
        await fulfillment(of: [started], timeout: 5)
        let beforeChange = try await waitForReady(bootstrap)
        await account.change()
        center.post(name: .CKAccountChanged, object: nil)
        try await waitForState("presentation retirement by a pending transition") {
            guard !beforeChange.presentation.isActive, case .loading = bootstrap.state else { return false }
            return true
        }
        await bootstrap.runLoadingTransition()
        await held.release()
        let otherAccount = try await waitForReady(bootstrap)
        // The retired native verification must settle before the cold bootstrap reopens its journal.
        try await waitForState("retired automatic open to settle") { bootstrap.autoOpeningInvitationID == nil }
        XCTAssertNil(otherAccount.homeScope)
        XCTAssertFalse(bootstrap.invitations?.allEntries.first { $0.id == fixture.entryID }?.openRequested == true)

        bootstrap.retireAndFail(ShopperSessionError.temporarilyUnavailable)
        await bootstrap.runLoadingTransition()
        let relaunchCenter = NotificationCenter()
        let relaunchedProvider = try ShopperSessionProvider(containerIdentifier: accountA.containerIdentifier,
            environment: accountA.environment, cacheDirectory: fixture.directory.appendingPathComponent("RelaunchBindings"),
            lookup: .init(status: { .available }, recordName: { await account.current() }),
            notifications: relaunchCenter)
        let relaunched = try await openImportedFixture(fixture, autoJoinInvitations: true,
            accountProvider: relaunchedProvider, accountStoreForSession: stores)
        XCTAssertNil(relaunched.homeCoordinator.activeScope)
        await account.set("account-A")
        let beforeReturn = try await waitForReady(relaunched)
        relaunchCenter.post(name: .CKAccountChanged, object: nil)
        try await waitForState("presentation retirement by a pending transition") {
            guard !beforeReturn.presentation.isActive, case .loading = relaunched.state else { return false }
            return true
        }
        await relaunched.runLoadingTransition()
        _ = try await waitForReady(relaunched)
        try await waitForState("relaunched invitation and complete discovery") {
            relaunched.invitations?.entries.contains { $0.id == fixture.entryID } == true
                && relaunched.homeCoordinator.discoveryState == .complete
        }
        XCTAssertEqual(relaunched.homeCoordinator.activeScope?.graph, original)
        XCTAssertFalse(relaunched.invitations?.allEntries.first { $0.id == fixture.entryID }?.openRequested == true)
        try await relaunched.joinInvitation(fixture.entryID)
        try await waitForState("invited home to open") { relaunched.homeCoordinator.activeScope?.graph == fixture.invited }
        XCTAssertEqual(relaunched.homeCoordinator.activeScope?.graph, fixture.invited,
            "The accepted home remains available through an explicit Open")
    }

    func testColdInvalidatedAccountRetiresReadyInvitationBeforeSameAccountVerification() async throws {
        let fixture = try await importedInvitation()
        let original = try saveOriginalHomeSelection(fixture)
        let session = try fixture.provider.currentSession()
        // Simulate a process ending after a sign-out durably invalidates the
        // cached account but before Bootstrap can write the invitation journal.
        let signedOut = try ShopperSessionProvider(containerIdentifier: session.containerIdentifier,
            environment: session.environment, cacheDirectory: fixture.directory.appendingPathComponent("Bindings"),
            lookup: .init(status: { .noAccount }, recordName: { "unused" }), notifications: NotificationCenter())
        await signedOut.refresh()
        let provider = try ShopperSessionProvider(containerIdentifier: session.containerIdentifier,
            environment: session.environment, cacheDirectory: fixture.directory.appendingPathComponent("Bindings"),
            lookup: .init(status: { .available }, recordName: { "account-A" }),
            notifications: NotificationCenter())
        XCTAssertEqual(provider.state, .accountChanged)
        let before = try HomeInvitationInbox(url: fixture.inboxURL,
            containerIdentifier: session.containerIdentifier, environment: session.environment)
        XCTAssertTrue(before.entries.first { $0.id == fixture.entryID }?.openRequested == true)
        let bootstrap = try await openImportedFixture(fixture, autoJoinInvitations: true, accountProvider: provider)
        XCTAssertEqual(bootstrap.homeCoordinator.activeScope?.graph, original)
        let persisted = try HomeInvitationInbox(url: fixture.inboxURL,
            containerIdentifier: session.containerIdentifier, environment: session.environment)
        XCTAssertEqual(persisted.entries.first { $0.id == fixture.entryID }?.state, .ready(fixture.invited))
        XCTAssertFalse(persisted.entries.first { $0.id == fixture.entryID }?.openRequested == true)
        XCTAssertFalse(bootstrap.invitations?.allEntries.first { $0.id == fixture.entryID }?.activationResolved == true)
        try await bootstrap.joinInvitation(fixture.entryID)
        try await waitForState("invited home to open") { bootstrap.homeCoordinator.activeScope?.graph == fixture.invited }
        XCTAssertEqual(bootstrap.homeCoordinator.activeScope?.graph, fixture.invited)
    }

    func testBoundInvitationPresentationSurvivesAccountStoreRetirement() async throws {
        let fixture = try await importedInvitation()
        let bootstrap = try await openImportedFixture(fixture)
        let invitation = try XCTUnwrap(bootstrap.homeEntry.invitations.first { $0.id == fixture.entryID })
        XCTAssertEqual(bootstrap.homeEntry.joinPresentation, .active(invitation))

        bootstrap.retry()
        XCTAssertFalse(bootstrap.invitations?.entries.contains { $0.id == fixture.entryID } == true,
            "The controller must continue filtering entries without a verified session")
        XCTAssertEqual(bootstrap.homeEntry.joinPresentation, .active(invitation),
            "A presentation-only exact entry survives the temporary store transition")
    }

    func testExplicitRetryOpensReadyInvitationAfterNativeVerificationFailsOnce() async throws {
        let fixture = try await importedInvitation()
        let verification = FirstRejoinFailure()
        let bootstrap = try await openImportedFixture(fixture, autoJoinInvitations: true,
            verifyMembership: { try await verification.refresh($0) })
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while bootstrap.joinError == nil, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertNotNil(bootstrap.joinError)
        XCTAssertNotEqual(bootstrap.homeCoordinator.activeScope?.graph, fixture.invited)

        try await bootstrap.joinInvitation(fixture.entryID)
        while bootstrap.invitations?.allEntries.first(where: { $0.id == fixture.entryID })?.activationResolved != true,
              ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        while bootstrap.autoOpeningInvitationID != nil, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(bootstrap.homeCoordinator.activeScope?.graph, fixture.invited)
        XCTAssertTrue(bootstrap.invitations?.allEntries.first { $0.id == fixture.entryID }?.activationResolved == true)
        XCTAssertNil(bootstrap.joinError)
        let attempts = await verification.attempts
        XCTAssertEqual(attempts, 2)
    }

    func testNewerHomeSelectionDefersAutomaticOpenDuringNativeVerification() async throws {
        let fixture = try await importedInvitation()
        let held = RejoinVerificationProbe()
        let started = expectation(description: "Automatic verification held")
        let bootstrap = try await openImportedFixture(fixture, autoJoinInvitations: true,
            verifyMembership: { await held.hold($0) { started.fulfill() } })
        await fulfillment(of: [started], timeout: 5)
        let original = try XCTUnwrap(fixture.original)
        try await bootstrap.selectHome(original)
        await held.release()
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while bootstrap.autoOpeningInvitationID != nil, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertNil(bootstrap.autoOpeningInvitationID, "The retired automatic Open must finish before state is asserted")
        let invitation = try XCTUnwrap(bootstrap.homeEntry.invitations.first { $0.id == fixture.entryID })
        XCTAssertEqual(bootstrap.homeEntry.joinPresentation, .deferred(invitation))
        XCTAssertEqual(bootstrap.homeCoordinator.activeScope?.graph, original)
        XCTAssertFalse(bootstrap.invitations?.allEntries.first { $0.id == fixture.entryID }?.openRequested == true)
        XCTAssertFalse(bootstrap.invitations?.allEntries.first { $0.id == fixture.entryID }?.activationResolved == true)
    }

    func testOpenSelectionSurvivesRefreshWhileCommittedDiscoveryIsHeld() async throws {
        let fixture = try await importedInvitation()
        let probe = OpenDiscoveryProbe()
        let started = expectation(description: "Open discovery held after grant")
        let bootstrap = try await openImportedFixture(fixture, discoverHomes: { service in
            try await probe.discover(service, started: { started.fulfill() })
        })
        let cart = try await blockedInvitedHome(fixture, bootstrap: bootstrap)
        let open = Task {
            try await OpenDiscoveryRequest.$mode.withValue(.open) {
                try await bootstrap.activateInvitedHome(entryID: fixture.entryID, graph: fixture.invited)
            }
        }
        await fulfillment(of: [started], timeout: 5)
        let readsBefore = await probe.ordinaryReads
        do { try await bootstrap.refreshHomes() } catch { XCTFail("Suppressed refresh failed: \(error)") }
        let readsAfter = await probe.ordinaryReads
        XCTAssertEqual(readsAfter, readsBefore, "Ordinary refresh must not supersede the committed Open selection")
        do {
            try await bootstrap.activateInvitedHome(entryID: fixture.entryID, graph: fixture.invited)
            XCTFail("A second Open must not compete with the reserved selection")
        } catch {
            switch error {
            case HomeInvitationInbox.Error.busy: break
            default: XCTFail("Unexpected duplicate Open error: \(error)")
            }
        }
        await probe.release()
        try await open.value
        XCTAssertEqual(bootstrap.homeCoordinator.activeScope?.graph, fixture.invited)
        XCTAssertTrue(try XCTUnwrap(bootstrap.invitations?.allEntries.first { $0.id == fixture.entryID }).activationResolved)
        XCTAssertEqual(try access(cart, graph: fixture.invited).currentGrants.count, 1)
        let openReads = await probe.openReads
        XCTAssertEqual(openReads, 2, "Release must await a trailing ordinary observation")
    }

    func testEarlierRefreshFailureCannotPublishDuringReservedOpenSelection() async throws {
        let fixture = try await importedInvitation()
        let probe = OpenDiscoveryProbe()
        let openStarted = expectation(description: "Open discovery held")
        let oldStarted = expectation(description: "Earlier ordinary discovery held")
        let bootstrap = try await openImportedFixture(fixture, discoverHomes: { service in
            try await probe.discover(service, started: { openStarted.fulfill() }, oldStarted: { oldStarted.fulfill() })
        })
        let cart = try await blockedInvitedHome(fixture, bootstrap: bootstrap)
        let old = Task {
            try await OpenDiscoveryRequest.$mode.withValue(.oldFailure) { try await bootstrap.refreshHomes() }
        }
        await fulfillment(of: [oldStarted], timeout: 5)
        let open = Task {
            try await OpenDiscoveryRequest.$mode.withValue(.open) {
                try await bootstrap.activateInvitedHome(entryID: fixture.entryID, graph: fixture.invited)
            }
        }
        await fulfillment(of: [openStarted], timeout: 5)
        await probe.releaseOld()
        do { try await old.value } catch { XCTFail("Superseded failure escaped: \(error)") }
        XCTAssertNil(bootstrap.homeDiscoveryError)
        await probe.release()
        try await open.value
        XCTAssertEqual(bootstrap.homeCoordinator.activeScope?.graph, fixture.invited)
        XCTAssertTrue(try XCTUnwrap(bootstrap.invitations?.allEntries.first { $0.id == fixture.entryID }).activationResolved)
        XCTAssertEqual(try access(cart, graph: fixture.invited).currentGrants.count, 1)
    }

    func testFailedOpenDiscoveryReleasesReservationAndPreservesOriginalFailure() async throws {
        let fixture = try await importedInvitation()
        let probe = OpenDiscoveryProbe(failOpen: true, failTrailing: true)
        let started = expectation(description: "Failing Open discovery held")
        let bootstrap = try await openImportedFixture(fixture, discoverHomes: { service in
            try await probe.discover(service, started: { started.fulfill() })
        })
        let cart = try await blockedInvitedHome(fixture, bootstrap: bootstrap)
        let open = Task {
            try await OpenDiscoveryRequest.$mode.withValue(.open) {
                try await bootstrap.activateInvitedHome(entryID: fixture.entryID, graph: fixture.invited)
            }
        }
        await fulfillment(of: [started], timeout: 5)
        do { try await bootstrap.refreshHomes() } catch { XCTFail("Suppressed refresh failed: \(error)") }
        await probe.release()
        do { try await open.value; XCTFail("Discovery failure must remain the Open result") }
        catch { XCTAssertEqual(error as? OpenDiscoveryProbe.Failure, .expected) }
        let openReads = await probe.openReads
        XCTAssertEqual(openReads, 2, "Failure must release and replay the suppressed ordinary refresh")
        XCTAssertEqual(bootstrap.homeDiscoveryError as? OpenDiscoveryProbe.Failure, .trailing)
        XCTAssertEqual(bootstrap.homeCoordinator.activeScope?.graph, fixture.original)
        XCTAssertFalse(try XCTUnwrap(bootstrap.invitations?.allEntries.first { $0.id == fixture.entryID }).activationResolved)
        XCTAssertEqual(try access(cart, graph: fixture.invited).currentGrants.count, 1)
        try await bootstrap.activateInvitedHome(entryID: fixture.entryID, graph: fixture.invited)
        XCTAssertEqual(bootstrap.homeCoordinator.activeScope?.graph, fixture.invited)
        XCTAssertEqual(try access(cart, graph: fixture.invited).currentGrants.count, 1, "Retry uses the durable same-entry grant")
    }

    func testNotNowLeavesBlockedMembershipQuarantinedAndDoesNotVerifyOrGrant() async throws {
        let fixture = try await importedInvitation()
        let verification = RejoinVerificationProbe()
        let bootstrap = try await openImportedFixture(fixture, verifyMembership: { await verification.record($0) })
        let cart = try await blockedInvitedHome(fixture, bootstrap: bootstrap)
        try await bootstrap.keepCurrentHome(entryID: fixture.entryID)
        XCTAssertTrue(try access(cart, graph: fixture.invited).requiresExplicitRejoin)
        XCTAssertTrue(try access(cart, graph: fixture.invited).currentGrants.isEmpty)
        let calls = await verification.identities
        XCTAssertTrue(calls.isEmpty)
        XCTAssertEqual(bootstrap.homeCoordinator.activeScope?.graph, fixture.original)
    }

    func testNewLossDuringHeldNativeVerificationPreventsGrant() async throws {
        let fixture = try await importedInvitation()
        let held = RejoinVerificationProbe()
        let started = expectation(description: "Membership verification held")
        let bootstrap = try await openImportedFixture(fixture, verifyMembership: {
            await held.hold($0) { started.fulfill() }
        })
        let cart = try await blockedInvitedHome(fixture, bootstrap: bootstrap)
        let open = Task { try await bootstrap.activateInvitedHome(entryID: fixture.entryID, graph: fixture.invited) }
        await fulfillment(of: [started], timeout: 2)
        try cart.blockHomeEffects(householdID: fixture.invited.householdID, listID: fixture.invited.listID,
            share: HomeEffectShare(recordName: "invited-share", zoneName: "zone", zoneOwnerName: "owner"),
            reason: .revoked, operationID: UUID())
        await held.release()
        do { try await open.value; XCTFail("A fresh loss must win over the captured rejoin") }
        catch { XCTAssertEqual(error as? PersonalCartError, .scopeChanged) }
        XCTAssertTrue(try access(cart, graph: fixture.invited).currentGrants.isEmpty)
        XCTAssertFalse(try XCTUnwrap(bootstrap.invitations?.allEntries.first { $0.id == fixture.entryID }).activationResolved)
    }

    func testRenewedInvitationInvalidatesHeldOpenChoiceBeforeItsGrant() async throws {
        let fixture = try await importedInvitation()
        let held = RejoinVerificationProbe()
        let started = expectation(description: "Membership verification held")
        let bootstrap = try await openImportedFixture(fixture, verifyMembership: {
            await held.hold($0) { started.fulfill() }
        })
        let cart = try await blockedInvitedHome(fixture, bootstrap: bootstrap)
        let open = Task { try await bootstrap.activateInvitedHome(entryID: fixture.entryID, graph: fixture.invited) }
        await fulfillment(of: [started], timeout: 2)
        let controller = try XCTUnwrap(bootstrap.invitations)
        let entry = try XCTUnwrap(controller.allEntries.first { $0.id == fixture.entryID })
        let renewed = try await controller.enqueue(identity: entry.identity, metadataArchive: Data([2]), participantPending: true)
        XCTAssertEqual(renewed.id, entry.id)
        await held.release()
        do { try await open.value; XCTFail("A renewed entry must retire the older Open choice") }
        catch { XCTAssertEqual(error as? UICommandAuthority.Failure, .retired) }
        XCTAssertTrue(try access(cart, graph: fixture.invited).currentGrants.isEmpty)
        XCTAssertTrue(try access(cart, graph: fixture.invited).requiresExplicitRejoin)
    }

    func testRetiredPresentationDuringHeldVerificationCannotSaveGrant() async throws {
        let fixture = try await importedInvitation()
        let held = RejoinVerificationProbe()
        let started = expectation(description: "Membership verification held")
        let bootstrap = try await openImportedFixture(fixture, verifyMembership: {
            await held.hold($0) { started.fulfill() }
        })
        let cart = try await blockedInvitedHome(fixture, bootstrap: bootstrap)
        let open = Task { try await bootstrap.activateInvitedHome(entryID: fixture.entryID, graph: fixture.invited) }
        await fulfillment(of: [started], timeout: 2)
        bootstrap.retireAndFail(ShopperSessionError.temporarilyUnavailable)
        await held.release()
        do { try await open.value; XCTFail("A retired presentation cannot restore membership") }
        catch { }
        XCTAssertTrue(try access(cart, graph: fixture.invited).currentGrants.isEmpty)
        await bootstrap.runLoadingTransition()
    }

    func testFixtureReadinessWaitsForDurableInvitationPublication() async throws {
        let fixture = try await importedInvitation()
        var worker: HomeInvitationWorker?
        let bootstrap = try await openImportedFixture(fixture, observeInvitationWorker: { worker = $0 })
        let controller = try XCTUnwrap(bootstrap.invitations)
        let journalHeld = expectation(description: "journal save deliberately held")
        let release = DispatchSemaphore(value: 0)
        defer { release.signal() }
        try XCTUnwrap(worker).perform({ _ in
            journalHeld.fulfill()
            release.wait()
        }, completion: { _ in })
        await fulfillment(of: [journalHeld], timeout: 2)
        let acknowledgement = Task { try await controller.resolveActivation(fixture.entryID) }
        let evaluated = expectation(description: "fixture rejects missing durable acknowledgement")
        var observed = false, nextActionRan = false
        let barrier = Task {
            try await FixtureReadiness.wait(changes: [controller.objectWillChange.eraseToAnyPublisher()]) {
                if !observed { observed = true; evaluated.fulfill() }
                return [FixtureReadiness.mismatch("invitation \(fixture.entryID) durable acknowledgement",
                    actual: controller.allEntries.first { $0.id == fixture.entryID }?.activationResolved,
                    expected: true)].compactMap { $0 }
            }
            nextActionRan = true
        }
        await fulfillment(of: [evaluated], timeout: 2)
        XCTAssertFalse(nextActionRan)
        XCTAssertFalse(try XCTUnwrap(controller.allEntries.first { $0.id == fixture.entryID }).activationResolved)
        release.signal()
        try await acknowledgement.value
        try await barrier.value
        XCTAssertTrue(nextActionRan)
        let persisted = try HomeInvitationInbox(url: fixture.inboxURL,
            containerIdentifier: "iCloud.test.imported-choice", environment: "Development")
        XCTAssertTrue(try XCTUnwrap(persisted.entries.first { $0.id == fixture.entryID }).activationResolved)
    }

    func testInvitationIngressRetiresOpenBeforeBlockedJournalPublishesReplacement() async throws {
        let fixture = try await importedInvitation()
        let held = RejoinVerificationProbe()
        let started = expectation(description: "Membership verification held")
        var observedWorker: HomeInvitationWorker?
        let bootstrap = try await openImportedFixture(fixture, verifyMembership: {
            await held.hold($0) { started.fulfill() }
        }, observeInvitationWorker: { observedWorker = $0 })
        let cart = try await blockedInvitedHome(fixture, bootstrap: bootstrap)
        let finished = expectation(description: "Old Open finishes while the journal remains held")
        let open = Task { () -> Result<Void, Error> in
            let result: Result<Void, Error>
            do {
                try await bootstrap.activateInvitedHome(entryID: fixture.entryID, graph: fixture.invited)
                result = .success(())
            } catch { result = .failure(error) }
            finished.fulfill()
            return result
        }
        await fulfillment(of: [started], timeout: 2)
        let worker = try XCTUnwrap(observedWorker)
        let workerHeld = expectation(description: "Journal worker held")
        let releaseWorker = DispatchSemaphore(value: 0)
        defer { releaseWorker.signal() }
        worker.perform({ _ in workerHeld.fulfill(); releaseWorker.wait() }, completion: { _ in })
        await fulfillment(of: [workerHeld], timeout: 2)
        let controller = try XCTUnwrap(bootstrap.invitations)
        let old = try XCTUnwrap(controller.allEntries.first { $0.id == fixture.entryID })
        let ingress = expectation(description: "Replacement link received before journal publication")
        let invalidate = controller.onChoiceInvalidated
        controller.onChoiceInvalidated = { identity in invalidate?(identity); ingress.fulfill() }
        let renewed = Task { try await controller.enqueue(identity: old.identity, metadataArchive: Data([3]), participantPending: true) }
        await fulfillment(of: [ingress], timeout: 2)
        XCTAssertEqual(controller.allEntries.first { $0.id == fixture.entryID }, old)
        await held.release()
        // A regression must fail boundedly, then free the journal and drain both
        // tasks rather than hanging the test on a queued activation checkpoint.
        await fulfillment(of: [finished], timeout: 2)
        controller.onChoiceInvalidated = invalidate
        let retryFinished = expectation(description: "A new Open cannot use the stale entry during ingress")
        let retryOpen = Task { () -> Result<Void, Error> in
            let result: Result<Void, Error>
            do {
                try await bootstrap.activateInvitedHome(entryID: fixture.entryID, graph: fixture.invited)
                result = .success(())
            } catch { result = .failure(error) }
            retryFinished.fulfill()
            return result
        }
        await fulfillment(of: [retryFinished], timeout: 2)
        releaseWorker.signal()
        _ = try await renewed.value
        switch await open.value {
        case .success: XCTFail("Synchronous link ingress must retire the earlier Open choice")
        case .failure(let error): XCTAssertEqual(error as? UICommandAuthority.Failure, .retired)
        }
        switch await retryOpen.value {
        case .success: XCTFail("An Open started after ingress must also wait for the replacement entry")
        case .failure(let error):
            guard case HomeInvitationInbox.Error.invalidState = error else { return XCTFail("Unexpected error: \(error)") }
        }
        XCTAssertTrue(try access(cart, graph: fixture.invited).currentGrants.isEmpty)
    }

    func testTwoInvitationsImportAndOpenInArrivalOrderWithoutReplacingSelection() async throws {
        try await assertTwoInvitationChoices(reversed: false)
    }

    func testTwoInvitationsImportAndOpenInReverseOrderWithoutReplacingSelection() async throws {
        try await assertTwoInvitationChoices(reversed: true)
    }

    private func assertTwoInvitationChoices(reversed: Bool) async throws {
        // Both accepted entries start loading. Completing import is the substituted
        // CloudKit boundary; journal publication and every Open use production code.
        let fixture = try await importedInvitation(ready: false, secondImportedHome: true)
        var observedWorker: HomeInvitationWorker?
        let bootstrap = try await openImportedFixture(fixture, observeInvitationWorker: { observedWorker = $0 })
        let worker = try XCTUnwrap(observedWorker)
        let controller = try XCTUnwrap(bootstrap.invitations)
        let original = try XCTUnwrap(fixture.original)
        let second = (try XCTUnwrap(fixture.unrelatedEntryID), try XCTUnwrap(fixture.secondInvited))
        let ordered = reversed ? [second, (fixture.entryID, fixture.invited)] : [(fixture.entryID, fixture.invited), second]
        XCTAssertNil(bootstrap.homeCoordinator.activeScope)
        XCTAssertEqual(controller.allEntries.filter { $0.state == .loading }.count, 2)
        try await completeImport(ordered[0], worker: worker, controller: controller)
        try await bootstrap.refreshHomes()
        XCTAssertNil(bootstrap.homeCoordinator.activeScope, "Ready import still requires an explicit home decision")
        XCTAssertFalse(try XCTUnwrap(controller.allEntries.first { $0.id == ordered[0].0 }).activationResolved)
        try await bootstrap.selectHome(original)
        let before = try await waitForReady(bootstrap)
        let originalEntries = try XCTUnwrap(before.personalCartService).entries(
            householdID: original.householdID, listID: original.listID)
        XCTAssertEqual(originalEntries.map(\.needID), [try XCTUnwrap(fixture.originalNeedID)])

        try await bootstrap.activateInvitedHome(entryID: ordered[0].0, graph: ordered[0].1)
        let firstOpen = try await waitForReady(bootstrap)
        XCTAssertEqual(firstOpen.homeScope?.graph, ordered[0].1)
        XCTAssertFalse(before.presentation.isActive)
        XCTAssertTrue(try XCTUnwrap(controller.allEntries.first { $0.id == ordered[0].0 }).activationResolved)
        XCTAssertFalse(try XCTUnwrap(controller.allEntries.first { $0.id == ordered[1].0 }).activationResolved)

        try await completeImport(ordered[1], worker: worker, controller: controller)
        try await bootstrap.refreshHomes()
        XCTAssertEqual(bootstrap.homeCoordinator.activeScope?.graph, ordered[0].1,
            "The later import must not replace the explicitly opened home")
        let afterLaterImport = try await waitForReady(bootstrap)
        XCTAssertEqual(afterLaterImport.presentation.id, firstOpen.presentation.id)
        XCTAssertFalse(try XCTUnwrap(controller.allEntries.first { $0.id == ordered[1].0 }).activationResolved)
        try await bootstrap.activateInvitedHome(entryID: ordered[1].0, graph: ordered[1].1)
        let secondOpen = try await waitForReady(bootstrap)
        XCTAssertEqual(secondOpen.homeScope?.graph, ordered[1].1)
        XCTAssertFalse(firstOpen.presentation.isActive)
        XCTAssertTrue(controller.allEntries.allSatisfy(\.activationResolved))
        XCTAssertEqual(Set(bootstrap.homeCoordinator.homes.map(\.graph)), [original, fixture.invited, second.1])
        for graph in [fixture.invited, second.1] {
            XCTAssertTrue(try XCTUnwrap(secondOpen.personalCartService).entries(
                householdID: graph.householdID, listID: graph.listID).isEmpty)
        }
        try await bootstrap.selectHome(original)
        let returned = try await waitForReady(bootstrap)
        let cart = try XCTUnwrap(returned.personalCartService)
        XCTAssertEqual(returned.homeScope?.graph, original)
        XCTAssertEqual(try cart.entries(householdID: original.householdID, listID: original.listID), originalEntries)
        XCTAssertEqual(try cart.outstandingNeedIDs(householdID: original.householdID, listID: original.listID),
            [try XCTUnwrap(fixture.originalNeedID)])
    }

    private func completeImport(_ choice: (UUID, HomeGraphIdentity), worker: HomeInvitationWorker,
                                controller: HomeInvitationController) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            worker.perform({ inbox in
                try inbox.markReady(inbox.beginImportResolution(id: choice.0,
                    sharedStoreIdentifier: choice.1.storeIdentifier), graph: choice.1)
            }, completion: { result in continuation.resume(with: result.map { _ in () }) })
        }
        controller.checkAgain()
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while controller.allEntries.first(where: { $0.id == choice.0 })?.state != .ready(choice.1),
              ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(controller.allEntries.first { $0.id == choice.0 }?.state, .ready(choice.1))
    }

    func testNotNowKeepsOriginalScopeAndPrivateCartAndResolvesOnlyChosenInvitation() async throws {
        let fixture = try await importedInvitation(unrelatedInvitation: true)
        let bootstrap = try await openImportedFixture(fixture)
        let original = try XCTUnwrap(fixture.original)
        try await bootstrap.selectHome(original)
        let before = try await waitForReady(bootstrap)
        let cart = try XCTUnwrap(before.personalCartService)
        let entries = try cart.entries(householdID: original.householdID, listID: original.listID)
        XCTAssertEqual(entries.map(\.needID), [try XCTUnwrap(fixture.originalNeedID)])
        try await bootstrap.keepCurrentHome(entryID: fixture.entryID)
        let after = try await waitForReady(bootstrap)
        XCTAssertEqual(after.homeScope?.graph, original)
        XCTAssertEqual(after.presentation.id, before.presentation.id)
        XCTAssertTrue(before.presentation.isActive)
        XCTAssertEqual(try cart.entries(householdID: original.householdID, listID: original.listID), entries)
        let resolved = try XCTUnwrap(bootstrap.invitations?.allEntries.first { $0.id == fixture.entryID })
        let unrelated = try XCTUnwrap(bootstrap.invitations?.allEntries.first { $0.id == fixture.unrelatedEntryID })
        XCTAssertTrue(resolved.activationResolved)
        XCTAssertFalse(unrelated.activationResolved)
        XCTAssertTrue(bootstrap.homeCoordinator.homes.contains { $0.graph == fixture.invited })
    }

    func testOpenImportedHomeKeepsOriginalDiscoverableAndCartReturnsWithOriginal() async throws {
        let fixture = try await importedInvitation()
        let bootstrap = try await openImportedFixture(fixture)
        let original = try XCTUnwrap(fixture.original)
        try await bootstrap.selectHome(original)
        let before = try await waitForReady(bootstrap)
        do {
            try await bootstrap.selectHome(fixture.invited)
            XCTFail("The picker cannot bypass the named invitation choice")
        } catch { }
        do {
            try await bootstrap.activateInvitedHome(entryID: fixture.entryID, graph: original)
            XCTFail("An entry cannot authorize a different graph")
        } catch {
            switch error {
            case HomeInvitationInbox.Error.invalidState: break
            default: XCTFail("Unexpected choice error: \(error)")
            }
        }
        XCTAssertTrue(before.presentation.isActive)
        try await bootstrap.activateInvitedHome(entryID: fixture.entryID, graph: fixture.invited)
        let invited = try await waitForReady(bootstrap)
        XCTAssertEqual(invited.homeScope?.graph, fixture.invited)
        XCTAssertFalse(before.presentation.isActive)
        XCTAssertEqual(Set(bootstrap.homeCoordinator.homes.map(\.graph)), [original, fixture.invited])
        XCTAssertTrue(try XCTUnwrap(bootstrap.invitations?.allEntries.first { $0.id == fixture.entryID }).activationResolved)
        XCTAssertTrue(try XCTUnwrap(invited.personalCartService).entries(householdID: fixture.invited.householdID,
            listID: fixture.invited.listID).isEmpty)
        try await bootstrap.selectHome(original)
        let returned = try await waitForReady(bootstrap)
        XCTAssertEqual(returned.homeScope?.graph, original)
        XCTAssertEqual(try XCTUnwrap(returned.personalCartService).entries(householdID: original.householdID,
            listID: original.listID).map(\.needID), [try XCTUnwrap(fixture.originalNeedID)])
    }

    func testNotNowWithoutOriginalDoesNotSelectSoleImportedHomeAfterRefreshOrRelaunch() async throws {
        let fixture = try await importedInvitation(originalHome: false)
        let bootstrap = try await openImportedFixture(fixture)
        XCTAssertNil(bootstrap.homeCoordinator.activeScope)
        try await bootstrap.keepCurrentHome(entryID: fixture.entryID)
        XCTAssertFalse(try XCTUnwrap(bootstrap.invitations).hasPendingActivation)
        try await bootstrap.refreshHomes()
        XCTAssertNil(bootstrap.homeCoordinator.activeScope)
        bootstrap.retireAndFail(ShopperSessionError.temporarilyUnavailable)
        await bootstrap.runLoadingTransition()
        let relaunched = try await openImportedFixture(fixture)
        XCTAssertNil(relaunched.homeCoordinator.activeScope)
        XCTAssertEqual(relaunched.homeCoordinator.homes.map(\.graph), [fixture.invited])
        try await relaunched.selectHome(fixture.invited)
        XCTAssertEqual(relaunched.homeCoordinator.activeScope?.graph, fixture.invited)
    }

    func testDiscoverableLoadingHomeCannotBypassInvitationValidationThroughPicker() async throws {
        let fixture = try await importedInvitation(ready: false)
        let bootstrap = try await openImportedFixture(fixture)
        let original = try XCTUnwrap(fixture.original)
        try await bootstrap.selectHome(original)
        XCTAssertTrue(bootstrap.homeCoordinator.homes.contains { $0.graph == fixture.invited })
        do {
            try await bootstrap.selectHome(fixture.invited)
            XCTFail("The picker cannot bypass exact-share validation for a loading invitation")
        } catch { }
        do {
            try await bootstrap.activateInvitedHome(entryID: fixture.entryID, graph: fixture.invited)
            XCTFail("Discovered graph alone is not a validated ready invitation")
        } catch {
            switch error {
            case HomeInvitationInbox.Error.invalidState: break
            default: XCTFail("Unexpected choice error: \(error)")
            }
        }
        XCTAssertEqual(bootstrap.homeCoordinator.activeScope?.graph, original)
        XCTAssertFalse(try XCTUnwrap(bootstrap.invitations?.allEntries.first { $0.id == fixture.entryID }).activationResolved)
    }


    func testPendingInvitationDoesNotBlockPreviouslyJoinedDifferentShareInSameStore() async throws {
        let fixture = try await importedInvitation(ready: false)
        let previouslyJoined = HomeShareIdentity(recordName: "previously-joined-share", zoneName: "another-zone", zoneOwnerName: "another-owner")
        let bootstrap = try await openImportedFixture(fixture, detectedShare: previouslyJoined)
        try await bootstrap.selectHome(try XCTUnwrap(fixture.original))
        try await bootstrap.selectHome(fixture.invited)
        XCTAssertEqual(bootstrap.homeCoordinator.activeScope?.graph, fixture.invited)
        XCTAssertFalse(try XCTUnwrap(bootstrap.invitations?.allEntries.first { $0.id == fixture.entryID }).activationResolved,
            "Choosing an unrelated home must leave the invitation's own decision pending")
    }

    func testCachedOfflineAccountCanSelectUnrelatedHomeButCannotAcceptOrImportInvitation() async throws {
        let fixture = try await importedInvitation(ready: false)
        let offline = try ShopperSessionProvider(containerIdentifier: "iCloud.test.imported-choice",
            environment: "Development", cacheDirectory: fixture.directory.appendingPathComponent("Bindings"),
            lookup: .init(status: { throw CKError(.networkUnavailable) },
                recordName: { throw CKError(.networkUnavailable) }))
        let previousShare = HomeShareIdentity(recordName: "previously-joined-share", zoneName: "other-zone", zoneOwnerName: "other-owner")
        let bootstrap = try await openImportedFixture(fixture, accountProvider: offline, detectedShare: previousShare)
        let session = try offline.currentSession()
        XCTAssertEqual(offline.state, .cached(session))
        try await bootstrap.selectHome(try XCTUnwrap(fixture.original))
        try await bootstrap.selectHome(fixture.invited)
        XCTAssertEqual(bootstrap.homeCoordinator.activeScope?.graph, fixture.invited)
        guard case .ready(let ready) = bootstrap.state else { return XCTFail("Expected retained account store") }
        let native = ManagedHomeInvitationTransport(persistence: ready.persistence, session: session)
        do {
            _ = try await native.shareIdentity(for: fixture.invited)
            XCTFail("Plain SQLite fixture must fail the native store-provenance check")
        } catch ManagedHomeInvitationError.sharedStoreUnavailable {
            // Cached authority passed only for the local read; native store checks remain intact.
        }
        do {
            _ = try await native.existingShare(identity: previousShare)
            XCTFail("Cached identity must not authorize native invitation processing")
        } catch ManagedHomeInvitationError.accountUnavailable { }
        do {
            _ = try await native.importedHome(identity: previousShare)
            XCTFail("Cached identity must not authorize native invitation import resolution")
        } catch ManagedHomeInvitationError.accountUnavailable { }
    }

}

private actor AcceptedInvitationIngressProbe: HomeInvitationTransport {
    private(set) var acceptanceCalls = 0

    func existingShare(identity: HomeShareIdentity) async throws -> Bool { false }

    func accept(metadataArchive: Data, identity: HomeShareIdentity) async throws {
        acceptanceCalls += 1
        throw ManagedHomeInvitationError.invalidMetadata
    }

    func importedHome(identity: HomeShareIdentity) async throws -> HomeGraphIdentity? { nil }
}

private actor FirstRejoinFailure {
    enum Failure: Error { case firstVerification }

    private(set) var attempts = 0

    func refresh(_ identity: HomeNativeAccessIdentity) throws {
        attempts += 1
        if attempts == 1 { throw Failure.firstVerification }
    }
}

private actor RejoinVerificationProbe {
    private(set) var identities: [HomeNativeAccessIdentity] = []
    private var continuation: CheckedContinuation<Void, Never>?
    private var released = false
    func record(_ identity: HomeNativeAccessIdentity) { identities.append(identity) }
    func hold(_ identity: HomeNativeAccessIdentity, started: @Sendable () -> Void) async {
        record(identity)
        guard !released else { return }
        await withCheckedContinuation { continuation = $0; started() }
    }
    func release() { released = true; continuation?.resume(); continuation = nil }
}

private enum CopyDiscoveryRequest {
    @TaskLocal static var accessChange = false
}

private enum OpenDiscoveryRequest {
    enum Mode: Sendable { case normal, open, oldFailure }
    @TaskLocal static var mode: Mode = .normal
}

private actor OpenDiscoveryProbe {
    enum Failure: Error { case expected, trailing }
    private let failOpen: Bool
    private let failTrailing: Bool
    private(set) var openReads = 0
    private(set) var ordinaryReads = 0
    private var continuation: CheckedContinuation<Void, Never>?
    private var oldContinuation: CheckedContinuation<Void, Never>?
    private var released = false
    private var oldReleased = false
    init(failOpen: Bool = false, failTrailing: Bool = false) {
        self.failOpen = failOpen
        self.failTrailing = failTrailing
    }
    func discover(_ service: HomeDiscoveryService, started: @Sendable () -> Void,
                  oldStarted: @Sendable () -> Void = {}) async throws -> HomeDiscovery {
        switch OpenDiscoveryRequest.mode {
        case .open:
            openReads += 1
            if openReads == 1 {
                if !released { await withCheckedContinuation { continuation = $0; started() } }
                else { started() }
                if failOpen { throw Failure.expected }
            } else if failTrailing { throw Failure.trailing }
        case .oldFailure:
            if !oldReleased { await withCheckedContinuation { oldContinuation = $0; oldStarted() } }
            else { oldStarted() }
            throw Failure.expected
        case .normal: ordinaryReads += 1
        }
        return try await Task.detached(priority: .utility) { try service.discover() }.value
    }
    func release() { released = true; continuation?.resume(); continuation = nil }
    func releaseOld() { oldReleased = true; oldContinuation?.resume(); oldContinuation = nil }
}
