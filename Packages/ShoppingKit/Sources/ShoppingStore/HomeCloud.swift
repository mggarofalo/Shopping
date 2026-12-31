import Foundation
import ShoppingCore

/// What `HomeState` asks of iCloud. `ShoppingSync` implements it with CloudKit; nothing in
/// this target or in a view knows CloudKit.
public protocol HomeCloud: Sendable {
    /// Finds the Home this iCloud account owns or has joined. `nil`: there is none.
    func locate() async throws(CloudFailure) -> SyncState?
    /// Makes this account's Home, for when `locate` found none.
    func create() async throws(CloudFailure) -> SyncState
    /// Starts syncing the Home at `sync`, and fetches.
    func start(_ sync: SyncState) async
    func stop() async
    /// These records are unsent and on disk: send them. The value says whether the record
    /// is to be deleted.
    func enqueue(_ records: [String: Bool]) async
    /// Fetches the other members' changes now.
    func refresh() async throws(CloudFailure)
    /// Adds a participant who can join with the returned link, once.
    func invite() async throws(CloudFailure) -> Invitation
    /// Takes a participant off the share: an invitation not yet used, or a member.
    func removeParticipant(participantID: String?, userID: String?) async throws(CloudFailure)
    /// Sends what is unsent, then takes this account out of the Home.
    func leave() async throws(CloudFailure)
}

public struct Invitation: Sendable {
    public let participantID: String
    public let url: URL

    public init(participantID: String, url: URL) {
        self.participantID = participantID
        self.url = url
    }
}

/// Why something that needs iCloud did not happen. The same action can be tried again.
public enum CloudFailure: Error, Equatable, Sendable {
    case signedOut
    /// No connection, or iCloud did not answer.
    case unreachable
    /// The invitation was cancelled or has been used by someone else.
    case invitationInvalid
    /// This device is already in a Home, or is not in one.
    case notAllowed
    case failed(String)
}

/// Whether the Home is in iCloud and, when it cannot sync, why.
public enum SyncStatus: Equatable, Sendable {
    /// The Home is on this device only.
    case local
    case ok
    case signedOut
    /// The device is signed in to a different iCloud account than the Home was joined with.
    case otherAccount
    case storageFull
    /// This account was removed from the Home, or the Home is gone.
    case accessLost
}

/// A record to send, read from what is on disk.
public struct Outgoing: Sendable {
    public let name: String
    public let kind: RecordKind
    /// `nil`: delete it.
    public let fields: JSONValue?
    public let tag: Data?

    public init(name: String, kind: RecordKind, fields: JSONValue?, tag: Data?) {
        self.name = name
        self.kind = kind
        self.fields = fields
        self.tag = tag
    }
}

extension HomeState {
    // MARK: - For views

    /// Puts the Home on this device in iCloud under `name`. `creator` is the name the other
    /// members will see for me. An account has one Home: when it already has one, this
    /// device comes to that Home as `findHome` would, and the two names are not used.
    public func createHome(named name: String, creator: String) async throws {
        guard sync == nil, let cloud else { throw CloudFailure.notAllowed }
        _ = try home.named(name, creator: creator)
        let found = try await cloud.locate()
        let location = if let found { found } else { try await cloud.create() }
        // iCloud took a while. The app's own look may have brought this device to the Home
        // the account has, which is all this would do; or an invitation was accepted.
        if sync != nil, found != nil { return }
        guard sync == nil else { throw CloudFailure.notAllowed }
        // The names go onto the Home as it is now, with whatever was added while waiting.
        show(try home.named(name, creator: creator), nil)
        await adopt(location, created: found == nil)
    }

    /// Looks for a Home this iCloud account already has and starts using it. A new device
    /// of someone already in a Home, an iPad or a Watch, needs only this: the app calls it
    /// once iCloud is attached, and `refresh` on every return to the foreground.
    @discardableResult
    public func findHome() async throws(CloudFailure) -> Bool {
        guard sync == nil, let cloud else { return false }
        guard let location = try await cloud.locate() else { return false }
        // iCloud took a while: another call, or an accepted invitation, may have got there first.
        if sync == nil { await adopt(location, created: false) }
        return true
    }

    /// Pull to refresh, and every return to the foreground: fetches the other members'
    /// changes. While the Home is on this device only, looks for the one the account has.
    public func refresh() async throws(CloudFailure) {
        guard sync != nil else {
            try await findHome()
            return
        }
        try await cloud?.refresh()
    }

    /// Invites someone under the name typed for them. The link goes in the share sheet.
    /// Only the owner can: CloudKit lets no other participant change who is on the share.
    public func invite(name: String) async throws -> URL {
        guard sync?.role == .owner, let cloud else { throw CloudFailure.notAllowed }
        _ = try home.applying(.addMember(name: name, participantID: ""), by: me)
        let invitation = try await cloud.invite()
        try run(.addMember(name: name, participantID: invitation.participantID))
        return invitation.url
    }

    /// Removes a member, or cancels an invitation not yet used. Only the owner can.
    public func remove(member: String) async throws {
        guard sync?.role == .owner, member != me, let cloud, let record = home.members[member] else {
            throw CloudFailure.notAllowed
        }
        try await cloud.removeParticipant(participantID: record.participantID, userID: record.userID)
        try run(.removeMember(member: member))
    }

    /// Takes me out of the Home. My cart goes with me; the Home's list stays for the others.
    public func leave() async throws(CloudFailure) {
        guard let sync, sync.role == .member, let cloud else { throw .notAllowed }
        // Reach iCloud before changing anything, so leaving offline changes nothing.
        try await cloud.refresh()
        if let me = sync.me { _ = try? run(.removeMember(member: me)) }
        await waitForSave()
        try await cloud.leave()
        await forget(keepingHome: false, status: .local)
    }

    /// The answer to "Which one are you?".
    public func claim(member: String) {
        guard let sync, sync.me == nil, home.members[member]?.userID == nil else { return }
        settle(home.claiming(member, sync))
    }

    /// Applies my replaced value again, as a new change, and drops the notice.
    public func restore(_ notice: Notice) throws(Refusal) {
        if let overwrite = notice.overwrite { try run(.restore(overwrite)) }
        dismiss(notice)
    }

    public func dismiss(_ notice: Notice) {
        notices.removeAll { $0.id == notice.id }
        save()
    }

    // MARK: - For the sync target

    /// Whether the Home on this device is one in iCloud.
    public var isInCloud: Bool { sync != nil }

    /// My part in the Home in iCloud: only the owner invites and removes, only a member
    /// leaves. `nil` while the Home is on this device only.
    public var role: SyncState.Role? { sync?.role }

    /// Called once, where the app is put together. Syncing starts if the Home is in iCloud.
    public func attach(_ cloud: any HomeCloud) async {
        self.cloud = cloud
        if let sync { await cloud.start(sync) }
    }

    /// This account accepted an invitation to the Home at `location`.
    public func joined(_ location: SyncState) async throws(CloudFailure) {
        guard sync == nil else { throw .notAllowed }
        await adopt(location, created: false)
    }

    /// The unsent records on disk that may be sent: the value says whether the record is
    /// to be deleted.
    public func pending() -> [String: Bool] {
        let unsent = saved.sync?.sendable ?? [:]
        return Dictionary(uniqueKeysWithValues: unsent.map { ($0.key, saved.home.record($0.value.kind, $0.key) == nil) })
    }

    /// The records to send, from what is on disk. A name with nothing unsent is left out.
    public func outgoing(_ names: [String]) -> [Outgoing] {
        guard let sync = saved.sync else { return [] }
        return names.compactMap { name in
            sync.sendable[name].map {
                Outgoing(name: name, kind: $0.kind, fields: saved.home.record($0.kind, name), tag: sync.tags[name])
            }
        }
    }

    /// Server copies arrived: fetched, acknowledged, or returned with a refused save.
    /// Returns once they are on disk, so the engine's state is never saved ahead of them;
    /// `false` when they could not be saved, and so are not in the Home.
    @discardableResult
    public func receive(_ records: [ServerRecord]) async -> Bool {
        guard let current = sync else { return true }
        let merged = home.merging(records, sync: current, undo: undoList.entries)
        sync = merged.sync
        for notice in merged.notices {
            if let mine = notice.overwrite {
                notices.removeAll { $0.overwrite?.recordID == mine.recordID && $0.overwrite?.path == mine.path }
            }
            notices.append(notice)
        }
        show(merged.home, nil)
        save()
        await waitForSave()
        return saved.sync == sync
    }

    /// A fetch brought everything the server holds: place what a device new to the Home brought,
    /// and work out which member I am.
    public func fetchFinished() async {
        guard let sync else { return }
        let arrived = home.arrived(sync)
        if !arrived.added.isEmpty { notices.append(Notice(addedCategories: arrived.added)) }
        let settled = arrived.home.settling(arrived.sync)
        unclaimed = settled.home.memberRows(settled.sync).filter { settled.ask.contains($0.id) }
        settle((settled.home, settled.sync))
        await waitForSave()
    }

    /// The engine's state changed. It is saved with the records fetched before it.
    public func engineState(_ state: Data?) async {
        guard sync != nil, sync?.engine != state else { return }
        sync?.engine = state
        save()
        await waitForSave()
    }

    /// The Home's zone is gone. A member was removed, or left on another device: the Home
    /// goes from this device. For the owner the Home stays, on this device only.
    public func homeGone() async {
        guard let sync else { return }
        await forget(keepingHome: sync.role == .owner, status: sync.role == .owner ? .local : .accessLost)
    }

    public func report(_ status: SyncStatus) {
        if sync != nil, syncStatus != status { syncStatus = status }
    }

    // MARK: - Pieces

    /// `created`: this device has just made the Home, so it holds nothing but what is here.
    private func adopt(_ location: SyncState, created: Bool) async {
        // A Home that was there before, however this device came to it: nothing done on
        // this device before is undone there.
        if !created { undoList = UndoList() }
        sync = home.adopting(location, created: created)
        syncStatus = .ok
        show(home, nil)
        save()
        await waitForSave()
        if let sync { await cloud?.start(sync) }
    }

    /// Takes on who I am. The undo list named the stand-in member's records, so it goes.
    private func settle(_ settled: (home: Home, sync: SyncState)) {
        guard settled.sync != sync || settled.home != home else { return }
        if settled.sync.me != sync?.me {
            undoList = UndoList()
            unclaimed = []
        }
        sync = settled.sync
        show(settled.home, nil)
        save()
    }

    private func forget(keepingHome: Bool, status: SyncStatus) async {
        await cloud?.stop()
        let kept = sync.map(home.detached) ?? home
        sync = nil
        notices = []
        unclaimed = []
        undoList = UndoList()
        syncStatus = status
        show(keepingHome ? kept : Home(name: "Home"), nil)
        save()
        await waitForSave()
    }
}
