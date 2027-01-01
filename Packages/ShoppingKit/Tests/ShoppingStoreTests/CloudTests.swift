import Foundation
import ShoppingCore
import ShoppingFixtures
import Testing
@testable import ShoppingStore

/// iCloud, as far as `HomeState` can tell: it records what it was asked and fails on demand.
actor FakeCloud: HomeCloud {
    private(set) var log: [String] = []
    private(set) var queued: [String: Bool] = [:]
    private var found: SyncState?
    private var failure: CloudFailure?

    func find(_ location: SyncState?) { found = location }
    func fail(_ failure: CloudFailure?) { self.failure = failure }

    private func step(_ name: String) throws(CloudFailure) {
        if let failure { throw failure }
        log.append(name)
    }

    func locate() throws(CloudFailure) -> SyncState? {
        try step("locate")
        return found
    }

    func create() throws(CloudFailure) -> SyncState {
        try step("create")
        return SyncState(role: .owner, zoneOwner: SyncState.currentUser, userID: "_sam")
    }

    func start(_ sync: SyncState) { log.append("start") }
    func stop() { log.append("stop") }

    func enqueue(_ records: [String: Bool]) {
        queued = records
        log.append("enqueue")
    }

    func refresh() throws(CloudFailure) { try step("refresh") }

    func invite() throws(CloudFailure) -> Invitation {
        try step("invite")
        return Invitation(participantID: "p-alex", url: URL(string: "https://example.com/invitation")!)
    }

    func removeParticipant(participantID: String?, userID: String?) throws(CloudFailure) {
        try step("remove \(participantID ?? "nil") \(userID ?? "nil")")
    }

    func leave() throws(CloudFailure) { try step("leave") }
}

@MainActor @Suite("ShoppingStore with iCloud")
struct CloudTests {
    let directory = FileManager.default.temporaryDirectory.appending(path: "shoppingkit-\(UUID().uuidString)")
    let defaults = UserDefaults(suiteName: "shoppingkit-\(UUID().uuidString)")!
    let cloud = FakeCloud()

    func open(attached: Bool = true) async throws -> HomeState {
        let state = HomeState(store: try HomeStore(directory: directory), defaults: defaults)
        if attached { await state.attach(cloud) }
        return state
    }

    /// The owner's phone with the small fixture in iCloud and everything acknowledged.
    func owner() async throws -> HomeState {
        try await HomeStore(directory: directory).save(HomeStore.Contents(home: Fixture.small.home))
        let state = try await open()
        try await state.createHome(named: "Our house", creator: "Sam")
        await state.fetchFinished()
        await acknowledge(state)
        return state
    }

    /// A member's phone that joined as the invited `Alex`.
    func member() async throws -> HomeState {
        let state = try await open()
        try await state.joined(SyncState(role: .member, zoneOwner: "_sam", userID: "_alex", participantID: "p-alex"))
        await state.receive([
            server(.home, Home.recordID, ["name": .string("Our house")]),
            server(.member, "member-_sam", ["name": .string("Sam"), "userID": .string("_sam")]),
            server(.member, "member-1", ["name": .string("Alex"), "participantID": .string("p-alex")]),
            server(.item, "item-milk", ["name": .string("Milk"), "listing": .object(["id": .string("l1"), "addedAt": .number(1)])]),
        ])
        await state.fetchFinished()
        await acknowledge(state, as: "_alex")
        return state
    }

    func server(_ kind: RecordKind, _ id: String, _ fields: [String: JSONValue], by user: String = "_sam") -> ServerRecord {
        ServerRecord(kind: kind, id: id, fields: .object(fields), tag: Data(), modifiedBy: user)
    }

    /// The server takes everything unsent as it is.
    func acknowledge(_ state: HomeState, as user: String = "_sam", tagSize: Int = 0) async {
        await state.waitForSave()
        let sent = state.outgoing(Array(state.pending().keys))
        await state.receive(sent.map {
            ServerRecord(kind: $0.kind, id: $0.name, fields: $0.fields, tag: Data(count: tagSize), acknowledged: true)
        })
    }

    /// `Resources/home-before-sync.json` is the small fixture after three changes, exactly as
    /// the build before the sync core wrote it (commit 0a50530): no `sync`, no `notices`, and
    /// the two dates that have since been removed from a listing and a cart entry.
    @Test("A Home file written before the app could share opens as it was, and nothing is sent")
    func fileFromBeforeSync() async throws {
        let old = try #require(Bundle.module.url(forResource: "home-before-sync", withExtension: "json", subdirectory: "Resources"))
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: old, to: directory.appending(path: "home.json"))
        let state = try await open()
        #expect(state.syncStatus == .local && state.role == nil && state.pending().isEmpty)
        #expect(state.home.name == "Our house" && state.home.items.count == 7)
        #expect(state.cart.sections.flatMap(\.rows).map(\.name) == ["Milk"])
        #expect(state.home.items["item-apples"]?.listing?.quantity == 4)
        #expect(state.undoTitle == "Edit Apples")

        // The undo list it carried still works, old fields and all.
        state.undo()
        state.undo()
        state.undo()
        #expect(state.home.items["item-apples"]?.listing?.quantity == 6)
        #expect(state.home.items["item-oat%20milk"] == nil && state.cart.total == 0)
        try state.run(.add(name: "Tea"))
        await state.waitForSave()
        #expect(await cloud.log.isEmpty, "Nothing reaches iCloud until the shopper creates or joins a Home.")

        let reopened = try await open(attached: false)
        #expect(reopened.home == state.home && reopened.syncStatus == .local)
    }

    @Test("Without iCloud attached the app is as before: nothing is tracked and nothing can be shared")
    func localOnly() async throws {
        let state = try await open(attached: false)
        try state.run(.add(name: "Milk"))
        await state.waitForSave()
        #expect(state.syncStatus == .local && state.pending().isEmpty && state.me == Member.localID)
        #expect(state.members.map(\.isMe) == [true])
        await #expect(throws: CloudFailure.notAllowed) { try await state.createHome(named: "Ours", creator: "Sam") }
        #expect(try await state.findHome() == false)
        try await state.refresh()
    }

    @Test("watch · Needs a Home from the iPhone: the owner's Watch finds the Home, once, and its cart is the owner's")
    func watchFindsTheOwnersHome() async throws {
        let state = try await open()
        #expect(try await state.findHome() == false && state.role == nil)
        #expect(!FileManager.default.fileExists(atPath: directory.appending(path: "home.json").path), "Looking writes nothing.")

        // The Home is made on the iPhone. Two activations of the Watch app overlap.
        await cloud.find(SyncState(role: .owner, zoneOwner: SyncState.currentUser, userID: "_sam"))
        async let first = state.findHome()
        async let second = state.findHome()
        let found = try await (first, second)
        #expect(found == (true, true))
        #expect(state.role == .owner && state.syncStatus == .ok)
        #expect(await cloud.log.filter { $0 == "start" }.count == 1, "The Home is adopted once.")

        await state.receive([
            server(.home, Home.recordID, ["name": .string("Our house")]),
            server(.member, "member-_sam", ["name": .string("Sam"), "userID": .string("_sam")]),
            server(.item, "item-milk", ["name": .string("Milk"), "listing": .object(["id": .string("l1")])]),
            server(.cart, "cart-item-milk-member-_sam", [
                "itemRef": .string("item-milk"), "memberRef": .string("member-_sam"), "listingID": .string("l1"),
            ]),
        ])
        await state.fetchFinished()
        #expect(state.me == "member-_sam" && state.unclaimed.isEmpty && state.home.name == "Our house")
        #expect(state.cart.sections.flatMap(\.rows).map(\.name) == ["Milk"], "The cart made on the iPhone is mine on the Watch.")
        #expect(state.pending().isEmpty, "A Watch with nothing of its own sends nothing.")

        let reopened = try await open()
        #expect(reopened.role == .owner && reopened.me == "member-_sam" && reopened.cart.total == 1)
    }

    @Test("watch · My cart on the Watch: a member's Watch is the member the iPhone settled on, and waits when it has not")
    func watchOfAMember() async throws {
        await cloud.find(SyncState(role: .member, zoneOwner: "_sam", userID: "_alex"))
        let state = try await open()
        #expect(try await state.findHome() && state.role == .member)
        let home = [
            server(.home, Home.recordID, ["name": .string("Our house")]),
            server(.member, "member-_sam", ["name": .string("Sam"), "userID": .string("_sam")]),
            server(.member, "member-1", ["name": .string("Alex"), "participantID": .string("p-alex")]),
            server(.member, "member-2", ["name": .string("Robin"), "participantID": .string("p-robin")]),
            server(.item, "item-milk", ["name": .string("Milk"), "listing": .object(["id": .string("l1")])]),
        ]
        await state.receive(home)
        await state.fetchFinished()
        // The iPhone is still asking "Which one are you?". The Watch shows the list and claims nobody.
        #expect(state.me == Member.localID && state.unclaimed.count == 2 && state.pending().isEmpty)
        #expect(state.list.sections.flatMap(\.rows).map(\.name) == ["Milk"])
        try state.run(.cart(item: "item-milk"))

        // Answered on the iPhone: the member now carries my iCloud user.
        await state.receive([server(.member, "member-1", ["name": .string("Alex"), "participantID": .string("p-alex"), "userID": .string("_alex")], by: "_alex")])
        await state.fetchFinished()
        #expect(state.me == "member-1" && state.unclaimed.isEmpty)
        #expect(state.cart.sections.flatMap(\.rows).map(\.name) == ["Milk"], "What I carted while waiting is mine.")
        #expect(state.pending().keys.sorted() == ["cart-item-milk-member-1"])
    }

    /// The Home the owner's first phone made, as a fetch brings it.
    var ourHouse: [ServerRecord] {
        [
            server(.home, Home.recordID, ["name": .string("Our house")]),
            server(.member, "member-_sam", ["name": .string("Sam"), "userID": .string("_sam")]),
            server(.category, "category-produce", ["name": .string("Produce"), "order": .number(0)]),
            server(.category, "category-dairy", ["name": .string("Dairy"), "order": .number(1)]),
            server(.item, "item-milk", [
                "name": .string("Milk"), "categoryRef": .string("category-dairy"), "listing": .object(["id": .string("l1")]),
            ]),
        ]
    }

    static let ownersHome = SyncState(role: .owner, zoneOwner: SyncState.currentUser, userID: "_sam")

    /// He asked: "why aren't my list and catalog syncing to my ipad?"
    @Test("home-sharing · A device finds the Home my account is in: the owner's second device shows it, as the member the account is")
    func secondDeviceOfTheOwner() async throws {
        await cloud.find(Self.ownersHome)
        let state = try await open()
        #expect(state.role == nil, "Attaching iCloud looks for nothing: the app does, after the first frame.")
        try await state.refresh()
        #expect(state.role == .owner && state.syncStatus == .ok)
        await state.receive(ourHouse)
        await state.fetchFinished()
        #expect(state.home.name == "Our house" && state.list.sections.flatMap(\.rows).map(\.name) == ["Milk"])
        #expect(state.me == "member-_sam" && state.unclaimed.isEmpty)
        #expect(state.members.map(\.name) == ["Sam"] && state.members.first.map { $0.isMe && $0.isOwner } == true)
        await state.waitForSave()
        #expect(state.pending().isEmpty && state.notices.isEmpty, "A device with nothing of its own sends nothing.")
        #expect(await cloud.log.filter { $0 != "enqueue" } == ["locate", "start"], "The Home is looked for once, and nothing is made.")

        // From now on a return to the foreground fetches.
        try await state.refresh()
        #expect(await cloud.log.last == "refresh")
    }

    @Test("home-sharing · A device finds the Home my account is in: a member's second device is that member, and is not asked")
    func secondDeviceOfAMember() async throws {
        await cloud.find(SyncState(role: .member, zoneOwner: "_sam", userID: "_alex"))
        let state = try await open()
        try state.run(.add(name: "Tea"))
        try state.run(.cart(item: "item-tea"))
        #expect(try await state.findHome() && state.role == .member)
        await state.receive(ourHouse + [
            server(.member, "member-1", ["name": .string("Alex"), "participantID": .string("p-alex"), "userID": .string("_alex")], by: "_alex"),
            server(.member, "member-2", ["name": .string("Robin"), "participantID": .string("p-robin")]),
        ])
        await state.fetchFinished()
        #expect(state.me == "member-1" && state.unclaimed.isEmpty, "Robin is still invited, and nothing is asked.")
        #expect(state.cart.sections.flatMap(\.rows).map(\.name) == ["Tea"], "What was in the cart on this device is in mine.")
    }

    @Test("home-sharing · Finding keeps what the device held: it is added as a joiner's is, on the owner's own device too")
    func secondDeviceWithAList() async throws {
        let state = try await open()
        try state.run(.addEntry(.category, name: "Pantry"))
        try state.run(.add(name: "Milk", category: "category-pantry"))
        try state.run(.add(name: "Tea", category: "category-pantry"))
        try state.run(.cart(item: "item-tea"))
        await cloud.find(Self.ownersHome)
        try await state.refresh()
        #expect(state.role == .owner && state.list.total == 1 && state.cart.total == 1, "The device's rows stay while the Home is fetched.")
        await state.waitForSave()
        #expect(state.pending().isEmpty, "Nothing is sent before the Home has been fetched.")
        #expect(state.undoTitle == nil, "Nothing done here before the Home is undone in it.")

        await state.receive(ourHouse)
        await state.fetchFinished()
        #expect(state.home.items.count == 2 && state.home.items["item-milk"]?.categoryRef == "category-dairy", "Milk is one item, in the Home's category.")
        #expect(state.home.items["item-tea"]?.categoryRef == "category-pantry", "An item only this device had keeps its category.")
        #expect(state.categories.map(\.name) == ["Produce", "Dairy", "Pantry"], "A category the Home lacked goes after its own.")
        #expect(state.notices.map(\.addedCategories) == [["Pantry"]])
        #expect(state.me == "member-_sam" && state.cart.sections.flatMap(\.rows).map(\.name) == ["Tea"])
        await state.waitForSave()
        let pending = state.pending()
        #expect(Set(pending.keys) == ["category-pantry", "item-tea", "cart-item-tea-member-_sam"], "Only what the Home lacked is sent.")
        #expect(await cloud.queued == pending)
    }

    @Test("home-sharing · Looking for my Home is silent: with none, signed out or offline nothing changes, and the next return finds it")
    func nothingToFind() async throws {
        let state = try await open()
        try state.run(.add(name: "Milk"))
        await state.waitForSave()
        let before = try Data(contentsOf: directory.appending(path: "home.json"))
        try await state.refresh()
        #expect(try await state.findHome() == false)
        for failure in [CloudFailure.signedOut, .unreachable] {
            await cloud.fail(failure)
            // The app drops this error: nothing says it.
            await #expect(throws: failure) { try await state.refresh() }
        }
        #expect(state.role == nil && state.syncStatus == .local && state.saveError == nil && state.list.total == 1)
        #expect(try Data(contentsOf: directory.appending(path: "home.json")) == before, "Looking writes nothing.")
        #expect(await cloud.log == ["locate", "locate"])
        #expect(await cloud.queued.isEmpty)

        await cloud.fail(nil)
        await cloud.find(Self.ownersHome)
        try await state.refresh()
        #expect(state.role == .owner && state.list.total == 1)
    }

    @Test("home-sharing · Creating never makes a second Home: Create on a second device joins the Home the account has")
    func createOnASecondDevice() async throws {
        let state = try await open()
        try state.run(.addEntry(.category, name: "Pantry"))
        try state.run(.add(name: "Tea", category: "category-pantry"))
        await cloud.find(Self.ownersHome)
        try await state.createHome(named: "Mine", creator: "Sammy")
        #expect(state.role == .owner)
        #expect(await !cloud.log.contains("create"), "No Home is made.")
        await state.waitForSave()
        #expect(state.pending().isEmpty, "Nothing is sent before the Home has been fetched.")

        await state.receive(ourHouse)
        await state.fetchFinished()
        #expect(state.home.name == "Our house" && state.members.map(\.name) == ["Sam"] && state.me == "member-_sam")
        #expect(state.categories.map(\.name) == ["Produce", "Dairy", "Pantry"] && state.notices.map(\.addedCategories) == [["Pantry"]])
        await state.waitForSave()
        #expect(Set(state.pending().keys) == ["category-pantry", "item-tea"], "Neither the typed Home name nor the typed member is sent.")
    }

    @Test("home-sharing · Creating never makes a second Home: Create while the app is still looking is not an error")
    func createWhileLooking() async throws {
        await cloud.find(Self.ownersHome)
        let state = try await open()
        async let looked = state.findHome()
        async let created: Void = state.createHome(named: "Mine", creator: "Sammy")
        _ = try await (looked, created)
        #expect(state.role == .owner)
        #expect(await cloud.log.filter { $0 == "start" }.count == 1, "The Home is adopted once.")
    }

    @Test("home-sharing · Create a Home: the list already on the phone becomes the Home's, and is sent")
    func create() async throws {
        let local = Fixture.small.home
        try await HomeStore(directory: directory).save(HomeStore.Contents(home: local))
        let state = try await open()
        try state.run(.add(name: "Brand new"))
        try await state.createHome(named: "Our house", creator: "Sam")
        #expect(state.home.name == "Our house" && state.home.items.count == local.items.count + 1)
        #expect(state.syncStatus == .ok && state.list.sections.flatMap(\.rows).contains { $0.name == "Brand new" })
        await state.fetchFinished()
        await state.waitForSave()
        #expect(state.me == "member-_sam" && state.members.first.map { $0.isOwner && $0.isMe && $0.name == "Sam" } == true)
        #expect(state.cart.total == Fixture.small.home.cartContent().total)
        let queued = await cloud.queued
        #expect(queued.count == state.pending().count && queued["item-brand%20new"] == false && queued[Home.recordID] == false)
        let log = await cloud.log
        #expect(log.first == "locate" && log.contains("start"))

        // Force-quit before anything is sent: the next launch still knows what to send.
        let reopened = try await open()
        #expect(reopened.home == state.home && reopened.pending() == state.pending() && reopened.me == "member-_sam")
        #expect(await cloud.log.last == "start")
    }

    @Test("home-sharing · Failures can be retried: creating with no connection leaves the Home on the phone as it was")
    func createFails() async throws {
        let state = try await open()
        try state.run(.add(name: "Milk"))
        await cloud.fail(.unreachable)
        await #expect(throws: CloudFailure.unreachable) { try await state.createHome(named: "Ours", creator: "Sam") }
        #expect(state.syncStatus == .local && state.home.name == "Home" && state.list.total == 1)
        await cloud.fail(nil)
        try await state.createHome(named: "Ours", creator: "Sam")
        #expect(state.syncStatus == .ok && state.list.total == 1)
    }

    @Test("sync · Offline changes are kept and sent: a change is queued once it is on disk, and survives a relaunch")
    func offlineChange() async throws {
        let state = try await owner()
        #expect(state.pending().isEmpty)
        try state.run(.add(name: "Oat milk"))
        #expect(state.pending().isEmpty)
        await state.waitForSave()
        #expect(await cloud.queued == ["item-oat%20milk": false])
        let reopened = try await open()
        #expect(reopened.pending() == ["item-oat%20milk": false])
        #expect(reopened.outgoing(["item-oat%20milk", "item-nothing"]).map(\.name) == ["item-oat%20milk"])

        try reopened.run(.deleteItem(item: "item-oat%20milk"))
        await reopened.waitForSave()
        #expect(reopened.pending().isEmpty)
    }

    @Test("undo-and-restore · A change that cannot be saved is undone, and is never sent")
    func rolledBackChangeIsNotSent() async throws {
        let state = try await owner()
        let before = await cloud.log.count
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: directory.path)
        try state.run(.add(name: "Oat milk"))
        await state.waitForSave()
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: directory.path)
        #expect(state.saveError != nil && state.pending().isEmpty && state.outgoing(["item-oat%20milk"]).isEmpty)
        #expect(await cloud.log.count == before)
    }

    @Test("undo-and-restore · Notice when my change was replaced: it stays through a relaunch, and Restore applies mine again")
    func notice() async throws {
        let state = try await owner()
        let milk = try #require(try state.run(.add(name: "Milk")))
        try state.run(.editListing(item: milk, ListingEdit(quantity: 3)))
        await acknowledge(state)
        var theirs = try #require(state.home.record(.item, milk))
        if case .object(var fields) = theirs, case .object(var listing)? = fields["listing"] {
            listing["quantity"] = .number(1)
            fields["listing"] = .object(listing)
            theirs = .object(fields)
        }
        await state.receive([ServerRecord(kind: .item, id: milk, fields: theirs, tag: Data(), modifiedBy: "_alex")])
        #expect(state.home.items[milk]?.listing?.quantity == 1 && state.notices.count == 1)

        let reopened = try await open()
        let notice = try #require(reopened.notices.first)
        #expect(notice.overwrite?.path == ["listing", "quantity"])
        try reopened.restore(notice)
        await reopened.waitForSave()
        #expect(reopened.home.items[milk]?.listing?.quantity == 3 && reopened.notices.isEmpty)
        #expect(reopened.pending() == [milk: false])
        #expect(try await open().notices.isEmpty)
    }

    @Test("home-sharing · Invite by name and link: the typed name is listed as not yet joined")
    func invite() async throws {
        let state = try await owner()
        let url = try await state.invite(name: "Alex")
        #expect(url.absoluteString == "https://example.com/invitation")
        #expect(state.members.map(\.name) == ["Sam", "Alex"] && state.members.map(\.joined) == [true, false])
        await state.waitForSave()
        #expect(state.pending().count == 1)

        // A name that cannot be used is refused before iCloud is asked for a link.
        let asked = await cloud.log.count { $0 == "invite" }
        await #expect(throws: Refusal.nameTaken(existing: "Alex")) { try await state.invite(name: "alex") }
        #expect(await cloud.log.count { $0 == "invite" } == asked)

        await cloud.fail(.unreachable)
        await #expect(throws: CloudFailure.unreachable) { try await state.invite(name: "Robin") }
        #expect(state.members.count == 2)
    }

    @Test("Only the owner changes who is in the Home, and a Home needs its names")
    func ownerOnly() async throws {
        let member = try await member()
        await #expect(throws: CloudFailure.notAllowed) { try await member.invite(name: "Robin") }
        await #expect(throws: CloudFailure.notAllowed) { try await member.remove(member: "member-_sam") }
        #expect(member.members.count == 2)
        let fresh = HomeState(home: Home(name: "Home"), defaults: defaults)
        await fresh.attach(FakeCloud())
        await #expect(throws: Refusal.emptyName) { try await fresh.createHome(named: " ", creator: "Sam") }
        await #expect(throws: Refusal.emptyName) { try await fresh.createHome(named: "Ours", creator: "") }
        #expect(fresh.syncStatus == .local)
    }

    @Test("home-sharing · Cancel an invitation and Remove a member: the participant goes first, then the member")
    func remove() async throws {
        let state = try await owner()
        _ = try await state.invite(name: "Alex")
        let alex = try #require(state.members.last?.id)
        await cloud.fail(.unreachable)
        await #expect(throws: CloudFailure.unreachable) { try await state.remove(member: alex) }
        #expect(state.members.count == 2)
        await cloud.fail(nil)
        try await state.remove(member: alex)
        #expect(state.members.map(\.name) == ["Sam"])
        #expect(await cloud.log.contains("remove p-alex nil"))
    }

    @Test("home-sharing · Join from a link: the joiner is the invited name and sees the Home's list")
    func join() async throws {
        let state = try await member()
        #expect(state.home.name == "Our house" && state.me == "member-1" && state.unclaimed.isEmpty)
        #expect(state.members.map(\.name) == ["Sam", "Alex"] && state.members.map(\.isOwner) == [true, false])
        #expect(state.members.map(\.joined) == [true, true] && state.list.total == 1)
        try state.run(.cart(item: "item-milk"))
        #expect(state.cart.total == 1 && state.home.cart.keys.first == "cart-item-milk-member-1")
    }

    @Test("home-sharing · Join from a link: with no match the joiner picks from the names still not joined")
    func ask() async throws {
        let state = try await open()
        try state.run(.add(name: "Tea"))
        try state.run(.cart(item: "item-tea"))
        try await state.joined(SyncState(role: .member, zoneOwner: "_sam", userID: "_alex"))
        await state.receive([
            server(.member, "member-_sam", ["name": .string("Sam"), "userID": .string("_sam")]),
            server(.member, "member-1", ["name": .string("Alex"), "participantID": .string("p-alex")]),
            server(.member, "member-2", ["name": .string("Robin"), "participantID": .string("p-robin")]),
        ])
        await state.fetchFinished()
        #expect(state.unclaimed.map(\.name) == ["Alex", "Robin"] && state.me == Member.localID && state.cart.total == 1)
        state.claim(member: "member-2")
        #expect(state.unclaimed.isEmpty && state.me == "member-2" && state.cart.total == 1)
        #expect(state.members.map(\.isMe) == [false, false, true] && state.undoTitle == nil)
    }

    /// The owner: "merge (deduplicate names and merge store arrays, drop their category)", and of
    /// the last part: "no, I meant when merging items use the target category and ignore the
    /// source category. new categories can be added (but with a warning)."
    @Test("home-sharing · Joining keeps what the phone held: one item per name, both sides' stores, the Home's category; the joiner's own item keeps its category")
    func joinerWithAList() async throws {
        let state = try await open()
        for store in ["Aldi", "Costco"] { try state.run(.addEntry(.store, name: store)) }
        for category in ["Fridge", "Pantry"] { try state.run(.addEntry(.category, name: category)) }
        try state.run(.add(name: "Milk", category: "category-fridge", stores: ["store-aldi", "store-costco"]))
        try state.run(.add(name: "Tea", category: "category-fridge", stores: ["store-aldi"]))
        try state.run(.add(name: "Rice", category: "category-pantry"))
        try state.run(.cart(item: "item-tea"))
        try await state.joined(SyncState(role: .member, zoneOwner: "_sam", userID: "_alex"))
        #expect(state.home.categories.count == 2 && state.undoTitle == nil)
        #expect(state.pending().isEmpty, "Nothing is sent before the Home has been fetched.")
        await state.receive([
            server(.member, "member-_sam", ["name": .string("Sam"), "userID": .string("_sam")]),
            server(.member, "member-1", ["name": .string("Alex")]),
            server(.category, "category-dairy", ["name": .string("Dairy"), "order": .number(0)]),
            server(.store, "store-costco", ["name": .string("Costco"), "order": .number(0)]),
            server(.store, "store-whole%20foods", ["name": .string("Whole Foods"), "order": .number(1)]),
            server(.item, "item-milk", [
                "name": .string("Milk"), "categoryRef": .string("category-dairy"),
                "storeRefs": .array([.string("store-costco"), .string("store-whole%20foods")]),
            ]),
            server(.item, "item-rice", ["name": .string("Rice")]),
        ])
        await state.fetchFinished()
        let milk = try #require(state.home.items["item-milk"])
        #expect(state.home.items.count == 3, "Milk is one item.")
        #expect(milk.categoryRef == "category-dairy", "The Home's category stays.")
        #expect(milk.storeRefs == ["store-costco", "store-whole%20foods", "store-aldi"], "The stores of both.")
        #expect(milk.listing != nil, "The joiner had it listed.")
        #expect(state.home.items["item-rice"]?.categoryRef == nil, "The Home's Rice has no category, and that stays.")
        #expect(state.home.items["item-tea"]?.categoryRef == "category-fridge" && state.home.items["item-tea"]?.storeRefs == ["store-aldi"])
        #expect(state.home.stores.keys.sorted() == ["store-aldi", "store-costco", "store-whole%20foods"], "Costco is one store.")
        #expect(state.me == "member-1" && state.cart.total == 1, "Tea is still in my cart.")
        // What goes to the Home: the joiner's store, categories and item, and Milk with its added store.
        await state.waitForSave()
        #expect(Set(state.pending().keys).isSuperset(of: ["store-aldi", "category-fridge", "category-pantry", "item-tea", "item-milk"]))
        #expect(!state.pending().keys.contains("category-dairy"))
    }

    @Test("home-sharing · A joiner's categories are added, and the joiner is told: same name is one category, new ones go after the Home's, one notice until dismissed")
    func joinerWithCategories() async throws {
        let state = try await open()
        for category in ["Bakery", "dairy", "Pets"] { try state.run(.addEntry(.category, name: category)) }
        try state.run(.add(name: "Butter", category: "category-dairy"))
        // However the phone comes to the Home: here the invitation was accepted in iCloud
        // and the app never heard, so Create finds that Home.
        await cloud.find(SyncState(role: .member, zoneOwner: "_sam", userID: "_alex"))
        try await state.createHome(named: "Ours", creator: "Alex")
        #expect(state.role == .member && state.notices.isEmpty)
        await state.receive([
            server(.member, "member-_sam", ["name": .string("Sam"), "userID": .string("_sam")]),
            server(.member, "member-1", ["name": .string("Alex")]),
            server(.category, "category-produce", ["name": .string("Produce"), "order": .number(0)]),
            server(.category, "category-dairy", ["name": .string("Dairy"), "order": .number(1)]),
        ])
        await state.fetchFinished()
        #expect(state.categories.map(\.name) == ["Produce", "Dairy", "Bakery", "Pets"])
        #expect(state.home.items["item-butter"]?.categoryRef == "category-dairy")
        #expect(state.notices.map(\.addedCategories) == [["Bakery", "Pets"]])
        await state.waitForSave()
        #expect(state.pending().keys.filter { $0.hasPrefix("category-") }.sorted() == ["category-bakery", "category-pets"])
        #expect(state.outgoing(["category-bakery"]).first?.fields == .object(["name": .string("Bakery"), "order": .number(2)]))

        // It is said once, and stays through a relaunch until dismissed.
        await acknowledge(state, as: "_alex")
        await state.fetchFinished()
        let reopened = try await open()
        let notice = try #require(reopened.notices.first)
        #expect(reopened.notices.count == 1)
        reopened.dismiss(notice)
        await reopened.waitForSave()
        #expect(try await open().notices.isEmpty)
    }

    @Test("home-sharing · A joiner's categories are added, and the joiner is told: with none added there is no notice")
    func joinerWithNoNewCategory() async throws {
        let state = try await open()
        try state.run(.addEntry(.category, name: "Dairy"))
        try await state.joined(SyncState(role: .member, zoneOwner: "_sam", userID: "_alex"))
        await state.receive([
            server(.member, "member-1", ["name": .string("Alex")]),
            server(.category, "category-dairy", ["name": .string("Dairy"), "order": .number(0)]),
        ])
        await state.fetchFinished()
        #expect(state.notices.isEmpty && state.categories.map(\.name) == ["Dairy"])
    }

    @Test("home-sharing · Leave: my app is back to no Home, and a failure leaves me in it")
    func leave() async throws {
        let state = try await member()
        try state.run(.cart(item: "item-milk"))
        await cloud.fail(.unreachable)
        await #expect(throws: CloudFailure.unreachable) { try await state.leave() }
        await state.waitForSave()
        #expect(state.syncStatus == .ok && state.cart.total == 1 && state.members.count == 2 && state.pending().count == 1)
        await cloud.fail(nil)
        try await state.leave()
        #expect(state.syncStatus == .local && state.home == Home(name: "Home") && state.pending().isEmpty)
        #expect(await cloud.log.suffix(2) == ["leave", "stop"])
        #expect(try await open().home == Home(name: "Home"))
    }

    @Test("home-sharing · Leave is for members: the owner cannot leave")
    func ownerCannotLeave() async throws {
        let state = try await owner()
        await #expect(throws: CloudFailure.notAllowed) { try await state.leave() }
        #expect(state.syncStatus == .ok)
    }

    @Test("home-sharing · Remove a member: the removed member's app stops showing the Home's list")
    func removed() async throws {
        let state = try await member()
        await state.homeGone()
        #expect(state.syncStatus == .accessLost && state.home == Home(name: "Home") && state.notices.isEmpty)
    }

    @Test("When the Home's zone is gone on the owner's phone, the list stays on the phone and is not sent again")
    func ownerZoneGone() async throws {
        let state = try await owner()
        let (items, cart) = (state.home.items.keys.sorted(), state.cart)
        await state.homeGone()
        #expect(state.syncStatus == .local && state.home.items.keys.sorted() == items && state.pending().isEmpty)
        #expect(state.me == Member.localID && state.cart == cart && state.members.contains { $0.isMe && $0.name == "Sam" })
        try state.run(.add(name: "Oat milk"))
        await state.waitForSave()
        #expect(state.pending().isEmpty)
        // It can be put in iCloud again, and everything is sent again.
        try await state.createHome(named: "Our house", creator: "Sam")
        await state.fetchFinished()
        #expect(state.me == "member-_sam" && state.cart == cart && state.pending().count > items.count)
    }

    @Test("sync · Sync trouble is stated plainly: the status follows what iCloud reports, and the data stays")
    func status() async throws {
        let state = try await owner()
        let home = state.home
        for status in [SyncStatus.signedOut, .otherAccount, .storageFull, .ok] {
            state.report(status)
            #expect(state.syncStatus == status && state.home == home)
        }
        await cloud.fail(.unreachable)
        await #expect(throws: CloudFailure.unreachable) { try await state.refresh() }
        #expect(state.home == home)
    }

    @Test("The engine's state is saved with the Home, and comes back at launch")
    func engineState() async throws {
        let state = try await owner()
        await state.engineState(Data([1, 2, 3]))
        #expect(try HomeStore(directory: directory).initial.sync?.engine == Data([1, 2, 3]))
    }

    @Test("responsiveness · Cold launch with a Home in iCloud: the server's bookkeeping for 1,000 items stays cheap")
    func launchCostWithSync() async throws {
        try await HomeStore(directory: directory).save(HomeStore.Contents(home: Fixture.items1000.home))
        let state = try await open()
        try await state.createHome(named: "Our house", creator: "Sam")
        await state.fetchFinished()
        let clock = ContinuousClock()
        func milliseconds(_ duration: Duration) -> Double {
            Double(duration.components.attoseconds) / 1e15 + Double(duration.components.seconds) * 1000
        }
        let sent = state.outgoing(Array(state.pending().keys))
        // 1,700 bytes is what one record's system fields archive to.
        let records = sent.map { ServerRecord(kind: $0.kind, id: $0.name, fields: $0.fields, tag: Data(count: 1_700), acknowledged: true) }
        let pure = clock.measure { _ = state.home.merging(records, sync: state.sync!, undo: []) }
        let merge = await clock.measure { await state.receive(records) }
        #expect(state.pending().isEmpty)
        var reopened = try await open()
        let launch = try (0..<9).map { _ in try clock.measure { reopened = HomeState(store: try HomeStore(directory: directory), defaults: defaults) } }.sorted()[4]
        var number = 0
        let write = try (0..<9).map { _ in
            number += 1
            return try clock.measure { try reopened.run(.add(name: "Brand new item \(number)")) }
        }.sorted()[4]
        let size = try Data(contentsOf: directory.appending(path: "home.json")).count
        print(String(format: "MEASURE items-1000 in iCloud: file %d KB, launch read %.2f ms, write %.2f ms, merging %d fetched records %.2f ms on the main actor, %.2f ms until saved",
                     size / 1024, milliseconds(launch), milliseconds(write), records.count, milliseconds(pure), milliseconds(merge)))
        #expect(milliseconds(launch) < 400)
    }
}
