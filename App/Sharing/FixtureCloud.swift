#if DEBUG
import Foundation
import ShoppingCore
import ShoppingStore

/// Debug builds only: iCloud for a fixture launch, because the simulator has no iCloud
/// account. It keeps nothing and talks to nobody. It plays a household just far enough to
/// drive every sharing screen:
///
/// - Create Home makes this iPhone the owner, and Invite returns a link.
/// - Opening any icloud.com link joins Sam's Home, where `Alex` and `Robin` are invited, so
///   the app has to ask which one I am.
/// - Everything unsent is taken as it is when the Home starts and at each refresh.
/// - A refresh after I changed a listed item plays the other member: the first person
///   still invited joins, and sets that item's quantity to 1.
actor FixtureCloud: JoiningCloud {
    /// `-cloud <mode>`. `offline`: nothing reaches iCloud. `signedOut`: everything works and
    /// the Home then reports that iCloud is signed out.
    enum Mode: String {
        case works, offline, signedOut
    }

    private let state: HomeState
    private let mode: Mode
    private var invitations = 0
    /// The one item handed over to send since the Home started: a change the shopper made.
    private var changed: String?
    private var started = false

    init(state: HomeState, mode: Mode) {
        self.state = state
        self.mode = mode
    }

    private func reach() throws(CloudFailure) {
        if mode == .offline { throw .unreachable }
    }

    func locate() throws(CloudFailure) -> SyncState? {
        try reach()
        return nil
    }

    func create() throws(CloudFailure) -> SyncState {
        try reach()
        return SyncState(role: .owner, zoneOwner: SyncState.currentUser, userID: "_me")
    }

    func start(_ sync: SyncState) async {
        if sync.role == .member {
            await state.receive([
                record(.home, Home.recordID, ["name": .string("Our house")]),
                record(.member, "member-_sam", ["name": .string("Sam"), "userID": .string("_sam")]),
                record(.member, "member-1", ["name": .string("Alex"), "participantID": .string("p-1")]),
                record(.member, "member-2", ["name": .string("Robin"), "participantID": .string("p-2")]),
                record(.item, "item-oat%20milk", ["name": .string("Oat milk"), "listing": .object(["id": .string("l-1")])]),
            ])
        }
        await state.fetchFinished()
        await acknowledge()
        started = true
        if mode == .signedOut { await state.report(.signedOut) }
    }

    func stop() {
        started = false
        changed = nil
    }

    func enqueue(_ records: [String: Bool]) {
        let items = records.keys.filter { $0.hasPrefix("item-") }
        if started, items.count == 1 { changed = items.first }
    }

    /// The server takes everything unsent as it is.
    private func acknowledge() async {
        await state.waitForSave()
        let sent = await state.outgoing(Array(state.pending().keys))
        await state.receive(sent.map {
            ServerRecord(kind: $0.kind, id: $0.name, fields: $0.fields, tag: Data(), acknowledged: true)
        })
    }

    func refresh() async throws(CloudFailure) {
        try reach()
        await acknowledge()
        let home = await state.home
        guard let changed, case .object(var item)? = home.record(.item, changed), case .object(var listing)? = item["listing"] else {
            return await state.fetchFinished()
        }
        self.changed = nil
        var theirs: [ServerRecord] = []
        let invited = home.members.filter { $0.key != Member.localID && $0.value.userID == nil }.min { $0.key < $1.key }
        let user = invited.map { "_\($0.value.name)" } ?? "_someone"
        if let invited, case .object(var member)? = home.record(.member, invited.key) {
            member["userID"] = .string(user)
            theirs.append(record(.member, invited.key, member, by: user))
        }
        listing["quantity"] = .number(1)
        item["listing"] = .object(listing)
        theirs.append(record(.item, changed, item, by: user))
        await state.receive(theirs)
        await state.fetchFinished()
    }

    func invite() throws(CloudFailure) -> Invitation {
        try reach()
        invitations += 1
        return Invitation(participantID: "p-\(invitations)", url: URL(string: "https://www.icloud.com/share/fixture-\(invitations)")!)
    }

    func removeParticipant(participantID: String?, userID: String?) throws(CloudFailure) { try reach() }
    func leave() throws(CloudFailure) { try reach() }

    func accept(_ invitation: OpenedInvitation) async throws(CloudFailure) {
        try reach()
        guard case .link(let link) = invitation, link.host() == "www.icloud.com" else { throw .invitationInvalid }
        try await state.joined(SyncState(role: .member, zoneOwner: "_sam", userID: "_me"))
    }

    private func record(_ kind: RecordKind, _ id: String, _ fields: [String: JSONValue], by user: String = "_sam") -> ServerRecord {
        ServerRecord(kind: kind, id: id, fields: .object(fields), tag: Data(), modifiedBy: user)
    }
}
#endif
