import Foundation
import Testing
@testable import ShoppingCore

/// A stand-in for the Home in iCloud. It keeps one copy of each record and, like CloudKit,
/// refuses a save made against an older copy and hands back the copy it holds. Dates lose
/// their sub-millisecond part on the way in.
final class Server {
    private(set) var records: [String: (kind: RecordKind, fields: JSONValue, by: String)] = [:]

    /// Sends what the device has unsent, then fetches everything.
    func sync(_ device: inout Device) {
        for _ in 0..<5 where !device.sync.unsent.isEmpty { send(&device) { _ in } }
        fetch(&device)
    }

    /// One round of sends. `meanwhile` runs after the server has taken them and before the
    /// device hears so: a change made while a save is on its way.
    func send(_ device: inout Device, meanwhile: (inout Device) throws -> Void) rethrows {
        var answers: [ServerRecord] = []
        for (id, unsent) in device.sync.unsent.sorted(by: { $0.key < $1.key }) {
            guard records[id]?.fields == unsent.base else {
                answers.append(ServerRecord(kind: unsent.kind, id: id, fields: records[id]?.fields, tag: Data(), modifiedBy: records[id]?.by))
                continue
            }
            records[id] = device.home.record(unsent.kind, id).map { (unsent.kind, Self.rounded($0), device.user) }
            answers.append(ServerRecord(kind: unsent.kind, id: id, fields: records[id]?.fields, tag: Data(), acknowledged: true))
        }
        try meanwhile(&device)
        device.receive(answers)
    }

    func fetch(_ device: inout Device) {
        let gone = device.sync.tags.keys.filter { records[$0] == nil }
        device.receive(
            records.sorted { $0.key < $1.key }.map { ServerRecord(kind: $1.kind, id: $0, fields: $1.fields, tag: Data(), modifiedBy: $1.by) }
                + gone.sorted().map { ServerRecord(kind: device.kind(of: $0), id: $0, fields: nil) }
        )
        device.settle()
    }

    private static func rounded(_ value: JSONValue) -> JSONValue {
        switch value {
        case .number(let number): .number((number * 1000).rounded() / 1000)
        case .object(let fields): .object(fields.mapValues(rounded))
        default: value
        }
    }
}

/// One phone: its Home, what it has not sent, its undo list and its notices.
struct Device {
    var home: Home
    var sync: SyncState
    var undo = UndoList()
    var notices: [Notice] = []
    var ask: [String] = []
    private var counter = 0
    private let prefix: String

    var user: String { sync.userID }
    var me: String { sync.me ?? Member.localID }

    /// The phone that makes the Home from what it holds.
    static func owner(_ home: Home = Home(name: "Our house", localMemberName: "Sam")) -> Device {
        var device = Device(home: home, sync: SyncState(role: .owner, zoneOwner: SyncState.currentUser, userID: "_sam"), prefix: "a")
        device.sync = home.adopting(device.sync, created: true)
        device.settle()
        return device
    }

    /// A phone that joined through the participant `participantID`.
    static func member(user: String = "_alex", participantID: String? = "p-alex", home: Home = Home(name: "Home")) -> Device {
        var device = Device(home: home, sync: SyncState(role: .member, zoneOwner: "_sam", userID: user, participantID: participantID), prefix: user)
        device.sync = home.adopting(device.sync, created: false)
        return device
    }

    private init(home: Home, sync: SyncState, prefix: String) {
        self.home = home
        self.sync = sync
        self.prefix = prefix
    }

    @discardableResult
    mutating func run(_ command: Command, at now: Date = World.day0.addingTimeInterval(0.123456)) throws -> String {
        var next = counter
        let outcome = try home.applying(command, by: me, at: now) {
            next += 1
            return "\(prefix)\(next)"
        }
        counter = next
        home = outcome.home
        if let entry = outcome.undo {
            undo.push(entry)
            sync.note(entry.changes)
        }
        return outcome.subject ?? ""
    }

    mutating func receive(_ records: [ServerRecord]) {
        let merged = home.merging(records, sync: sync, undo: undo.entries)
        (home, sync) = (merged.home, merged.sync)
        notices += merged.notices
    }

    mutating func settle() {
        (home, sync, ask) = home.settling(sync)
    }

    func kind(of id: String) -> RecordKind {
        id.hasPrefix("cart-") ? .cart : id.hasPrefix("member-") ? .member : id.hasPrefix("store-") ? .store : .item
    }

    var listed: [String] { home.listContent(me: me).names }
    var cart: [String] { home.cartContent(me: me).names }
    func item(_ name: String) -> Item? { home.items.values.first { $0.name == name } }
    func cartRow(_ name: String) -> Row? { home.cartContent(me: me).sections.flatMap(\.rows).first { $0.name == name } }
}

/// Sam's phone owns the Home and has invited Alex; Alex's phone has joined. Both are in sync.
struct Household {
    let server = Server()
    var sam = Device.owner()
    var alex = Device.member()

    init(_ setUp: (inout Device) throws -> Void = { _ in }) throws {
        try sam.run(.addMember(name: "Alex", participantID: "p-alex"))
        try setUp(&sam)
        server.sync(&sam)
        server.sync(&alex)
        server.sync(&alex)
        server.sync(&sam)
        sam.undo = UndoList()
    }

    mutating func syncAll() {
        for _ in 0..<2 {
            server.sync(&sam)
            server.sync(&alex)
        }
    }
}

@Suite("sync")
struct SyncTests {
    @Test("Create a Home: the Home on the phone is uploaded whole and nothing local is lost")
    func createUploadsTheLocalHome() throws {
        var world = try World.standard()
        try world.add("Milk", category: World.dairy)
        try world.run(.cart(item: "item-milk"))
        try world.run(.checkout)
        try world.add("Eggs")
        try world.run(.cart(item: "item-eggs"))
        let local = world.home

        var sam = Device.owner(local)
        #expect(sam.me == "member-_sam" && sam.home.members.keys.sorted() == ["member-_sam", World.alex])
        #expect(sam.home.members["member-_sam"]?.userID == "_sam" && sam.home.members["member-_sam"]?.name == "Me")
        #expect(sam.home.items == local.items.mapValues { item in
            var item = item
            if item.purchasedBy == Member.localID { item.purchasedBy = "member-_sam" }
            return item
        })
        #expect(sam.cart == ["Eggs"] && sam.home.items["item-milk"]?.purchasedBy == "member-_sam")
        #expect(sam.sync.unsent.keys.contains(Home.recordID) && !sam.sync.unsent.keys.contains(Member.localID))
        #expect(sam.sync.unsent.count == 1 + 2 + 3 + 2 + 1 + 2 + 1)

        let server = Server()
        server.sync(&sam)
        #expect(sam.sync.unsent.isEmpty && server.records.count == 12)
        #expect(server.records.keys.allSatisfy { !$0.contains(Member.localID) })
    }

    @Test("Join from a link: the joiner becomes the invited name and sees the Home's list")
    func join() throws {
        var house = try Household { try $0.run(.add(name: "Milk")) }
        #expect(house.alex.listed == ["Milk"] && house.alex.home.name == "Our house")
        let rows = house.sam.home.memberRows(house.sam.sync)
        #expect(rows.map(\.name) == ["Sam", "Alex"] && rows.map(\.isOwner) == [true, false])
        #expect(rows.map(\.joined) == [true, true] && rows.map(\.isMe) == [true, false])
        #expect(house.alex.home.memberRows(house.alex.sync).map(\.isMe) == [false, true])
        #expect(house.alex.home.memberRows(house.alex.sync).map(\.isOwner) == [true, false])
        try house.alex.run(.cart(item: "item-milk"))
        house.syncAll()
        #expect(house.sam.home.listContent(me: house.sam.me).sections.flatMap(\.rows).first?.cartedBy == ["Alex"])
    }

    @Test("Which one are you: with two invitations open and no match, the joiner is asked")
    func whichOneAreYou() throws {
        let server = Server()
        var sam = Device.owner()
        try sam.run(.addMember(name: "Alex", participantID: "p-alex"))
        let robin = try sam.run(.addMember(name: "Robin", participantID: "p-robin"))
        server.sync(&sam)
        #expect(sam.home.memberRows(sam.sync).map(\.joined) == [true, false, false])

        var joiner = Device.member(user: "_robin", participantID: nil)
        server.sync(&joiner)
        #expect(joiner.sync.me == nil && joiner.ask.count == 2)
        (joiner.home, joiner.sync) = joiner.home.claiming(robin, joiner.sync)
        server.sync(&joiner)
        server.sync(&sam)
        #expect(sam.home.memberRows(sam.sync).map(\.joined) == [true, false, true])

        // The same person's second device needs no invitation and no question.
        var watch = Device.member(user: "_robin", participantID: nil)
        server.sync(&watch)
        #expect(watch.sync.me == robin && watch.ask.isEmpty)
    }

    @Test("A joiner's own list is merged into the Home, and their cart comes with them")
    func joinerKeepsLocalData() throws {
        var house = try Household { try $0.run(.add(name: "Milk")) }
        var world = World()
        world.home = Home(name: "Home")
        try world.add("Milk")
        try world.add("Tea")
        try world.run(.cart(item: "item-tea"))
        var robin = Device.member(user: "_robin", participantID: "p-robin", home: world.home)
        try house.sam.run(.addMember(name: "Robin", participantID: "p-robin"))
        house.server.sync(&house.sam)
        house.server.sync(&robin)
        house.server.sync(&robin)
        house.syncAll()
        #expect(robin.listed == ["Milk"] && robin.cart == ["Tea"] && house.sam.listed == ["Milk", "Tea"])
        #expect(robin.home.members[Member.localID] == nil && robin.home.cart.keys.allSatisfy { !$0.contains(Member.localID) })
    }

    @Test("Same-named items collapse to one: both add Oat milk offline")
    func sameNameCollapses() throws {
        var house = try Household { try $0.run(.addEntry(.category, name: "Dairy")) }
        try house.sam.run(.add(name: "Oat milk", category: World.dairy))
        try house.alex.run(.add(name: "oat milk"))
        try house.alex.run(.cart(item: "item-oat%20milk"))
        house.syncAll()
        #expect(house.sam.home.items == house.alex.home.items && house.sam.home.items.count == 1)
        // Sam's category survives Alex's blank one, and one listing is left for both.
        #expect(house.sam.item("Oat milk")?.categoryRef == World.dairy)
        #expect(house.sam.listed == ["Oat milk"] && house.alex.cart == ["Oat milk"])
        #expect(house.alex.cartRow("Oat milk")?.alreadyPurchasedBy == nil)
    }

    @Test("Different details both survive: quantity and note")
    func differentDetails() throws {
        var house = try Household { try $0.run(.add(name: "Milk")) }
        try house.sam.run(.editListing(item: "item-milk", ListingEdit(quantity: 3)))
        let theirs = ListingEdit(house.alex.home.items["item-milk"]!.listing!)
        try house.alex.run(.editListing(item: "item-milk", ListingEdit(quantity: theirs.quantity, note: "whole")))
        house.syncAll()
        for device in [house.sam, house.alex] {
            #expect(device.item("Milk")?.listing?.quantity == 3 && device.item("Milk")?.listing?.note == "whole")
            #expect(device.notices.isEmpty && device.sync.unsent.isEmpty)
        }
    }

    @Test("Same detail, later change wins, and the member whose value was replaced can restore it")
    func sameDetail() throws {
        var house = try Household { try $0.run(.add(name: "Milk")) }
        try house.sam.run(.editListing(item: "item-milk", ListingEdit(quantity: 3)))
        try house.alex.run(.editListing(item: "item-milk", ListingEdit(quantity: 1)))
        house.server.sync(&house.sam)
        house.server.sync(&house.alex)
        house.server.sync(&house.sam)
        #expect(house.sam.item("Milk")?.listing?.quantity == 1 && house.alex.item("Milk")?.listing?.quantity == 1)
        #expect(house.alex.notices.isEmpty)
        let notice = try #require(house.sam.notices.first)
        let overwrite = try #require(notice.overwrite)
        #expect(house.sam.notices.count == 1 && overwrite.path == ["listing", "quantity"])
        #expect(notice.by.flatMap { house.sam.home.members[$0]?.name } == "Alex")

        try house.sam.run(.restore(overwrite))
        house.syncAll()
        #expect(house.alex.item("Milk")?.listing?.quantity == 3)
    }

    @Test("No notice when my own other device replaced the value")
    func ownOtherDevice() throws {
        var house = try Household { try $0.run(.add(name: "Milk")) }
        var watch = Device.member(user: "_sam", participantID: nil)
        house.server.sync(&watch)
        #expect(watch.me == house.sam.me)
        try house.sam.run(.editListing(item: "item-milk", ListingEdit(quantity: 3)))
        house.server.sync(&house.sam)
        house.server.sync(&watch)
        try watch.run(.editListing(item: "item-milk", ListingEdit(quantity: 1)))
        house.server.sync(&watch)
        house.server.sync(&house.sam)
        #expect(house.sam.item("Milk")?.listing?.quantity == 1 && house.sam.notices.isEmpty)
    }

    @Test("A purchase is not undone by a stale edit")
    func purchaseBeatsStaleEdit() throws {
        var house = try Household { try $0.run(.add(name: "Milk")) }
        try house.alex.run(.cart(item: "item-milk"))
        try house.alex.run(.checkout)
        try house.sam.run(.editListing(item: "item-milk", ListingEdit(quantity: 3)))
        house.server.sync(&house.alex)
        house.syncAll()
        #expect(house.sam.listed.isEmpty && house.alex.listed.isEmpty && house.sam.sync.unsent.isEmpty)
        #expect(house.sam.notices.isEmpty)
    }

    @Test("An edit to a listing that was bought and listed again does not land on the new listing")
    func editAgainstRelisting() throws {
        var house = try Household { try $0.run(.add(name: "Milk")) }
        try house.sam.run(.editListing(item: "item-milk", ListingEdit(quantity: 3)))
        try house.alex.run(.cart(item: "item-milk"))
        try house.alex.run(.checkout)
        try house.alex.run(.list(item: "item-milk"))
        house.server.sync(&house.alex)
        house.syncAll()
        #expect(house.sam.item("Milk")?.listing?.quantity == nil && house.sam.item("Milk")?.listing == house.alex.item("Milk")?.listing)
        #expect(house.sam.notices.isEmpty)
    }

    @Test("My checkout never removes a newer listing: the item was bought and listed again before mine arrived")
    func checkoutAgainstRelisting() throws {
        var house = try Household { try $0.run(.add(name: "Milk")) }
        try house.sam.run(.cart(item: "item-milk"))
        try house.sam.run(.checkout)
        try house.alex.run(.cart(item: "item-milk"))
        try house.alex.run(.checkout)
        try house.alex.run(.list(item: "item-milk"))
        house.server.sync(&house.alex)
        house.syncAll()
        #expect(house.sam.listed == ["Milk"] && house.alex.listed == ["Milk"])
        #expect(house.sam.item("Milk")?.purchasedBy == house.alex.me)
    }

    @Test("Both phones list the same item offline: one listing is left and neither cart reads as already purchased")
    func bothList() throws {
        var house = try Household { try $0.run(.createItem(ItemEdit(name: "Milk"))) }
        try house.sam.run(.list(item: "item-milk"))
        try house.sam.run(.cart(item: "item-milk"))
        try house.alex.run(.list(item: "item-milk"))
        try house.alex.run(.cart(item: "item-milk"))
        house.syncAll()
        #expect(house.sam.item("Milk")?.listing == house.alex.item("Milk")?.listing)
        #expect(house.sam.cartRow("Milk")?.alreadyPurchasedBy == nil && house.alex.cartRow("Milk")?.alreadyPurchasedBy == nil)
        #expect(house.sam.home.cart == house.alex.home.cart && house.sam.home.cart.count == 2)
    }

    @Test("Already purchased: a partner's checkout leaves my cart entry with the notice")
    func alreadyPurchased() throws {
        var house = try Household { try $0.run(.add(name: "Milk")) }
        try house.sam.run(.cart(item: "item-milk"))
        try house.alex.run(.cart(item: "item-milk"))
        try house.alex.run(.checkout)
        house.server.sync(&house.alex)
        house.syncAll()
        #expect(house.sam.listed.isEmpty && house.sam.cartRow("Milk")?.alreadyPurchasedBy == "Alex")
        #expect(house.sam.home.checkoutCount(me: house.sam.me) == 0)
    }

    @Test("A deleted item stays deleted against a stale listing edit, and comes back when it was renamed or listed")
    func deletionAgainstEdits() throws {
        var house = try Household {
            try $0.run(.add(name: "Milk"))
            try $0.run(.add(name: "Eggs"))
            try $0.run(.createItem(ItemEdit(name: "Tea")))
        }
        try house.sam.run(.deleteItem(item: "item-milk"))
        try house.sam.run(.deleteItem(item: "item-eggs"))
        try house.sam.run(.deleteItem(item: "item-tea"))
        try house.alex.run(.editListing(item: "item-milk", ListingEdit(quantity: 2)))
        try house.alex.run(.editItem(item: "item-eggs", ItemEdit(name: "Brown eggs")))
        try house.alex.run(.cart(item: "item-eggs"))
        try house.alex.run(.list(item: "item-tea"))
        house.syncAll()
        #expect(house.sam.home.items == house.alex.home.items && house.sam.home.cart == house.alex.home.cart)
        #expect(house.sam.home.items.keys.sorted() == ["item-eggs", "item-tea"])
        // The renamed item is back in the catalog, off the list; the one listed since is listed.
        #expect(house.sam.listed == ["Tea"] && house.sam.item("Brown eggs")?.listing == nil)
        // Its cart entry stays, as one whose listing is gone, for Alex to remove.
        #expect(house.alex.cartRow("Brown eggs")?.alreadyPurchasedBy != nil && house.alex.home.checkoutCount(me: house.alex.me) == 0)
    }

    @Test("sync · A deleted item is not brought back by a stale edit: whichever phone syncs first")
    func deletionAgainstListingEitherOrder() throws {
        var house = try Household {
            try $0.run(.createItem(ItemEdit(name: "Tea")))
            try $0.run(.add(name: "Milk"))
            try $0.run(.createItem(ItemEdit(name: "Jam")))
        }
        try house.sam.run(.deleteItem(item: "item-tea"))
        try house.sam.run(.deleteItem(item: "item-milk"))
        try house.sam.run(.deleteItem(item: "item-jam"))
        try house.alex.run(.list(item: "item-tea"))
        try house.alex.run(.editListing(item: "item-milk", ListingEdit(quantity: 2)))
        try house.alex.run(.editItem(item: "item-jam", ItemEdit(name: "Plum jam")))
        house.server.sync(&house.alex)
        house.syncAll()
        #expect(house.sam.home.items == house.alex.home.items && house.sam.home.items.keys.sorted() == ["item-jam", "item-tea"])
        #expect(house.sam.listed == ["Tea"] && house.alex.listed == ["Tea"] && house.sam.item("Plum jam") != nil)
    }

    @Test("A change taken back while its save is on the way stays taken back")
    func changedWhileInFlight() throws {
        var house = try Household { try $0.run(.add(name: "Milk")) }
        try house.sam.run(.cart(item: "item-milk"))
        try house.server.send(&house.sam) { try $0.run(.uncart(item: "item-milk")) }
        #expect(house.sam.cart.isEmpty && !house.sam.sync.unsent.isEmpty)
        house.syncAll()
        #expect(house.sam.cart.isEmpty && house.alex.home.cart.isEmpty)

        try house.sam.run(.cart(item: "item-milk"))
        house.syncAll()
        try house.sam.run(.uncart(item: "item-milk"))
        try house.server.send(&house.sam) { try $0.run(.cart(item: "item-milk")) }
        house.syncAll()
        #expect(house.sam.cart == ["Milk"] && house.alex.home.cart.count == 1)

        try house.sam.run(.editListing(item: "item-milk", ListingEdit(quantity: 3)))
        try house.server.send(&house.sam) { try $0.run(.editListing(item: "item-milk", ListingEdit(note: "whole"))) }
        house.syncAll()
        for device in [house.sam, house.alex] {
            #expect(device.item("Milk")?.listing?.quantity == nil && device.item("Milk")?.listing?.note == "whole")
        }
    }

    @Test("A cart entry that arrives before its item is not taken for one whose item is gone")
    func cartBeforeItsItem() throws {
        var house = try Household { try $0.run(.add(name: "Eggs")) }
        try house.sam.run(.cart(item: "item-eggs"))
        house.server.sync(&house.sam)
        var watch = Device.member(user: "_alex", participantID: nil)
        let entry = try #require(house.sam.home.cart.first)
        watch.receive([ServerRecord(kind: .cart, id: entry.key, fields: house.sam.home.record(.cart, entry.key), tag: Data(), modifiedBy: "_sam")])
        #expect(watch.home.cart.count == 1 && watch.sync.unsent.isEmpty)
        house.server.sync(&watch)
        house.syncAll()
        #expect(house.sam.cart == ["Eggs"] && watch.sync.unsent.isEmpty)
    }

    @Test("A save refused with the copy it was made against is still to send")
    func refusedWithTheSameCopy() throws {
        var house = try Household { try $0.run(.add(name: "Milk")) }
        try house.sam.run(.editListing(item: "item-milk", ListingEdit(quantity: 3)))
        let base = try #require(house.sam.sync.unsent["item-milk"]?.base)
        house.sam.receive([ServerRecord(kind: .item, id: "item-milk", fields: base, tag: Data(), modifiedBy: "_alex")])
        #expect(house.sam.sync.unsent["item-milk"] != nil && house.sam.item("Milk")?.listing?.quantity == 3)
    }

    @Test("My deletion wins over an edit I had not seen")
    func deletionWins() throws {
        var house = try Household { try $0.run(.add(name: "Milk")) }
        try house.alex.run(.editListing(item: "item-milk", ListingEdit(quantity: 2)))
        house.server.sync(&house.alex)
        try house.sam.run(.deleteItem(item: "item-milk"))
        house.syncAll()
        #expect(house.sam.home.items.isEmpty && house.alex.home.items.isEmpty)
    }

    @Test("Removing a member takes their cart, and leaves the list")
    func removeMember() throws {
        var house = try Household { try $0.run(.add(name: "Milk")) }
        try house.alex.run(.cart(item: "item-milk"))
        house.syncAll()
        try house.sam.run(.removeMember(member: house.alex.me))
        house.server.sync(&house.sam)
        #expect(house.sam.listed == ["Milk"] && house.sam.home.cart.isEmpty)
        #expect(house.sam.home.memberRows(house.sam.sync).map(\.name) == ["Sam"])
        #expect(house.server.records.keys.allSatisfy { !$0.hasPrefix("cart-") })
    }

    @Test("A date the server rounds is not sent again for ever")
    func roundedDates() throws {
        var house = try Household()
        try house.sam.run(.add(name: "Milk"))
        try house.sam.run(.cart(item: "item-milk"))
        try house.sam.run(.checkout, at: World.day0.addingTimeInterval(0.000_4))
        house.server.sync(&house.sam)
        #expect(house.sam.sync.unsent.isEmpty)
        #expect(house.sam.item("Milk")?.purchasedAt == World.day0)
    }

    @Test("A change made and taken back leaves nothing to send")
    func changedBack() throws {
        var house = try Household { try $0.run(.add(name: "Milk")) }
        try house.sam.run(.cart(item: "item-milk"))
        try house.sam.run(.uncart(item: "item-milk"))
        try house.sam.run(.editListing(item: "item-milk", ListingEdit(quantity: 2)))
        try house.sam.run(.editListing(item: "item-milk", ListingEdit()))
        #expect(house.sam.sync.unsent.isEmpty)
    }

    @Test("My cart lets go of an item that is gone; another member's entry is theirs to drop")
    func danglingCart() throws {
        var house = try Household { try $0.run(.add(name: "Milk")) }
        try house.sam.run(.deleteItem(item: "item-milk"))
        house.server.sync(&house.sam)
        try house.alex.run(.cart(item: "item-milk"))
        house.syncAll()
        #expect(house.alex.home.cart.isEmpty && house.server.records.keys.allSatisfy { !$0.hasPrefix("cart-") })
    }

    @Test("A record this build cannot read is left alone")
    func unreadableRecord() throws {
        var house = try Household { try $0.run(.add(name: "Milk")) }
        let before = house.sam.home
        house.sam.receive([ServerRecord(kind: .item, id: "item-milk", fields: .object(["quantity": .number(2)]))])
        #expect(house.sam.home == before)
    }

    @Test("A very long item name still gives its cart entry a record name CloudKit takes")
    func cartRecordNameLength() throws {
        var world = World()
        let short = try world.add("Milk")
        let long = try world.add(String(repeating: "é", count: 80))
        #expect(CartEntry.id(item: short, member: "member-_sam") == "cart-item-milk-member-_sam")
        let member = "member-_0123456789abcdef0123456789abcdef"
        let name = CartEntry.id(item: long + "-2f1c9a52-3c1e-4b7e-9d0a-5a8f1e2b3c4d", member: member)
        #expect(long.count > 200 && name.count <= 255 && name.hasPrefix("cart-\(member)-"))
        #expect(CartEntry.id(item: long, member: member).count <= 255)
    }

    @Test("Property: devices converge", arguments: Array(1...40 as ClosedRange<UInt64>))
    func convergence(seed: UInt64) throws {
        var random = SeededGenerator(state: seed)
        var house = try Household {
            for name in ["Milk", "Eggs", "Tea"] { try $0.run(.add(name: name)) }
        }
        let names = ["Milk", "Eggs", "Tea", "Jam"]
        for _ in 0..<12 {
            for _ in 0..<Int.random(in: 1...4, using: &random) {
                let onSam = Bool.random(using: &random)
                let name = names.randomElement(using: &random)!
                let item = "item-\(name.lowercased())"
                let command: Command = switch Int.random(in: 0..<8, using: &random) {
                case 0: .add(name: name)
                case 1: .unlist(item: item)
                case 2: .editListing(item: item, ListingEdit(quantity: Int.random(in: 1...9, using: &random)))
                case 3: .cart(item: item)
                case 4: .checkout
                case 5: .editItem(item: item, ItemEdit(name: name, note: "n\(Int.random(in: 0...2, using: &random))"))
                case 6: .deleteItem(item: item)
                default: .uncart(item: item)
                }
                if onSam { _ = try? house.sam.run(command) } else { _ = try? house.alex.run(command) }
            }
            if Bool.random(using: &random) { house.server.sync(&house.sam) }
            if Bool.random(using: &random) { house.server.sync(&house.alex) }
        }
        house.syncAll()
        house.syncAll()
        #expect(house.sam.home == house.alex.home)
        #expect(house.sam.sync.unsent.isEmpty && house.alex.sync.unsent.isEmpty)
        #expect(house.sam.home.cart.values.allSatisfy { house.sam.home.items[$0.itemRef] != nil })
    }
}
