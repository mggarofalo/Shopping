import Foundation

/// What a Catalog row may offer for the current grocery list.
enum CatalogRowMembership: Equatable {
    /// Membership has not been read for this item, or could not be read safely.
    case unknown
    /// The item has more than one active grocery entry; Catalog asks the shopper to review them.
    case conflicted
    case onList(CatalogNeedRemovalTarget)
    case notOnList

    var removalTarget: CatalogNeedRemovalTarget? {
        if case .onList(let target) = self { return target }
        return nil
    }
}

/// The membership reads Catalog makes, so tests can count and replace them.
struct CatalogMembershipSource: Sendable {
    /// Every catalog item of the Home, archived or not: a superset of any filtered catalog.
    var catalogItemIDs: @Sendable (_ householdID: UUID) throws -> Set<UUID>
    var memberships: @Sendable (_ itemIDs: Set<UUID>, _ householdID: UUID, _ listID: UUID) throws
        -> [UUID: CatalogListMembership]

    init(catalogItemIDs: @escaping @Sendable (UUID) throws -> Set<UUID>,
         memberships: @escaping @Sendable (Set<UUID>, UUID, UUID) throws -> [UUID: CatalogListMembership]) {
        self.catalogItemIDs = catalogItemIDs
        self.memberships = memberships
    }

    init(service: NeedService) {
        self.init(
            catalogItemIDs: { householdID in
                Set(try service.filteredCatalogItemIDs(
                    householdID: householdID, filter: CatalogItemFilter(), includeArchived: true))
            },
            memberships: { itemIDs, householdID, listID in
                try service.catalogListMembership(itemIDs: itemIDs, householdID: householdID, listID: listID)
            })
    }
}

/// The Home and list Catalog shows, and how a read reaches back to the screen.
struct CatalogMembershipScope {
    let householdID: UUID
    let listID: UUID?
    let source: CatalogMembershipSource
    /// Whether the screen still shows this Home and list.
    let isCurrent: @MainActor () -> Bool
    let report: @MainActor (Error) -> Void

    fileprivate var key: Key { Key(householdID: householdID, listID: listID) }

    fileprivate struct Key: Equatable {
        let householdID: UUID
        let listID: UUID?
    }
}

/// Which catalog items are on the current grocery list, for Catalog's add and remove row actions
/// (SHOPPING-541).
///
/// A store change reads membership for the Home's whole catalog once. Typing and filters only
/// change which of those rows are shown, so they read nothing. Membership is per item, so the
/// value for a shown row equals what a read of only the shown rows would return.
///
/// One item can make the whole-catalog read fail where a read of the shown rows would not
/// (a hidden item with a damaged grocery entry). Then the model reads the shown rows on every
/// change, as Catalog did before, until the next store change tries the whole catalog again.
@MainActor @Observable
final class CatalogMembershipModel {
    /// The items the values below were read for; `nil` when none were.
    private(set) var covered: Set<UUID>?
    private(set) var removalTargets: [UUID: CatalogNeedRemovalTarget] = [:]
    private(set) var conflicts: Set<UUID> = []
    @ObservationIgnored private var key: CatalogMembershipScope.Key?
    @ObservationIgnored private var shown: Set<UUID> = []
    @ObservationIgnored private var catalogReadPending = false
    @ObservationIgnored private var readsShownRows = false
    @ObservationIgnored private let reads = CoalescedRefresh()

    func membership(of itemID: UUID) -> CatalogRowMembership {
        guard covered?.contains(itemID) == true else { return .unknown }
        if conflicts.contains(itemID) { return .conflicted }
        if let target = removalTargets[itemID] { return .onList(target) }
        return .notOnList
    }

    /// Forgets what was read, for a screen with no Home to read.
    func reset() {
        key = nil
        shown = []
        readsShownRows = false
        clear()
    }

    /// The store changed or the screen opened: reread the whole catalog.
    func storeChanged(_ scope: CatalogMembershipScope) {
        enter(scope)
        guard let listID = scope.listID else { return }
        readsShownRows = false
        requestCatalogRead(scope, listID: listID)
    }

    /// The screen now shows `itemIDs`. A text or filter change reads nothing while the whole
    /// catalog's membership covers them.
    func show(_ itemIDs: Set<UUID>, in scope: CatalogMembershipScope) {
        let entered = enter(scope)
        shown = itemIDs
        guard let listID = scope.listID else { return }
        if readsShownRows {
            reads.request { [weak self] in await self?.readShownRows(scope, listID: listID) }
        } else if entered || (!catalogReadPending && covered.map { !itemIDs.isSubset(of: $0) } ?? true) {
            requestCatalogRead(scope, listID: listID)
        }
    }

    /// Another Home or list must never show this list's targets, so entering one clears them.
    @discardableResult
    private func enter(_ scope: CatalogMembershipScope) -> Bool {
        guard scope.key != key else { return false }
        key = scope.key
        shown = []
        readsShownRows = false
        clear()
        return true
    }

    private func isCurrent(_ scope: CatalogMembershipScope) -> Bool {
        key == scope.key && scope.isCurrent()
    }

    private func requestCatalogRead(_ scope: CatalogMembershipScope, listID: UUID) {
        catalogReadPending = true
        reads.request { [weak self] in await self?.readCatalog(scope, listID: listID) }
    }

    private func readCatalog(_ scope: CatalogMembershipScope, listID: UUID) async {
        // Values already shown stay while the read runs: clearing re-rendered every row
        // (SHOPPING-272). Each target carries its revision, so removing one that changed
        // meanwhile is rejected rather than misapplied.
        let source = scope.source
        let householdID = scope.householdID
        do {
            let (itemIDs, memberships) = try await BlockingWriterWork.run {
                let itemIDs = try source.catalogItemIDs(householdID)
                return (itemIDs, try source.memberships(itemIDs, householdID, listID))
            }
            catalogReadPending = false
            guard isCurrent(scope) else { return }
            publish(memberships, covering: itemIDs, householdID: householdID, listID: listID)
            // Rows the catalog read came after this read began; read them as before.
            if !shown.isSubset(of: itemIDs) { await readShownRows(scope, listID: listID) }
        } catch {
            catalogReadPending = false
            guard isCurrent(scope) else { return }
            readsShownRows = true
            await readShownRows(scope, listID: listID)
        }
    }

    /// Catalog's read before SHOPPING-541: membership for exactly the rows shown.
    private func readShownRows(_ scope: CatalogMembershipScope, listID: UUID) async {
        let itemIDs = shown
        let source = scope.source
        let householdID = scope.householdID
        // Newly shown items have no targets yet, so a read of other items clears them first.
        if covered != itemIDs { clear() }
        do {
            let memberships = try await BlockingWriterWork.run {
                try source.memberships(itemIDs, householdID, listID)
            }
            guard isCurrent(scope), shown == itemIDs else { return }
            publish(memberships, covering: itemIDs, householdID: householdID, listID: listID)
        } catch {
            guard isCurrent(scope), shown == itemIDs else { return }
            clear()
            // Keep catalog editing available even if grocery membership cannot be read safely.
            scope.report(error)
        }
    }

    private func publish(_ memberships: [UUID: CatalogListMembership], covering itemIDs: Set<UUID>,
                         householdID: UUID, listID: UUID) {
        var targets: [UUID: CatalogNeedRemovalTarget] = [:]
        var conflicts: Set<UUID> = []
        for (itemID, membership) in memberships {
            switch membership {
            case .absent: break
            case .ambiguous: conflicts.insert(itemID)
            case .present(let needID, let revision):
                targets[itemID] = CatalogNeedRemovalTarget(
                    needID: needID, revision: revision, householdID: householdID, listID: listID
                )
            }
        }
        if removalTargets != targets { removalTargets = targets }
        if self.conflicts != conflicts { self.conflicts = conflicts }
        if covered != itemIDs { covered = itemIDs }
    }

    private func clear() {
        if !removalTargets.isEmpty { removalTargets = [:] }
        if !conflicts.isEmpty { conflicts = [] }
        if covered != nil { covered = nil }
    }
}
