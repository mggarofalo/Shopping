import SwiftUI

struct PersistenceRecoveryView: View {
    let error: Error
    let retry: () -> Void
    /// The kept device-local home to offer after an account failure, if any.
    var deviceLocalHomeName: String? = nil
    var openDeviceLocalHome: () -> Void = {}

    var body: some View {
        let presentation = PersistenceRecoveryPresentation(error)
        ScrollView {
            VStack(spacing: 12) {
                Image(systemName: presentation.isAccountFailure
                    ? "exclamationmark.icloud" : "externaldrive.badge.exclamationmark")
                    .font(.largeTitle)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                Text(presentation.title)
                    .font(.title2.bold())
                    .shoppingMultilineText()
                Text(presentation.message)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .shoppingMultilineText()
                    .accessibilityIdentifier("shopping.persistence.description")
                DisclosureGroup {
                    Text(error.localizedDescription)
                        .font(.caption)
                        .shoppingMultilineText()
                        .textSelection(.enabled)
                } label: {
                    Text("Technical details")
                        .shoppingMultilineText()
                }
                Button("Retry", action: retry)
                    .buttonStyle(.borderedProminent)
                    .tint(.groceryAccentFill)
                    .accessibilityIdentifier("shopping.persistence.retry")
                if presentation.isAccountFailure, let deviceLocalHomeName {
                    Button("Open \(deviceLocalHomeName)", action: openDeviceLocalHome)
                        .accessibilityIdentifier("shopping.persistence.openDeviceHome")
                }
            }
            .padding()
            .frame(maxWidth: 560)
        }
        .frame(maxWidth: .infinity)
    }
}

#Preview("Store failure") {
    PersistenceRecoveryView(error: CocoaError(.fileReadUnknown), retry: {})
}

#Preview("Signed out with a kept home") {
    PersistenceRecoveryView(error: ShopperSessionError.noAccount, retry: {},
        deviceLocalHomeName: "Original home")
}
