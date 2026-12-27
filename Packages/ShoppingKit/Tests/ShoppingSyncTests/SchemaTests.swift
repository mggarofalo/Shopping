import CloudKit
import Foundation
import ShoppingCore
import ShoppingStore
import Testing
@testable import ShoppingSync

@Suite("ShoppingSync · records")
struct SchemaTests {
    let zone = CKRecordZone.ID(zoneName: Schema.zoneName, ownerName: CKCurrentUserDefaultName)
    static let repository = URL(filePath: #filePath).appending(path: "../../../../..").standardized

    func id(_ name: String) -> CKRecord.ID { CKRecord.ID(recordName: name, zoneID: zone) }

    /// A Home with one record of every kind and every field set.
    func home() throws -> Home {
        var home = Home(name: "Our house")
        for command: Command in [
            .addEntry(.store, name: "Costco"), .addEntry(.store, name: "Whole Foods"), .addEntry(.category, name: "Dairy"),
            .addEntry(.person, name: "Sam"), .addMember(name: "Alex", participantID: "p-alex"),
            .add(name: "Milk", category: "category-dairy", stores: ["store-costco", "store-whole%20foods"]),
            .editListed(item: "item-milk", ItemEdit(name: "Milk", category: "category-dairy", stores: ["store-costco", "store-whole%20foods"], note: "organic"),
                        ListingEdit(quantity: 2, note: "whole", person: "person-sam")),
            .cart(item: "item-milk"), .checkout, .list(item: "item-milk"), .cart(item: "item-milk"),
            .add(name: "Candles", oneTime: true), .createItem(ItemEdit(name: "Tea")),
        ] {
            home = try home.applying(command, at: Date(timeIntervalSinceReferenceDate: 800_000_000.5)).home
        }
        return home
    }

    func all(_ home: Home) -> [(kind: RecordKind, id: String)] {
        [(.home, Home.recordID)] + home.members.keys.map { (.member, $0) } + home.stores.keys.map { (.store, $0) }
            + home.categories.keys.map { (.category, $0) } + home.people.keys.map { (.person, $0) }
            + home.items.keys.map { (.item, $0) } + home.cart.keys.map { (.cart, $0) }
    }

    @Test("Every record goes to CloudKit and comes back the same")
    func roundTrip() throws {
        let home = try home()
        #expect(all(home).count == 11)
        for (kind, name) in all(home) {
            let fields = try #require(home.record(kind, name))
            let outgoing = Outgoing(name: name, kind: kind, fields: fields, base: nil, tag: nil)
            let record = try #require(Schema.record(for: outgoing, id(name)))
            #expect(record.recordType == Schema.recordType(kind) && Schema.kind(recordName: name) == kind)
            let back = try #require(Schema.serverRecord(record, modifiedBy: "_sam"))
            #expect(back.kind == kind && back.id == name && back.fields == fields, "\(name)")
            #expect(back.modifiedBy == "_sam" && back.tag != nil)
        }
    }

    @Test("An item is stored flat: its listing is five fields, and an item off the list has none of them")
    func itemFields() throws {
        let home = try home()
        let milk = try #require(Schema.record(for: Outgoing(name: "item-milk", kind: .item, fields: home.record(.item, "item-milk"), base: nil, tag: nil), id("item-milk")))
        #expect(Set(milk.allKeys()) == ["name", "categoryRef", "storeRefs", "oneTime", "listingID", "addedAt", "purchasedAt", "purchasedBy", "note"])
        #expect(milk["oneTime"] as? Int == 0 && milk["storeRefs"] as? [String] == ["store-costco", "store-whole%20foods"])
        #expect(milk["addedAt"] as? Date == Date(timeIntervalSinceReferenceDate: 800_000_000.5))
        let tea = try #require(Schema.record(for: Outgoing(name: "item-tea", kind: .item, fields: home.record(.item, "item-tea"), base: nil, tag: nil), id("item-tea")))
        #expect(Set(tea.allKeys()) == ["name", "oneTime"])

        // Listing details that arrive without a listing are not a listing.
        let stray = CKRecord(recordType: "Item", recordID: id("item-jam"))
        stray["name"] = "Jam"
        stray["quantity"] = 3
        let jam = Schema.serverRecord(stray)?.fields
        #expect(jam == .object(["name": .string("Jam"), "storeRefs": .array([]), "note": .string(""), "oneTime": .bool(false)]))
    }

    @Test("With the server's copy in hand, a save writes only the fields changed since")
    func changedFieldsOnly() throws {
        var home = try home()
        let name = "item-milk"
        let base = try #require(home.record(.item, name))
        let saved = try #require(Schema.record(for: Outgoing(name: name, kind: .item, fields: base, base: nil, tag: nil), id(name)))
        let tag = Schema.systemFields(of: saved)

        home = try home.applying(.editListing(item: name, ListingEdit(quantity: 5))).home
        let edit = try #require(Schema.record(for: Outgoing(name: name, kind: .item, fields: home.record(.item, name), base: base, tag: tag), id(name)))
        #expect(edit.changedKeys() == ["quantity"] && edit["quantity"] as? Int == 5 && edit.recordID == saved.recordID)

        // Checking out clears the listing's fields and stamps the purchase.
        home = try home.applying(.checkout).home
        let bought = try #require(Schema.record(for: Outgoing(name: name, kind: .item, fields: home.record(.item, name), base: base, tag: tag), id(name)))
        #expect(Set(bought.changedKeys()) == ["listingID", "addedAt", "listNote", "purchasedAt"])
        #expect(bought["listingID"] == nil)

        #expect(Schema.record(for: Outgoing(name: name, kind: .item, fields: nil, base: base, tag: tag), id(name)) == nil)
    }

    @Test("A deletion says its kind by its name, and the zone's share is not a record of the app's")
    func deletions() {
        let kinds: [String: RecordKind] = [
            "home": .home, "member-1a2b3c4d": .member, "store-costco": .store, "category-dairy": .category,
            "person-sam": .person, "cart-item-milk-member-_sam": .cart, "item-milk": .item, "once-1f2e": .item,
        ]
        for (name, kind) in kinds {
            let deletion = Schema.deletion(id(name))
            #expect(deletion?.kind == kind && deletion?.fields == nil && deletion?.id == name)
        }
        #expect(Schema.deletion(id(CKRecordNameZoneWideShare)) == nil)
        #expect(Schema.serverRecord(CKShare(recordZoneID: zone)) == nil)
    }

    @Test("The names shared with ShoppingCore are CloudKit's")
    func constants() {
        #expect(SyncState.currentUser == CKCurrentUserDefaultName && Schema.homeRecordName == Home.recordID)
        #expect(Schema.containerID == "iCloud.com.mggarofalo.milkandbananas")
    }

    @Test("CloudKit failures are said in the app's terms")
    func failures() {
        #expect(CloudHome.failure(CKError(.networkUnavailable)) == .unreachable)
        #expect(CloudHome.failure(CKError(.notAuthenticated)) == .signedOut)
        #expect(CloudHome.failure(CKError(.unknownItem)) == .invitationInvalid)
        #expect(CloudHome.failure(CloudFailure.notAllowed) == .notAllowed)
    }

    @Test("The schema file and the schema document say what the code writes")
    func schemaFiles() throws {
        let file = try String(contentsOf: Self.repository.appending(path: "cloudkit/schema.ckdb"), encoding: .utf8)
        #expect(file == Schema.schemaFile)
        let document = try String(contentsOf: Self.repository.appending(path: "docs/sync-schema.md"), encoding: .utf8)
        for kind in Schema.kinds {
            for field in Schema.fields(kind) {
                #expect(document.contains("| `\(Schema.recordType(kind)).\(field.key)` | \(field.type.schemaName) |"), "\(Schema.recordType(kind)).\(field.key)")
            }
        }
        let rows = document.split(separator: "\n").count { $0.wholeMatch(of: /\| `[A-Za-z]+\.[A-Za-z]+` \|.*/) != nil }
        #expect(rows == Schema.kinds.map { Schema.fields($0).count }.reduce(0, +))
    }
}
