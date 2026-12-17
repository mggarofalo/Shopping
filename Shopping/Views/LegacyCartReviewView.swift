import SwiftUI

struct LegacyCartReviewView: View {
    /// Whether the pending entries have been read; a failed read is not an empty review.
    private enum Load {
        case loading
        case loaded([LegacyCartReviewSnapshot])
        case failed(String)
    }

    let cart: PersonalCartPresentation
    @Environment(\.shoppingToastCenter) private var toastCenter
    @State private var load = Load.loading
    @State private var decisionError: String?
    @State private var pendingDecisionIDs: Set<UUID> = []

    var body: some View {
        List {
            Section {
                Text("Claim your old cart entries or discard their cart status.")
            }
            switch load {
            case .loading:
                ProgressView("Loading old cart entries…")
                    .frame(maxWidth: .infinity)
            case .failed(let message):
                Section {
                    Text("Couldn’t load old cart entries")
                    Text(message).foregroundStyle(.secondary)
                    Button("Try again") { Task { await refresh(showingProgress: true) } }
                }
            case .loaded(let entries) where entries.isEmpty:
                Text("No old cart entries to review").foregroundStyle(.secondary)
            case .loaded(let entries):
                ForEach(entries) { entry in
                    Section {
                        Text(entry.title)
                        if let quantity = entry.quantity { Text("Quantity: \(quantity)") }
                        if entry.oneTime { Text("One-time item").foregroundStyle(.secondary) }
                        Button("Claim as mine") { decide(entry, claim: true) }
                            .disabled(pendingDecisionIDs.contains(entry.id))
                        Button("Discard old cart status", role: .destructive) { decide(entry, claim: false) }
                            .disabled(pendingDecisionIDs.contains(entry.id))
                    }
                }
            }
            EarlierClearedGroceriesLink(cart: cart)
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Old cart entries")
        .shoppingToastHost()
        .task { await refresh(showingProgress: true) }
        .alert("Couldn’t update entry", isPresented: Binding(
            get: { decisionError != nil }, set: { if !$0 { decisionError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: { Text(decisionError ?? "") }
    }

    /// A reload after a decision keeps the current rows on screen instead of flashing the progress view.
    private func refresh(showingProgress: Bool = false) async {
        if showingProgress { load = .loading }
        let service = cart.service
        let householdID = cart.householdID
        let listID = cart.listID
        do {
            load = .loaded(try await Task.detached(priority: .userInitiated) {
                try service.pendingLegacyReview(householdID: householdID, listID: listID)
            }.value)
        } catch { load = .failed(error.localizedDescription) }
    }

    private func decide(_ entry: LegacyCartReviewSnapshot, claim: Bool) {
        guard pendingDecisionIDs.insert(entry.id).inserted else { return }
        let service = cart.service
        Task {
            defer { pendingDecisionIDs.remove(entry.id) }
            do {
                try await Task.detached(priority: .userInitiated) {
                    try service.decideLegacyReview(id: entry.id, claim: claim)
                }.value
                toastCenter?.show(claim ? "Claimed as mine" : "Old cart status discarded", severity: .success)
                await refresh()
                cart.refresh()
            } catch {
                decisionError = error.localizedDescription
                // The entry may have been decided elsewhere; show the current pending list.
                await refresh()
            }
        }
    }
}

#if DEBUG
#Preview { PersonalCartPreviewHost { cart in NavigationStack { LegacyCartReviewView(cart: cart) } } }
#endif
