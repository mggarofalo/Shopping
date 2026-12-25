import CloudKit
import Foundation
import Observation

/// What a row shows. Built from the file's records; views never read CloudKit.
struct ItemRow: Identifiable, Sendable {
    var id: String
    var name: String
    var quantity: Int
    var onList: Bool
    var note: String
    var cartedBy: [String]
    var inMyCart: Bool
}

/// The main-actor snapshot the views read, and the actions they call. iPhone and Watch share it.
@MainActor
@Observable
final class Model {
    static let shared = Model()

    private(set) var file: HomeFile
    private(set) var rows: [ItemRow] = []
    private(set) var busy: String?
    var lastError: String?
    @ObservationIgnored private(set) var store: HomeStore!

    private init() {
        // Read the file before the first frame, so known rows never wait on the network.
        file = HomeFile.load()
        rows = Self.makeRows(from: file)
        store = HomeStore(file: file) { file in
            Task { @MainActor in Model.shared.show(file) }
        }
        Log.add("app", "launch: role=\(file.role?.rawValue ?? "none") records=\(file.records.count) me=\(file.me?.prefix(9) ?? "?")")
        Task { await store.start() }
    }

    var side: String {
        file.role == .owner ? "A" : "B"
    }

    private func show(_ file: HomeFile) {
        self.file = file
        rows = Self.makeRows(from: file)
    }

    private static func makeRows(from file: HomeFile) -> [ItemRow] {
        var carts: [String: [String]] = [:]
        for rec in file.records.values where rec.type == "CartEntry" {
            if case .string(let item) = rec.fields["itemRef"], case .string(let member) = rec.fields["memberRef"] {
                carts[item, default: []].append(member)
            }
        }
        return file.records.filter { $0.value.type == "Item" }.map { name, rec in
            var row = ItemRow(id: name, name: name, quantity: 0, onList: false, note: "", cartedBy: carts[name] ?? [], inMyCart: false)
            if case .string(let text) = rec.fields["name"] { row.name = text }
            if case .int(let number) = rec.fields["quantity"] { row.quantity = number }
            if case .int(let flag) = rec.fields["onList"] { row.onList = flag == 1 }
            if case .string(let text) = rec.fields["note"] { row.note = text }
            row.inMyCart = file.me.map(row.cartedBy.contains) ?? false
            return row
        }.sorted { $0.id < $1.id }
    }

    // MARK: Running things

    /// Logs the action, runs it against the store and logs any error. Every button goes through here.
    func run(_ label: String, _ work: @escaping @Sendable (HomeStore) async throws -> Void) {
        Log.add("action", label)
        Task {
            busy = label
            do {
                try await work(store)
            } catch {
                lastError = "\(label): \(error)"
                Log.add("action", "FAILED \(label): \(error)")
            }
            busy = nil
        }
    }

    func write(_ label: String, _ edits: [Edit]) {
        run(label) { await $0.write(edits) }
    }

    func fetch(_ why: String) async {
        Log.add("action", "\(why) fetch")
        await store.fetch(why)
    }

    /// Fetch when the app comes to the front; look for a Home first if this device has none.
    func becameActive() {
        if file.role == nil {
            run("look for a Home") { try await $0.discover() }
        } else {
            Task { await fetch("foreground") }
        }
    }

    // MARK: Item actions

    nonisolated static func recordName(for itemName: String) -> String {
        let folded = itemName.lowercased().map { $0.isLetter || $0.isNumber ? $0 : "-" }
        let parts = String(folded).split(separator: "-", omittingEmptySubsequences: true)
        return "item-" + parts.joined(separator: "-")
    }

    /// The one function that lists an item: it writes every list field fresh.
    nonisolated static func listing(_ name: String, quantity: Int = 1, note: String = "") -> [String: Value?] {
        ["name": .string(name), "onList": .int(1), "quantity": .int(quantity), "note": .string(note),
         "listingID": .string(UUID().uuidString), "purchasedAt": nil, "purchasedBy": nil]
    }

    func add(_ name: String) {
        write("add \"\(name)\"", [Edit(name: Self.recordName(for: name), fields: Self.listing(name))])
    }

    func bump(_ row: ItemRow) {
        write("quantity of \(row.id) → \(row.quantity + 1)", [Edit(name: row.id, fields: ["quantity": .int(row.quantity + 1)])])
    }

    func delete(_ row: ItemRow) {
        write("delete \(row.id)", [.delete(row.id)])
    }

    func toggleCart(_ row: ItemRow) {
        guard let me = file.me else { return }
        let cartName = "cart-\(row.id)-\(me)"
        if row.inMyCart {
            write("uncart \(row.id)", [.delete(cartName)])
        } else {
            write("cart \(row.id)", [Edit(name: cartName, type: "CartEntry", fields: [
                "itemRef": .string(row.id), "memberRef": .string(me), "cartedAt": .date(.now)])])
        }
    }

    /// One batch: mark my carted items purchased and delete my cart entries.
    func checkout() {
        guard let me = file.me else { return }
        let mine = rows.filter(\.inMyCart)
        let edits = mine.flatMap { row in
            [Self.purchase(row.id, by: me), .delete("cart-\(row.id)-\(me)")]
        }
        write("checkout \(mine.count) items", edits)
    }

    nonisolated static func purchase(_ recordName: String, by me: String) -> Edit {
        Edit(name: recordName, fields: ["onList": .int(0), "purchasedAt": .date(.now), "purchasedBy": .string(me)])
    }
}
