import Foundation

/// A member as the member list shows them.
public struct MemberRow: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let isOwner: Bool
    public let isMe: Bool
    /// `false` while invited and not yet joined.
    public let joined: Bool
}

extension Home {
    /// Ties the Home on this device to a Home in iCloud. Nothing local is dropped: every
    /// record is queued to be sent, and where the server already has a record of that
    /// name the merge rule decides. The Home's own name is not queued; `settling` sends
    /// it only when the server turns out to have none. Unless this device has just
    /// `created` the Home, iCloud holds records this device has not seen, and the queue
    /// waits for the first fetch (`arrived`).
    public func adopting(_ sync: SyncState, created: Bool) -> SyncState {
        var state = sync
        var blank = Home(name: name)
        blank.members = [:]
        state.note(blank.changes(to: self))
        if !created { state.joining = true }
        return state
    }

    /// The Home once the first fetch of a device that came to it, by an invitation or as
    /// another device of someone already in it, has brought everything the server holds. Asked whether a joiner's categories are dropped, the owner said: "no, I meant
    /// when merging items use the target category and ignore the source category. new
    /// categories can be added (but with a warning)". A category still unsent is one the
    /// Home lacked: it goes after the Home's own, and `added` names those for the warning.
    /// The rest of the rule is the merge of a record both sides made, in `JSONValue.merged`.
    public func arrived(_ sync: SyncState) -> (home: Home, sync: SyncState, added: [String]) {
        guard sync.joining == true else { return (self, sync, []) }
        var home = self
        var state = sync
        state.joining = nil
        let brought = categories.filter { sync.unsent[$0.key] != nil }.sorted { ($0.value.order, $0.key) < ($1.value.order, $1.key) }
        let first = (categories.filter { sync.unsent[$0.key] == nil }.values.map(\.order).max() ?? -1) + 1
        for (offset, category) in brought.enumerated() { home.categories[category.key]?.order = first + offset }
        state.note(changes(to: home))
        return (home, state, brought.map(\.value.name))
    }

    /// Works out who I am in the Home once a fetch has brought everything the server
    /// holds. In order: the member that already carries my iCloud user; for the owner, a
    /// member made now; the invited member whose participant I joined as; the only member
    /// still invited. Otherwise `ask` lists the members still invited, for "Which one are
    /// you?". The owner also sends the Home's name when the server has none. Once I am
    /// known, my cart lets go of any item that is no longer in the Home.
    public func settling(_ sync: SyncState) -> (home: Home, sync: SyncState, ask: [String]) {
        var state = sync
        if sync.role == .owner, state.tags[Self.recordID] == nil, state.unsent[Self.recordID] == nil {
            state.unsent[Self.recordID] = Unsent(kind: .home, base: nil)
        }
        if let me = state.me {
            // The fetch is complete, so an item my cart holds that is not here is gone.
            var home = self
            for (key, entry) in cart where entry.memberRef == me && items[entry.itemRef] == nil { home.cart[key] = nil }
            state.note(changes(to: home))
            return (home, state, [])
        }
        let invited = members.filter { $0.key != Member.localID && $0.value.userID == nil }.keys.sorted()
        let mine: String? = if let known = members.filter({ $0.value.userID == sync.userID }).keys.min() {
            known
        } else if sync.role == .owner {
            "member-\(sync.userID)"
        } else if let joinedAs = invited.first(where: { members[$0]?.participantID == sync.participantID }), sync.participantID != nil {
            joinedAs
        } else {
            invited.count == 1 ? invited.first : nil
        }
        guard let mine else { return (self, state, invited) }
        let claimed = claiming(mine, state)
        return (claimed.home, claimed.sync, [])
    }

    /// Makes `member` me: it carries my iCloud user from now on, and what the stand-in
    /// member of the device-only Home held (its cart, its purchase stamps) becomes mine.
    public func claiming(_ member: String, _ sync: SyncState) -> (home: Home, sync: SyncState) {
        var home = moving(Member.localID, to: member)
        var state = sync
        var record = home.members[member] ?? Member(name: members[Member.localID]?.name ?? "")
        record.userID = sync.userID
        home.members[member] = record
        state.me = member
        state.note(changes(to: home))
        return (home, state)
    }

    /// The Home as one that is on this device only again: my member becomes the stand-in,
    /// so my cart is still mine. Everything else stays.
    public func detached(from sync: SyncState) -> Home {
        guard let me = sync.me, let mine = members[me] else { return self }
        var home = moving(me, to: Member.localID)
        home.members[Member.localID] = Member(name: mine.name)
        return home
    }

    /// Hands one member's cart and purchase stamps to another, and drops the first.
    private func moving(_ old: String, to new: String) -> Home {
        var home = self
        home.members[old] = nil
        for (key, entry) in cart where entry.memberRef == old {
            home.cart[key] = nil
            let moved = CartEntry.id(item: entry.itemRef, member: new)
            if home.cart[moved] == nil {
                home.cart[moved] = CartEntry(itemRef: entry.itemRef, memberRef: new, listingID: entry.listingID)
            }
        }
        for (key, item) in items where item.purchasedBy == old { home.items[key]?.purchasedBy = new }
        return home
    }

    /// The members for the member list: the owner first, then by name.
    public func memberRows(_ sync: SyncState?) -> [MemberRow] {
        guard let sync else {
            return members.sorted { $0.key < $1.key }.map {
                MemberRow(id: $0.key, name: $0.value.name, isOwner: $0.key == Member.localID, isMe: $0.key == Member.localID, joined: true)
            }
        }
        let owner = sync.role == .owner ? sync.me : members.first { $0.value.userID == sync.zoneOwner }?.key
        return members.filter { $0.key != Member.localID }.map { id, member in
            MemberRow(id: id, name: member.name, isOwner: id == owner, isMe: id == sync.me, joined: member.userID != nil)
        }.sorted { ($0.isOwner ? 0 : 1, Names.key($0.name), $0.id) < ($1.isOwner ? 0 : 1, Names.key($1.name), $1.id) }
    }
}
