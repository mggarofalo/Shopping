import Foundation

/// The five offline conflicts from the design's spike list. Phone A is the owner, phone B the member.
/// Each phone taps the same button; the app does that phone's half.
enum Scenario: String, CaseIterable, Identifiable {
    case sameField, differentFields, editVsDelete, purchaseVsQuantity, sameName

    var id: String { rawValue }

    var recordName: String {
        switch self {
        case .sameField: "item-s1-same-field"
        case .differentFields: "item-s2-different-fields"
        case .editVsDelete: "item-s3-edit-vs-delete"
        case .purchaseVsQuantity: "item-s4-purchase-vs-quantity"
        case .sameName: "item-s5-oat-milk"
        }
    }

    var title: String {
        switch self {
        case .sameField: "1 · Same field"
        case .differentFields: "2 · Different fields"
        case .editVsDelete: "3 · Edit against delete"
        case .purchaseVsQuantity: "4 · Purchase against quantity edit"
        case .sameName: "5 · Same name created on both"
        }
    }

    func plan(side: String) -> String {
        switch (self, side) {
        case (.sameField, "A"): "sets quantity to 2"
        case (.sameField, _): "sets quantity to 3"
        case (.differentFields, "A"): "sets quantity to 5"
        case (.differentFields, _): "sets note to \"from B\""
        case (.editVsDelete, "A"): "deletes the item"
        case (.editVsDelete, _): "sets quantity to 7"
        case (.purchaseVsQuantity, "A"): "checks the item out"
        case (.purchaseVsQuantity, _): "sets quantity to 9"
        case (.sameName, "A"): "creates Oat milk, quantity 1, note \"A\""
        case (.sameName, _): "creates Oat milk, quantity 2, note \"B\""
        }
    }

    func edit(side: String, me: String) -> Edit {
        switch (self, side) {
        case (.sameField, "A"): Edit(name: recordName, fields: ["quantity": .int(2)])
        case (.sameField, _): Edit(name: recordName, fields: ["quantity": .int(3)])
        case (.differentFields, "A"): Edit(name: recordName, fields: ["quantity": .int(5)])
        case (.differentFields, _): Edit(name: recordName, fields: ["note": .string("from B")])
        case (.editVsDelete, "A"): .delete(recordName)
        case (.editVsDelete, _): Edit(name: recordName, fields: ["quantity": .int(7)])
        case (.purchaseVsQuantity, "A"): Model.purchase(recordName, by: me)
        case (.purchaseVsQuantity, _): Edit(name: recordName, fields: ["quantity": .int(9)])
        case (.sameName, "A"): Edit(name: recordName, fields: Model.listing("Oat milk", quantity: 1, note: "A"))
        case (.sameName, _): Edit(name: recordName, fields: Model.listing("Oat milk", quantity: 2, note: "B"))
        }
    }
}

extension Model {
    /// Phone A, online: put scenario items 1 to 4 back to quantity 1 and remove item 5.
    func resetScenarios() {
        let edits = Scenario.allCases.map { scenario in
            scenario == .sameName
                ? Edit.delete(scenario.recordName)
                : Edit(name: scenario.recordName, fields: Self.listing(scenario.title, quantity: 1))
        }
        write("SCENARIO reset (side \(side))", edits)
    }

    func runScenario(_ scenario: Scenario) {
        guard let me = file.me else { return }
        write("SCENARIO \(scenario.title): side \(side) \(scenario.plan(side: side))", [scenario.edit(side: side, me: me)])
    }

    /// Writes what this phone now holds for each scenario item, so the two logs can be compared.
    func logScenarioResults() {
        for scenario in Scenario.allCases {
            let state = file.records[scenario.recordName].map { "\($0.summary) unsent=\($0.dirty.sorted())" } ?? "NO RECORD"
            Log.add("result", "side \(side) \(scenario.title): \(state)")
        }
        let oatMilk = file.records.keys.filter { $0.contains("oat-milk") }
        Log.add("result", "side \(side) records named oat-milk: \(oatMilk.count) \(oatMilk)")
    }

    /// 20 edits, one every 3 seconds, each stamped with the time it was made. The other device logs
    /// `lag=` when each arrives; this device logs `ack=` when the server confirms each.
    func runPropagation(sendImmediately: Bool) {
        let name = "item-prop-\(side.lowercased())"
        let side = side
        run("PROPAGATION start from side \(side), 20 edits, sendImmediately=\(sendImmediately)") { store in
            for seq in 1...20 {
                var fields = Model.listing("Propagation \(side)", quantity: seq)
                fields["seq"] = .int(seq)
                fields["sentAt"] = .date(.now)
                Log.add("prop", "edit seq=\(seq)")
                await store.write([Edit(name: name, fields: fields)])
                if sendImmediately { await store.send() }
                try await Task.sleep(for: .seconds(3))
            }
            Log.add("prop", "PROPAGATION done from side \(side)")
        }
    }

    func seed(_ count: Int) {
        let edits = (1...count).map { index in
            Edit(name: String(format: "item-seed-%03d", index), fields: Self.listing(String(format: "Seed item %03d", index)))
        }
        write("SEED \(count) items", edits)
    }

    func deleteSeed() {
        let edits = file.records.keys.filter { $0.hasPrefix("item-seed-") }.map(Edit.delete)
        write("delete \(edits.count) seed items", edits)
    }
}
