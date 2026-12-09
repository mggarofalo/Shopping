import CoreData
import XCTest
@testable import Shopping

@MainActor
final class ActiveHomeCoordinatorTests: XCTestCase {
    private func session(_ name: String = "A") throws -> ShopperSession {
        try .authenticated(containerIdentifier: "iCloud.test.shopping", environment: "Development",
            accountRecordName: name)
    }

    private func home(_ name: String = "Home", store: String = "private") -> HomeCandidate {
        HomeCandidate(graph: HomeGraphIdentity(storeIdentifier: store, rootURI: "x-coredata://" + UUID().uuidString,
            householdID: UUID(), listID: UUID()), name: name, access: .owner)
    }

    private func fixture() -> (ActiveHomeCoordinator, UserDefaults, String) {
        let suite = "ActiveHomeTests." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        return (ActiveHomeCoordinator(defaults: defaults), defaults, suite)
    }

    private func discover(_ homes: [HomeCandidate], using coordinator: ActiveHomeCoordinator,
                          incomplete: Bool = false) throws {
        let request = try XCTUnwrap(coordinator.beginDiscovery())
        XCTAssertTrue(coordinator.reconcile(HomeDiscovery(homes: homes, hasIncompleteRoots: incomplete), request: request))
    }

    func testEntrySnapshotDistinguishesUnknownIncompleteAndConfirmedEmptyDiscovery() throws {
        let (coordinator, defaults, suite) = fixture()
        defer { defaults.removePersistentDomain(forName: suite) }
        coordinator.bind(try session())
        func snapshot(failed: Bool = false) -> HomeEntrySnapshot {
            HomeEntrySnapshot(store: .account, readiness: coordinator.readiness,
                discovery: coordinator.discoveryState, homes: coordinator.homes,
                currentHomeName: nil, retainedLocalHomeName: nil, isShowingRetainedLocalHome: false,
                invitations: [], hasPendingInvitation: false, hasVerifiedInvitationAccount: true,
                invitationProblem: nil, importProblems: [:], isCreatingHome: false,
                homeDiscoveryFailed: failed)
        }
        XCTAssertEqual(snapshot().root, .waitingForHomes)
        try discover([], using: coordinator, incomplete: true)
        XCTAssertEqual(snapshot().root, .waitingForHomes)
        try discover([], using: coordinator)
        XCTAssertEqual(snapshot().root, .noHomes)
        XCTAssertEqual(snapshot(failed: true).root, .waitingForHomes)
        coordinator.setInvitationPending(true)
        XCTAssertEqual(snapshot().root, .noHomes)
        let held = HomeEntrySnapshot(store: .account, readiness: coordinator.readiness,
            discovery: coordinator.discoveryState, homes: coordinator.homes,
            currentHomeName: nil, retainedLocalHomeName: nil, isShowingRetainedLocalHome: false,
            invitations: [], hasPendingInvitation: true, hasVerifiedInvitationAccount: true,
            invitationProblem: nil, importProblems: [:], isCreatingHome: false, homeDiscoveryFailed: false)
        XCTAssertEqual(held.root, .waitingForHomes)
    }

    /// SHOPPING-464: Siri waits only while home entry is still loading.
    func testOnlyUnsettledHomeEntryCountsAsLoadingHomes() throws {
        let (coordinator, defaults, suite) = fixture()
        defer { defaults.removePersistentDomain(forName: suite) }
        coordinator.bind(try session())
        func snapshot(store: HomeEntrySnapshot.Store = .account, failed: Bool = false) -> HomeEntrySnapshot {
            HomeEntrySnapshot(store: store, readiness: coordinator.readiness,
                discovery: coordinator.discoveryState, homes: coordinator.homes,
                currentHomeName: nil, retainedLocalHomeName: nil, isShowingRetainedLocalHome: false,
                invitations: [], hasPendingInvitation: false, hasVerifiedInvitationAccount: true,
                invitationProblem: nil, importProblems: [:], isCreatingHome: false,
                homeDiscoveryFailed: failed)
        }
        XCTAssertTrue(snapshot(store: .opening).isLoadingHomes)
        XCTAssertFalse(snapshot(store: .failed).isLoadingHomes)
        XCTAssertTrue(snapshot().isLoadingHomes)
        try discover([], using: coordinator, incomplete: true)
        XCTAssertTrue(snapshot().isLoadingHomes)
        XCTAssertFalse(snapshot(failed: true).isLoadingHomes, "A failed discovery shows Couldn’t load homes")
        try discover([], using: coordinator)
        XCTAssertFalse(snapshot().isLoadingHomes)
        XCTAssertTrue(snapshot(store: .local(hasHome: false, discoveryComplete: false)).isLoadingHomes)
        XCTAssertFalse(snapshot(store: .local(hasHome: false, discoveryComplete: true)).isLoadingHomes)
        try discover([home("A"), home("B")], using: coordinator)
        XCTAssertEqual(snapshot().root, .chooseHome)
        XCTAssertFalse(snapshot().isLoadingHomes)
    }

    func testDetailsLabelMatchesTheHomesRowForSameNamedHomes() throws {
        let (coordinator, defaults, suite) = fixture()
        defer { defaults.removePersistentDomain(forName: suite) }
        coordinator.bind(try session())
        let owned = home("Home")
        let joined = HomeCandidate(graph: HomeGraphIdentity(storeIdentifier: "shared",
            rootURI: "x-coredata://" + UUID().uuidString, householdID: UUID(), listID: UUID()),
            name: "Home", access: .contributor)
        let unique = home("Cabin")
        try discover([owned, joined, unique], using: coordinator)
        let entry = HomeEntrySnapshot(store: .account, readiness: coordinator.readiness,
            discovery: coordinator.discoveryState, homes: coordinator.homes,
            currentHomeName: nil, retainedLocalHomeName: nil, isShowingRetainedLocalHome: false,
            invitations: [], hasPendingInvitation: false, hasVerifiedInvitationAccount: true,
            invitationProblem: nil, importProblems: [:], isCreatingHome: false, homeDiscoveryFailed: false)
        XCTAssertEqual(entry.labelledName("Home", for: owned.graph), "Home · Owner")
        XCTAssertEqual(entry.labelledName("Home", for: joined.graph), "Home · Member")
        XCTAssertEqual(entry.labelledName("Cabin", for: unique.graph), "Cabin", "Unique names stay plain")
        for home in entry.homes {
            XCTAssertEqual(entry.labelledName(home.name, for: home.id), home.presentation.title)
        }
    }

    func testEntrySnapshotKeepsExactInvitationIdentityWithoutArchivedMetadata() throws {
        let session = try session()
        let invited = home("Shared", store: "shared")
        let identity = HomeInvitationIdentity(containerIdentifier: session.containerIdentifier,
            environment: session.environment,
            share: HomeShareIdentity(recordName: "share", zoneName: "zone", zoneOwnerName: "owner"))
        var entry = HomeInvitationInbox.Entry(id: UUID(), identity: identity,
            metadataArchive: Data(repeating: 8, count: 100_000), session: session)
        entry.state = .ready(invited.graph)
        entry.acceptanceAttempted = true
        let scope = ActiveHomeScope(session: session, graph: invited.graph)
        let snapshot = HomeEntrySnapshot(store: .account, readiness: .ready(scope),
            discovery: .complete, homes: [invited], currentHomeName: invited.name,
            retainedLocalHomeName: "Old home", isShowingRetainedLocalHome: false,
            invitations: [entry], hasPendingInvitation: true, hasVerifiedInvitationAccount: true,
            invitationProblem: nil, importProblems: [:], isCreatingHome: false, homeDiscoveryFailed: false)
        XCTAssertEqual(snapshot.root, .activeHome(scope))
        XCTAssertEqual(snapshot.homes.first?.id, invited.graph)
        XCTAssertTrue(snapshot.homes.first?.isSelected == true)
        XCTAssertEqual(snapshot.invitations.first?.id, entry.id)
        XCTAssertEqual(snapshot.invitations.first?.identity, identity)
        XCTAssertEqual(snapshot.invitations.first?.accountBinding, session.accountBinding)
        XCTAssertEqual(snapshot.invitations.first?.state, .ready(invited.graph))
        XCTAssertTrue(snapshot.invitations.first?.acceptanceAttempted == true)
    }

    /// SHOPPING-489: every `Invitation needs attention` has its inbox message or an invitation to open.
    func testInvitationAttentionAlwaysHasAnInvitationToOpenOrAMessage() throws {
        let session = try session()
        func entry(_ state: HomeInvitationInbox.State, dismissing: Bool = false) -> HomeInvitationInbox.Entry {
            let identity = HomeInvitationIdentity(containerIdentifier: session.containerIdentifier,
                environment: session.environment,
                share: HomeShareIdentity(recordName: UUID().uuidString, zoneName: "zone", zoneOwnerName: "owner"))
            var entry = HomeInvitationInbox.Entry(id: UUID(), identity: identity, metadataArchive: Data(), session: session)
            entry.state = state
            entry.acceptanceAttempted = dismissing
            entry.dismissalRequested = dismissing
            return entry
        }
        func snapshot(_ invitations: [HomeInvitationInbox.Entry], problem: String? = nil,
                      importProblems: [UUID: String] = [:]) -> HomeEntrySnapshot {
            HomeEntrySnapshot(store: .account, readiness: .choiceRequired, discovery: .complete, homes: [],
                currentHomeName: nil, retainedLocalHomeName: nil, isShowingRetainedLocalHome: false,
                invitations: invitations, hasPendingInvitation: false, hasVerifiedInvitationAccount: true,
                invitationProblem: problem, importProblems: importProblems, isCreatingHome: false,
                homeDiscoveryFailed: false)
        }
        // A failed join the user asked to dismiss stays listed; the notice opens it.
        let pending = entry(.joining)
        let failedWhileDismissing = entry(.failed(.interrupted), dismissing: true)
        let dismissed = snapshot([pending, failedWhileDismissing])
        XCTAssertEqual(dismissed.sharingInvitation, .attention)
        XCTAssertEqual(dismissed.invitationToReview?.id, failedWhileDismissing.id)
        // An import problem for an invitation that is no longer listed raises nothing.
        let stale = snapshot([], importProblems: [UUID(): "Check your connection and try again."])
        XCTAssertEqual(stale.sharingInvitation, .none)
        let loading = entry(.loading)
        let importing = snapshot([pending, loading], importProblems: [loading.id: "Check your connection and try again."])
        XCTAssertEqual(importing.sharingInvitation, .attention)
        XCTAssertEqual(importing.invitationToReview?.id, loading.id)
        // An inbox problem alone keeps its message as the way forward.
        let inbox = snapshot([], problem: "Saved invitations could not be opened.")
        XCTAssertEqual(inbox.sharingInvitation, .attention)
        XCTAssertNil(inbox.invitationToReview)
        XCTAssertEqual(snapshot([pending]).sharingInvitation, .joining)
        XCTAssertEqual(snapshot([pending]).invitationToReview?.id, pending.id)
    }

    /// SHOPPING-399: Homes are listed by title, case-insensitively, not by object URI.
    func testHomesAreListedByTitle() throws {
        let (coordinator, defaults, suite) = fixture()
        defer { defaults.removePersistentDomain(forName: suite) }
        coordinator.bind(try session())
        let homes = [home("cabin"), home("Beach"), home("apartment")]
        try discover(homes, using: coordinator)
        let entry = HomeEntrySnapshot(store: .account, readiness: coordinator.readiness,
            discovery: coordinator.discoveryState, homes: coordinator.homes,
            currentHomeName: nil, retainedLocalHomeName: nil, isShowingRetainedLocalHome: false,
            invitations: [], hasPendingInvitation: false, hasVerifiedInvitationAccount: true,
            invitationProblem: nil, importProblems: [:], isCreatingHome: false, homeDiscoveryFailed: false)
        XCTAssertEqual(entry.homes.map(\.name), ["apartment", "Beach", "cabin"])
    }

    func testDuplicateHomeNamesKeepStableContextAcrossDiscoveryAndStoreMounts() throws {
        let firstID = UUID(), firstListID = UUID(), secondID = UUID(), secondListID = UUID()
        func candidate(_ householdID: UUID, _ listID: UUID, store: String, uri: String,
                       access: HomeCandidate.Access = .owner) -> HomeCandidate {
            HomeCandidate(graph: HomeGraphIdentity(storeIdentifier: store, rootURI: uri,
                householdID: householdID, listID: listID), name: "Home", access: access)
        }
        let first = candidate(firstID, firstListID, store: "owner-private", uri: "first")
        let second = candidate(secondID, secondListID, store: "shared", uri: "second")
        func snapshot(_ homes: [HomeCandidate], selected: HomeCandidate) throws -> HomeEntrySnapshot {
            HomeEntrySnapshot(store: .account, readiness: .ready(ActiveHomeScope(session: try session(),
                graph: selected.graph)), discovery: .complete, homes: homes, currentHomeName: "Home",
                retainedLocalHomeName: nil, isShowingRetainedLocalHome: false,
                invitations: [], hasPendingInvitation: false, hasVerifiedInvitationAccount: true,
                invitationProblem: nil, importProblems: [:], isCreatingHome: false, homeDiscoveryFailed: false)
        }
        func title(_ snapshot: HomeEntrySnapshot, _ householdID: UUID) -> String? {
            snapshot.homes.first { $0.id.householdID == householdID }?.presentation.title
        }
        let initial = try snapshot([first, second], selected: first)
        let titles = [title(initial, firstID), title(initial, secondID)].compactMap { $0 }
        XCTAssertEqual(Set(titles).count, 2)
        XCTAssertTrue(titles.allSatisfy { $0.hasPrefix("Home · ") })
        XCTAssertEqual(initial.currentHomeDisplayName, titles[0])

        let remountedFirst = candidate(firstID, firstListID, store: "another-device-store", uri: "new-first")
        let remountedSecond = candidate(secondID, secondListID, store: "another-device-share", uri: "new-second")
        let added = home("Other home")
        let rediscovered = try snapshot([added, remountedSecond, remountedFirst], selected: remountedFirst)
        XCTAssertEqual(title(rediscovered, firstID), titles[0])
        XCTAssertEqual(title(rediscovered, secondID), titles[1])
        XCTAssertEqual(title(rediscovered, added.graph.householdID), "Other home")
        XCTAssertEqual(rediscovered.currentHomeDisplayName, titles[0])
    }

    func testDuplicateNamesUseExistingRoleAndLocalContextBeforeGeneratedTags() {
        let owner = PersonalCartScopeSnapshot(householdID: UUID(), listID: UUID())
        let member = PersonalCartScopeSnapshot(householdID: UUID(), listID: UUID())
        let local = PersonalCartScopeSnapshot(householdID: UUID(), listID: UUID())
        let sources = [
            HomePresentationSource(scope: owner, name: "Home", role: .owner),
            HomePresentationSource(scope: member, name: "Home", role: .member),
            HomePresentationSource(scope: local, name: "Home", role: .local)
        ]
        let resolved = HomePresentationNames.resolve(sources)
        XCTAssertEqual(resolved[owner]?.title, "Home · Owner")
        XCTAssertEqual(resolved[member]?.title, "Home · Member")
        XCTAssertEqual(resolved[local]?.title, "Home · On This iPhone")
        XCTAssertEqual(HomePresentationNames.resolve([sources[0]])[owner]?.title, "Home")
    }

    /// SHOPPING-416: names that differ only in inner whitespace still get context.
    func testNamesDifferingOnlyInInnerWhitespaceGetContext() {
        let owner = PersonalCartScopeSnapshot(householdID: UUID(), listID: UUID())
        let member = PersonalCartScopeSnapshot(householdID: UUID(), listID: UUID())
        let resolved = HomePresentationNames.resolve([
            HomePresentationSource(scope: owner, name: "My Home", role: .owner),
            HomePresentationSource(scope: member, name: " My \t Home ", role: .member)
        ])
        XCTAssertEqual(resolved[owner]?.title, "My Home · Owner")
        XCTAssertEqual(resolved[member]?.title, " My \t Home  · Member")
    }

    func testGeneratedContextsStayUniqueWhenShortWordTagsCollide() {
        // Two words offer 32² labels. More than that many same-name owners must
        // still have distinct accessible names without exposing graph UUIDs.
        let sources = (0...1_024).map { index in
            let scope = PersonalCartScopeSnapshot(
                householdID: UUID(uuidString: String(format: "00000000-0000-0000-0000-%012X", index))!,
                listID: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!)
            return HomePresentationSource(scope: scope, name: "Home", role: .owner)
        }
        let names = HomePresentationNames.resolve(sources)
        XCTAssertEqual(names.count, sources.count)
        XCTAssertEqual(Set(names.values.map(\.title)).count, sources.count)
        XCTAssertTrue(names.values.allSatisfy { !$0.title.contains("00000000-") })
    }

    func testLiteralHomeNameCannotMatchAnotherHomesGeneratedContext() {
        let owner = PersonalCartScopeSnapshot(householdID: UUID(), listID: UUID())
        let member = PersonalCartScopeSnapshot(householdID: UUID(), listID: UUID())
        let literal = PersonalCartScopeSnapshot(householdID: UUID(), listID: UUID())
        let sources = [
            HomePresentationSource(scope: owner, name: "Home", role: .owner),
            HomePresentationSource(scope: member, name: "Home", role: .member),
            HomePresentationSource(scope: literal, name: "Home · Owner", role: .owner)
        ]
        let resolved = HomePresentationNames.resolve(sources)
        XCTAssertEqual(Set(resolved.values.map(\.title)).count, 3)
        XCTAssertEqual(resolved[member]?.title, "Home · Member")
        XCTAssertTrue(resolved[owner]?.title.hasPrefix("Home · ") == true)
        XCTAssertTrue(resolved[literal]?.title.hasPrefix("Home · Owner · ") == true)
        XCTAssertFalse(resolved.values.contains { $0.title.contains(owner.householdID.uuidString) })

        let rediscovered = HomePresentationNames.resolve(Array(sources.reversed()))
        XCTAssertEqual(rediscovered, resolved)
        XCTAssertEqual(HomePresentationNames.resolve([sources[2]])[literal]?.title, "Home · Owner")

        let otherOwner = PersonalCartScopeSnapshot(householdID: UUID(), listID: UUID())
        let taggedSources = [sources[0], HomePresentationSource(scope: otherOwner,
            name: "Home", role: .owner)]
        let generatedTitle = HomePresentationNames.resolve(taggedSources)[owner]!.title
        let matchingLiteral = HomePresentationSource(scope: literal, name: generatedTitle, role: .member)
        let withLiteral = HomePresentationNames.resolve(taggedSources + [matchingLiteral])
        XCTAssertEqual(Set(withLiteral.values.map(\.title)).count, 3)
        XCTAssertEqual(HomePresentationNames.resolve(Array((taggedSources + [matchingLiteral]).reversed())), withLiteral)
    }

    func testForgettingCapturedSelectionKeepsNewerChoiceAndReconcilesRemainingHome() throws {
        let (coordinator, defaults, suite) = fixture()
        defer { defaults.removePersistentDomain(forName: suite) }
        let first = home("First"), second = home("Second"), third = home("Third")
        coordinator.bind(try session())
        try discover([first, second, third], using: coordinator)
        try coordinator.select(first.graph)
        let staleScope = try XCTUnwrap(coordinator.activeScope)
        let staleGeneration = coordinator.generation
        try coordinator.select(second.graph)
        XCTAssertFalse(coordinator.forgetSelectedHome(staleScope, generation: staleGeneration))
        XCTAssertEqual(coordinator.activeScope?.graph, second.graph)
        let selectedScope = try XCTUnwrap(coordinator.activeScope)
        let selectedGeneration = coordinator.generation
        XCTAssertTrue(coordinator.forgetSelectedHome(selectedScope, generation: selectedGeneration))
        XCTAssertEqual(coordinator.readiness, .choiceRequired)
        XCTAssertEqual(Set(coordinator.homes.map(\.graph)), [first.graph, third.graph])
        try coordinator.select(third.graph)
        let reopened = ActiveHomeCoordinator(defaults: defaults)
        reopened.bind(try session())
        try discover([first, third], using: reopened)
        XCTAssertEqual(reopened.activeScope?.graph, third.graph)
    }

    func testForgettingSelectedHomeChoosesOnlyRemainingCompleteHomeWithinSameAccount() throws {
        let (coordinator, defaults, suite) = fixture()
        defer { defaults.removePersistentDomain(forName: suite) }
        let first = home("First"), second = home("Second")
        coordinator.bind(try session())
        try discover([first, second], using: coordinator)
        try coordinator.select(first.graph)
        let scope = try XCTUnwrap(coordinator.activeScope), generation = coordinator.generation
        XCTAssertTrue(coordinator.forgetSelectedHome(scope, generation: generation))
        XCTAssertEqual(coordinator.activeScope?.graph, second.graph)
        let secondScope = try XCTUnwrap(coordinator.activeScope), secondGeneration = coordinator.generation
        coordinator.bind(try session("B"))
        XCTAssertFalse(coordinator.forgetSelectedHome(secondScope, generation: secondGeneration))
        XCTAssertNil(coordinator.activeScope)
    }

    func testNotNowWithoutCurrentHomePreventsAutomaticSelectionAfterRelaunch() throws {
        let (coordinator, defaults, suite) = fixture()
        defer { defaults.removePersistentDomain(forName: suite) }
        let invited = home("Invited", store: "shared")
        coordinator.bind(try session())
        coordinator.setInvitationPending(true)
        try discover([invited], using: coordinator)
        coordinator.deferSelection()
        coordinator.setInvitationPending(false)
        try discover([invited], using: coordinator)
        XCTAssertNil(coordinator.activeScope)
        let reopened = ActiveHomeCoordinator(defaults: defaults)
        reopened.bind(try session())
        try discover([invited], using: reopened)
        XCTAssertEqual(reopened.readiness, .choiceRequired)
        try reopened.select(invited.graph)
        XCTAssertEqual(reopened.activeScope?.graph, invited.graph)
        let selected = ActiveHomeCoordinator(defaults: defaults)
        selected.bind(try session())
        try discover([invited], using: selected)
        XCTAssertEqual(selected.activeScope?.graph, invited.graph)
    }

    func testExplicitMembershipRenewalRetiresCapturedAuthorityForTheSameGraph() throws {
        let (coordinator, defaults, suite) = fixture()
        defer { defaults.removePersistentDomain(forName: suite) }
        coordinator.bind(try session())
        let invited = home("Invited", store: "shared")
        try discover([invited], using: coordinator)
        let scope = try XCTUnwrap(coordinator.activeScope), generation = coordinator.generation
        let discovery = try XCTUnwrap(coordinator.beginDiscovery())
        try coordinator.select(invited.graph, renewingAuthority: true)
        XCTAssertEqual(coordinator.activeScope, scope)
        XCTAssertFalse(coordinator.isCurrent(scope: scope, generation: generation))
        XCTAssertFalse(coordinator.reconcile(HomeDiscovery(homes: [], hasIncompleteRoots: true), request: discovery))
        XCTAssertEqual(coordinator.activeScope, scope)
    }

    func testTwoRootsRequireExplicitChoiceAndRelaunchRestoresExactGraph() throws {
        let (coordinator, defaults, suite) = fixture()
        defer { defaults.removePersistentDomain(forName: suite) }
        let a = home(), b = home("Other", store: "shared")
        coordinator.bind(try session())
        try discover([b, a], using: coordinator)
        XCTAssertEqual(coordinator.readiness, .choiceRequired)
        try coordinator.select(b.graph)
        let reopened = ActiveHomeCoordinator(defaults: defaults)
        reopened.bind(try session())
        try discover([a, b], using: reopened)
        XCTAssertEqual(reopened.activeScope?.graph, b.graph)
    }

    func testIncompleteImportDoesNotSelectAnotherHomeOrLoseSavedSelection() throws {
        let (coordinator, defaults, suite) = fixture()
        defer { defaults.removePersistentDomain(forName: suite) }
        let a = home(), b = home("Other")
        coordinator.bind(try session())
        try discover([a], using: coordinator, incomplete: true)
        XCTAssertNil(coordinator.activeScope)
        try coordinator.select(a.graph)
        coordinator.setInvitationPending(true)
        try discover([a, b], using: coordinator, incomplete: true)
        XCTAssertEqual(coordinator.activeScope?.graph, a.graph)
        try discover([b], using: coordinator, incomplete: true)
        XCTAssertEqual(coordinator.readiness, .selectedHomeUnavailable)
        try discover([b, a], using: coordinator)
        XCTAssertEqual(coordinator.activeScope?.graph, a.graph)
    }

    func testAccountUnavailableAndDifferentAccountNeverReuseSelection() throws {
        let (coordinator, defaults, suite) = fixture()
        defer { defaults.removePersistentDomain(forName: suite) }
        let a = home(), b = home("Other")
        coordinator.bind(try session())
        try discover([a, b], using: coordinator)
        try coordinator.select(b.graph)
        let oldScope = try XCTUnwrap(coordinator.activeScope)
        let oldGeneration = coordinator.generation
        let late = try XCTUnwrap(coordinator.beginDiscovery())
        coordinator.bind(nil)
        XCTAssertEqual(coordinator.readiness, .accountUnavailable)
        XCTAssertFalse(coordinator.isCurrent(scope: oldScope, generation: oldGeneration))
        XCTAssertFalse(coordinator.reconcile(HomeDiscovery(homes: [a, b], hasIncompleteRoots: false), request: late))
        coordinator.bind(try session("B"))
        try discover([a, b], using: coordinator)
        XCTAssertEqual(coordinator.readiness, .choiceRequired)
        coordinator.bind(try session())
        try discover([a, b], using: coordinator)
        XCTAssertEqual(coordinator.activeScope, oldScope)
        XCTAssertFalse(coordinator.isCurrent(scope: oldScope, generation: oldGeneration))
    }

    func testSwitchInvalidatesInFlightDiscoveryAndCapturedCommands() throws {
        let (coordinator, defaults, suite) = fixture()
        defer { defaults.removePersistentDomain(forName: suite) }
        let a = home(), b = home("Other")
        coordinator.bind(try session())
        try discover([a, b], using: coordinator)
        try coordinator.select(a.graph)
        let capture = try XCTUnwrap(coordinator.activeScope), generation = coordinator.generation
        let request = try XCTUnwrap(coordinator.beginDiscovery())
        try coordinator.select(b.graph)
        XCTAssertFalse(coordinator.isCurrent(scope: capture, generation: generation))
        XCTAssertFalse(coordinator.reconcile(HomeDiscovery(homes: [a], hasIncompleteRoots: false), request: request))
        XCTAssertEqual(coordinator.activeScope?.graph, b.graph)
    }

    func testLateDiscoveryCannotOverwriteNewerObservation() throws {
        let (coordinator, defaults, suite) = fixture()
        defer { defaults.removePersistentDomain(forName: suite) }
        coordinator.bind(try session())
        let first = try XCTUnwrap(coordinator.beginDiscovery())
        let second = try XCTUnwrap(coordinator.beginDiscovery())
        XCTAssertTrue(coordinator.reconcile(HomeDiscovery(homes: [], hasIncompleteRoots: true), request: second))
        XCTAssertFalse(coordinator.reconcile(HomeDiscovery(homes: [home()], hasIncompleteRoots: false), request: first))
        XCTAssertNil(coordinator.activeScope)
    }

    func testRemovedGraphIsNotReplacedBySameUUIDsInNewStore() throws {
        let (coordinator, defaults, suite) = fixture()
        defer { defaults.removePersistentDomain(forName: suite) }
        let original = home()
        coordinator.bind(try session())
        try discover([original], using: coordinator)
        let replacement = HomeCandidate(graph: HomeGraphIdentity(storeIdentifier: "new-store", rootURI: "new-root",
            householdID: original.graph.householdID, listID: original.graph.listID), name: "Home", access: .contributor)
        try discover([replacement], using: coordinator)
        XCTAssertEqual(coordinator.readiness, .selectedHomeUnavailable)
        try coordinator.select(replacement.graph)
        XCTAssertEqual(coordinator.activeScope?.graph, replacement.graph)
    }

    func testDiscoveryDistinguishesCompleteEmptyHomeFromPartialRoot() throws {
        let persistence = try PersistenceController(inMemory: true)
        let service = NeedService(persistence: persistence)
        let created = try service.createHousehold(name: "Empty home")
        let discovery = HomeDiscoveryService(persistence: persistence)
        var snapshot = try discovery.discover()
        XCTAssertEqual(snapshot.homes.map(\.graph.householdID), [created.householdID])
        XCTAssertFalse(snapshot.hasIncompleteRoots)
        try persistence.writer.performAndWait {
            let root = Household(context: persistence.writer)
            root.id = UUID()
            root.name = "Importing"
            try persistence.writer.save()
        }
        snapshot = try discovery.discover()
        XCTAssertEqual(snapshot.homes.count, 1)
        XCTAssertTrue(snapshot.hasIncompleteRoots)
    }

    func testPreferenceNamespaceSeparatesAccountsAndGraphIdentities() throws {
        let graph = home().graph
        let a = ActiveHomeScope(session: try session(), graph: graph)
        let b = ActiveHomeScope(session: try session("B"), graph: graph)
        XCTAssertNotEqual(a.preferenceNamespace, b.preferenceNamespace)
        XCTAssertEqual(a.preferenceNamespace, ActiveHomeScope(session: try session(), graph: graph).preferenceNamespace)
    }

    func testAccessDowngradeInvalidatesCaptureWithoutChangingSelectedHome() throws {
        let (coordinator, defaults, suite) = fixture()
        defer { defaults.removePersistentDomain(forName: suite) }
        let a = home()
        coordinator.bind(try session())
        try discover([a], using: coordinator)
        let scope = try XCTUnwrap(coordinator.activeScope), generation = coordinator.generation
        try discover([HomeCandidate(graph: a.graph, name: a.name, access: .restricted)], using: coordinator)
        XCTAssertEqual(coordinator.activeScope, scope)
        XCTAssertFalse(coordinator.isCurrent(scope: scope, generation: generation))
    }

    func testDiscoveryAuthorityDoesNotReplaceExplicitHomeChoice() throws {
        let (coordinator, defaults, suite) = fixture()
        defer { defaults.removePersistentDomain(forName: suite) }
        let account = home("Account"), copied = home("Copy")
        coordinator.bind(try session())
        try discover([account], using: coordinator)
        let approvedChoice = coordinator.choiceRevision
        let writeGeneration = coordinator.generation

        // Same-account discovery can change the active home's access and command
        // authority while an approved copy is being written.
        try discover([HomeCandidate(graph: account.graph, name: account.name, access: .restricted)],
            using: coordinator)
        XCTAssertNotEqual(coordinator.generation, writeGeneration)
        XCTAssertEqual(coordinator.choiceRevision, approvedChoice)
        try discover([account, copied], using: coordinator)
        XCTAssertEqual(coordinator.choiceRevision, approvedChoice)

        try coordinator.select(account.graph)
        XCTAssertNotEqual(coordinator.choiceRevision, approvedChoice,
            "Reaffirming the same home is a newer explicit choice")
        let reaffirmedChoice = coordinator.choiceRevision
        coordinator.deferSelection()
        XCTAssertNotEqual(coordinator.choiceRevision, reaffirmedChoice)
    }

    func testIncompleteDuplicateRootAndOrphanListPreventAmbiguousSelection() throws {
        let persistence = try PersistenceController(inMemory: true)
        let selected = try NeedService(persistence: persistence).createHousehold()
        let discovery = HomeDiscoveryService(persistence: persistence)
        try persistence.writer.performAndWait {
            let root = Household(context: persistence.writer)
            root.id = selected.householdID
            try persistence.writer.save()
        }
        XCTAssertTrue(try discovery.discover().homes.isEmpty)
        try persistence.writer.performAndWait {
            let roots = try persistence.writer.fetch(Household.fetchRequest())
            for root in roots where root.groceryList == nil { persistence.writer.delete(root) }
            let list = GroceryList(context: persistence.writer)
            list.id = selected.listID
            try persistence.writer.save()
        }
        let result = try discovery.discover()
        XCTAssertTrue(result.homes.isEmpty)
        XCTAssertTrue(result.hasIncompleteRoots)
    }

    func testDiscoverySeesRootCompletedByAnotherContext() throws {
        let persistence = try PersistenceController(inMemory: true)
        let discovery = HomeDiscoveryService(persistence: persistence)
        let rootID = try persistence.writer.performAndWait {
            let root = Household(context: persistence.writer)
            root.id = UUID()
            root.name = "Importing"
            try persistence.writer.save()
            return root.objectID
        }
        XCTAssertTrue(try discovery.discover().homes.isEmpty)
        let replica = persistence.simulationContext()
        try replica.performAndWait {
            let root = try XCTUnwrap(replica.existingObject(with: rootID) as? Household)
            let list = GroceryList(context: replica)
            list.id = UUID()
            list.household = root
            try replica.save()
        }
        let result = try discovery.discover()
        XCTAssertEqual(result.homes.count, 1)
        XCTAssertFalse(result.hasIncompleteRoots)
    }

    func testFiltersRemainSeparatedWhenAccountsHaveSameHouseholdUUID() throws {
        let (_, defaults, suite) = fixture()
        defer { defaults.removePersistentDomain(forName: suite) }
        let graph = home().graph, storeID = UUID()
        let a = ActiveHomeScope(session: try session(), graph: graph)
        let b = ActiveHomeScope(session: try session("B"), graph: graph)
        let navigation = GroceryNavigationState(defaults: defaults)
        navigation.configure(householdID: graph.householdID, activeStoreIDs: [storeID], scopeNamespace: a.preferenceNamespace)
        navigation.selectedStoreID = storeID
        navigation.urgentOnly = true
        navigation.configure(householdID: graph.householdID, activeStoreIDs: [storeID], scopeNamespace: b.preferenceNamespace)
        XCTAssertNil(navigation.selectedStoreID)
        XCTAssertFalse(navigation.urgentOnly)
        navigation.configure(householdID: graph.householdID, activeStoreIDs: [storeID], scopeNamespace: a.preferenceNamespace)
        XCTAssertEqual(navigation.selectedStoreID, storeID)
        XCTAssertTrue(navigation.urgentOnly)
    }

    func testRetiredPresentationCannotWriteThroughCapturedService() throws {
        let persistence = try PersistenceController(inMemory: true)
        let base = NeedService(persistence: persistence)
        let selected = try base.createHousehold()
        let authority = UICommandAuthority()
        let captured = base.scoped(to: authority)
        authority.retire()
        XCTAssertThrowsError(try captured.createStore(name: "Stale", householdID: selected.householdID)) {
            XCTAssertEqual($0 as? UICommandAuthority.Failure, .retired)
        }
        let result = try base.createStore(name: "Current", householdID: selected.householdID)
        try persistence.writer.performAndWait {
            let stores = try persistence.writer.fetch(Store.fetchRequest())
            XCTAssertEqual(stores.map(\.id), [result])
        }
    }

    func testRetiredCheckoutCaptureCannotStartButDurableServiceRemainsUsable() throws {
        struct Provider: ShopperSessionProviding {
            let value: ShopperSession
            func currentSession() throws -> ShopperSession { value }
        }
        let persistence = try PersistenceController(inMemory: true)
        let needs = NeedService(persistence: persistence)
        let selected = try needs.createHousehold()
        let base = PersonalCartService(persistence: persistence, sessionProvider: Provider(value: try session()))
        let needID = try needs.addOneTimeNeed(title: "Milk", householdID: selected.householdID, listID: selected.listID)
        try base.cart(needID: needID, householdID: selected.householdID, listID: selected.listID)
        let authority = UICommandAuthority(), captured = base.scoped(to: authority)
        let entries = try captured.entries(householdID: selected.householdID, listID: selected.listID)
        let token = try captured.prepareCheckout(tokens: entries.map(\.token))
        authority.retire()
        XCTAssertThrowsError(try captured.checkout(token, operationID: token.id)) {
            XCTAssertEqual($0 as? UICommandAuthority.Failure, .retired)
        }
        XCTAssertEqual(try base.entries(householdID: selected.householdID, listID: selected.listID).count, 1)
        XCTAssertTrue(try base.history(householdID: selected.householdID, listID: selected.listID).isEmpty)
        try base.resumePending()
    }

    /// SHOPPING-348: a draft restores only over the values its editor opened with.
    func testDraftRestoresOnlyOverTheValuesItsEditorOpenedWith() throws {
        let (_, defaults, suite) = fixture()
        defer { defaults.removePersistentDomain(forName: suite) }
        let scope = ActiveHomeScope(session: try session(), graph: home().graph)
        let opened = CatalogEditorDraft(itemID: UUID(), name: "Milk", notes: "", categoryID: nil, anyStore: true, storeIDs: [])
        var edited = opened
        edited.notes = "Unsaved notes"
        let store = HomeEditorDraftStore(defaults: defaults)
        try store.save(edited, base: opened, lease: store.open(scope: scope, editor: "catalog.item"))
        try store.save("Child", lease: store.open(scope: scope, editor: "catalog.item.new-store"))

        let relaunched = HomeEditorDraftStore(defaults: defaults)
        XCTAssertEqual(try relaunched.restore(CatalogEditorDraft.self, base: opened,
            lease: relaunched.open(scope: scope, editor: "catalog.item")), edited)
        var changedElsewhere = opened
        changedElsewhere.name = "Oat milk"
        let lease = relaunched.open(scope: scope, editor: "catalog.item")
        XCTAssertNil(try relaunched.restore(CatalogEditorDraft.self, base: changedElsewhere, lease: lease))
        XCTAssertNil(try relaunched.restore(CatalogEditorDraft.self, base: opened, lease: lease), "The stale draft is deleted")
        XCTAssertNil(try relaunched.load(String.self, scope: scope, editor: "catalog.item.new-store"))
        try relaunched.save(changedElsewhere, base: changedElsewhere, lease: lease)
        XCTAssertEqual(try relaunched.restore(CatalogEditorDraft.self, base: changedElsewhere, lease: lease), changedElsewhere,
            "The editor keeps drafting after a stale draft is dropped")
    }

    /// SHOPPING-369: a catalog draft restores only into an editor for the item it records.
    func testCatalogDraftRestoresOnlyIntoItsOwnItem() {
        let milk = UUID(), oatMilk = UUID()
        let switched = CatalogEditorDraft(itemID: oatMilk, name: "Oat milk", notes: "", categoryID: nil, anyStore: true, storeIDs: [])
        XCTAssertFalse(switched.restores(into: milk))
        XCTAssertFalse(switched.restores(into: nil), "A new-item editor never edits an existing item")
        XCTAssertTrue(switched.restores(into: oatMilk))
        var new = switched
        new.itemID = nil
        XCTAssertTrue(new.restores(into: nil))
    }

    /// SHOPPING-370: the device-local home keeps drafts too, separate from every account home.
    func testDeviceLocalHomeKeepsItsOwnDrafts() throws {
        let (_, defaults, suite) = fixture()
        defer { defaults.removePersistentDomain(forName: suite) }
        let householdID = UUID(), listID = UUID()
        let local = try XCTUnwrap(PersistenceSelection(householdID: householdID, listID: listID).draftScope)
        XCTAssertEqual(local.draftNamespace, "local:\(householdID):\(listID)")
        XCTAssertNil(PersistenceSelection(householdID: nil, listID: nil).draftScope)
        let account = ActiveHomeScope(session: try session(), graph: home().graph)
        XCTAssertEqual(PersistenceSelection(householdID: householdID, listID: listID, homeScope: account).draftScope?.draftNamespace,
                       account.preferenceNamespace, "Account homes keep their existing drafts")

        let store = HomeEditorDraftStore(defaults: defaults)
        try store.save("Unsaved", base: "", lease: store.open(scope: local, editor: "grocery.new"))
        let relaunched = HomeEditorDraftStore(defaults: defaults)
        XCTAssertNil(try relaunched.restore(String.self, base: "", lease: relaunched.open(scope: account, editor: "grocery.new")))
        XCTAssertEqual(try relaunched.restore(String.self, base: "", lease: relaunched.open(scope: local, editor: "grocery.new")), "Unsaved")
    }

    func testDraftsWithoutOpenedValuesAreDeletedAtLaunch() throws {
        let (_, defaults, suite) = fixture()
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(Data("\"Old\"".utf8), forKey: "shopping.editorDraft.v1.namespace.store.new")
        defaults.set("kept", forKey: "shopping.other")
        _ = HomeEditorDraftStore(defaults: defaults)
        XCTAssertNil(defaults.object(forKey: "shopping.editorDraft.v1.namespace.store.new"))
        XCTAssertEqual(defaults.string(forKey: "shopping.other"), "kept")
    }

    func testDraftRelaunchPreservesOriginalScopeAndExplicitDiscardOnlyClearsThatDraft() throws {
        let (_, defaults, suite) = fixture()
        defer { defaults.removePersistentDomain(forName: suite) }
        let a = ActiveHomeScope(session: try session(), graph: home().graph)
        let otherHome = ActiveHomeScope(session: try session(), graph: home().graph)
        let b = ActiveHomeScope(session: try session("B"), graph: a.graph)
        let store = HomeEditorDraftStore(defaults: defaults)
        let value = CatalogEditorDraft(itemID: UUID(), name: "Unfinished milk", notes: "Keep these notes",
            categoryID: UUID(), anyStore: false, storeIDs: [UUID()])
        try store.save(value, scope: a, editor: "catalog.new")
        let reopened = HomeEditorDraftStore(defaults: defaults)
        XCTAssertEqual(try reopened.load(CatalogEditorDraft.self, scope: a, editor: "catalog.new"), value)
        XCTAssertNil(try reopened.load(CatalogEditorDraft.self, scope: b, editor: "catalog.new"))
        XCTAssertNil(try reopened.load(CatalogEditorDraft.self, scope: otherHome, editor: "catalog.new"))
        try reopened.save("Other draft", scope: otherHome, editor: "catalog.new")
        reopened.remove(scope: a, editor: "catalog.new")
        XCTAssertNil(try reopened.load(CatalogEditorDraft.self, scope: a, editor: "catalog.new"))
        XCTAssertEqual(try reopened.load(String.self, scope: otherHome, editor: "catalog.new"), "Other draft")
    }

    func testRetirementDuringCommandRollsBackBeforeSave() throws {
        final class RetiringPolicy: PersistencePermissionPolicy {
            var authority: UICommandAuthority?
            func validateChanges(in context: NSManagedObjectContext, controller: PersistenceController) throws {
                authority?.retire()
            }
        }
        let policy = RetiringPolicy()
        let persistence = try PersistenceController(configuration: .local(storeURL: nil, inMemory: true), permissionPolicy: policy)
        let base = NeedService(persistence: persistence)
        let selected = try base.createHousehold()
        let authority = UICommandAuthority()
        policy.authority = authority
        XCTAssertThrowsError(try base.scoped(to: authority).createStore(name: "Uncommitted", householdID: selected.householdID))
        let writer = persistence.writer
        try writer.performAndWait {
            XCTAssertTrue(try writer.fetch(Store.fetchRequest()).isEmpty)
        }
    }

    func testCompletedDraftCannotReappearAndOldCompletionCannotEraseReopenedDraft() throws {
        let (_, defaults, suite) = fixture()
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = HomeEditorDraftStore(defaults: defaults)
        let scope = ActiveHomeScope(session: try session(), graph: home().graph)
        let first = store.open(scope: scope, editor: "store.new")
        try store.save("Old name", lease: first)
        let reopened = store.open(scope: scope, editor: "store.new")
        try store.save("New name", lease: reopened)
        store.finish(first)
        try store.save("Delayed old change", lease: first)
        XCTAssertEqual(try store.load(String.self, scope: scope, editor: "store.new"), "New name")
        store.finish(reopened)
        try store.save("Late change after cancel", lease: reopened)
        XCTAssertNil(try store.load(String.self, scope: scope, editor: "store.new"))
    }

    func testParentCompletionInvalidatesChildrenWithoutTouchingAnotherEditor() throws {
        let (_, defaults, suite) = fixture()
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = HomeEditorDraftStore(defaults: defaults)
        let scope = ActiveHomeScope(session: try session(), graph: home().graph)
        let parent = store.open(scope: scope, editor: "grocery.new")
        let child = store.open(scope: scope, editor: "grocery.new.new-store")
        let other = store.open(scope: scope, editor: "grocery.newer.new-store")
        try store.save("Child", lease: child)
        try store.save("Other", lease: other)
        store.finish(parent)
        try store.save("Delayed child", lease: child)
        XCTAssertNil(try store.load(String.self, scope: scope, editor: "grocery.new.new-store"))
        XCTAssertEqual(try store.load(String.self, scope: scope, editor: "grocery.newer.new-store"), "Other")
    }
}
