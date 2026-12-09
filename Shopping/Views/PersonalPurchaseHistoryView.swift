import SwiftUI

struct PersonalPurchaseHistoryView: View {
    let cart: PersonalCartPresentation
    @Environment(\.shoppingToastCenter) private var toastCenter
    @State private var error: String?
    @State private var pendingRestoreIDs: Set<UUID> = []

    var body: some View {
        List {
            EarlierClearedGroceriesLink(cart: cart)
            if cart.history.isEmpty { Text("No purchases yet").foregroundStyle(.secondary) }
            ForEach(cart.history) { purchase in
                Section {
                    ForEach(purchase.entries) { entry in
                        HStack {
                            Text(entry.title)
                            if purchase.restoredNeedIDs.contains(entry.needID) {
                                Spacer()
                                Text("Undone").foregroundStyle(.secondary)
                            }
                        }
                    }
                    if let status = Self.publicationStatus(purchase.publication) { Text(status).foregroundStyle(.secondary) }
                    if purchase.restored {
                        Text("Purchase undone").foregroundStyle(.secondary)
                    } else {
                        Button("Undo this purchase") { restore(purchase.id) }
                            .disabled(pendingRestoreIDs.contains(purchase.id))
                    }
                } header: { Text(purchase.createdAt, style: .date) }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("My purchases")
        .shoppingToastHost()
        .onAppear { cart.refresh() }
        .alert("Couldn’t undo purchase", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(error ?? "") }
    }

    nonisolated static func publicationStatus(_ publication: PersonalPublicationState) -> String? {
        switch publication {
        case .published: nil
        case .pending, .held: "Saved purchase awaiting home processing"
        case .notSent(let reason, let undoOnly): notSentStatus(reason, undoOnly: undoOnly)
        }
    }

    private nonisolated static func notSentStatus(_ reason: HomeEffectNotSentReason, undoOnly: Bool) -> String {
        let work = undoOnly ? "undo" : "purchase"
        let cause = switch reason {
        case .homeDeleted: "this Home was deleted."
        case .savedWithoutAccess: "this \(work) was saved while you had no access to this Home."
        case .leftHome: "you left this Home after this \(work)."
        case .lostAccess: "you lost access to this Home after this \(work)."
        }
        let prefix = undoOnly ? "Undo not sent" : "Not sent"
        return "\(prefix): \(cause) Your \(work) is kept on this device."
    }

    private func restore(_ id: UUID) {
        guard pendingRestoreIDs.insert(id).inserted else { return }
        Task {
            defer { pendingRestoreIDs.remove(id) }
            do {
                let result = try await cart.restore(checkoutID: id)
                // Transient, like every other undo outcome, so it never outlives the undo it describes.
                let message = CountCopy.personalRestore(restored: result.purchasedCount,
                    unchanged: result.skippedCount, pendingPublication: result.pendingPublication)
                let complete = result.skippedCount == 0 && !result.pendingPublication
                toastCenter?.show(message, severity: complete ? .success : .notice)
            } catch { self.error = error.localizedDescription }
        }
    }
}

#if DEBUG
#Preview { PersonalCartPreviewHost { cart in NavigationStack { PersonalPurchaseHistoryView(cart: cart) } } }
#endif
