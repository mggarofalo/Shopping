import SwiftUI

struct PersonalCheckoutView: View {
    let cart: PersonalCartPresentation
    let token: PersonalCheckoutToken
    /// Called after a successful confirmation, before this sheet dismisses itself.
    var onCheckedOut: () -> Void = {}
    @Environment(\.dismiss) private var dismiss
    @Environment(\.shoppingToastCenter) private var toastCenter
    @Environment(\.hapticFeedback) private var hapticFeedback
    @Environment(\.persistencePresentation) private var presentation
    @State private var acknowledged: Set<UUID> = []
    @State private var error: String?
    @State private var isConfirming = false

    private var requiredAcknowledgements: Set<UUID> {
        Set(token.captures.flatMap { $0.entry.purchaseNotices.map(\.receiptID) })
    }

    var body: some View {
        NavigationStack {
            List {
                Text(CountCopy.items(token.captures.count))
                    .font(.subheadline).foregroundStyle(.secondary)
                ForEach(token.captures, id: \.entry.id) { capture in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(capture.entry.title)
                            Spacer()
                            if let quantity = capture.entry.quantity { Text("\(quantity)") }
                        }
                        ForEach(capture.entry.purchaseNotices, id: \.receiptID) { notice in
                            Toggle(isOn: Binding(
                                get: { acknowledged.contains(notice.receiptID) },
                                set: { if $0 { acknowledged.insert(notice.receiptID) } else { acknowledged.remove(notice.receiptID) } }
                            )) {
                                Text("Already purchased. Buy anyway")
                            }
                        }
                    }
                }
                ForEach(Self.skippedLines(token.skipped ?? []), id: \.self) { line in
                    Text(line)
                        .font(.footnote).foregroundStyle(.secondary)
                        .accessibilityIdentifier("shopping.personalCheckout.skipped")
                }
                Text("Only these captured items will be checked out. Changed items are kept for review.")
                    .font(.footnote).foregroundStyle(.secondary)
                if let error { Text(error).foregroundStyle(.red) }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Check out")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.disabled(isConfirming) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Confirm") { confirm() }
                        .disabled(isConfirming || token.captures.isEmpty || !requiredAcknowledgements.isSubset(of: acknowledged))
                }
            }
            .interactiveDismissDisabled(isConfirming)
        }
    }

    private func confirm() {
        guard !isConfirming, presentation?.isActive != false else { return }
        isConfirming = true
        error = nil
        let capture = token
        let acknowledged = self.acknowledged
        Task {
            defer { isConfirming = false }
            do {
                let result = try await cart.checkout(capture, buyAnywayReceiptIDs: acknowledged)
                guard presentation?.isActive != false else { return }
                let message = CountCopy.personalCheckout(purchased: result.purchasedCount,
                    skipped: result.skippedCount, pendingPublication: result.pendingPublication)
                let complete = result.skippedCount == 0 && !result.pendingPublication
                toastCenter?.show(message, severity: complete ? .success : .notice)
                if result.purchasedCount > 0 { hapticFeedback.play(.success) }
                onCheckedOut()
                dismiss()
            } catch { self.error = error.localizedDescription }
        }
    }

    /// One `Not included` line per reason, in the order reasons first occur, titles in cart order.
    static func skippedLines(_ skipped: [PersonalCheckoutSkip]) -> [String] {
        var reasons: [PersonalCheckoutSkip.Reason] = []
        for skip in skipped where !reasons.contains(skip.reason) { reasons.append(skip.reason) }
        return reasons.map { reason in
            let titles = skipped.filter { $0.reason == reason }.map(\.title).joined(separator: ", ")
            switch reason {
            case .unavailable: return "Not included: \(titles). They're no longer available and stay in your cart."
            case .purchaseRulesNeedReview: return "Not included: \(titles). Their purchase rules need review; they stay in your cart."
            case .notSoldAtStore: return "Not included: \(titles). They can't be bought at this store and stay in your cart."
            }
        }
    }
}

#if DEBUG
#Preview { PersonalCartPreviewHost { cart in if let token = try? cart.service.prepareCheckout(tokens: cart.entries.map(\.token)) { PersonalCheckoutView(cart: cart, token: token) } } }
#endif
