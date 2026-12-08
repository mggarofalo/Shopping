import Foundation

/// The failure screen's wording. An unusable iCloud account needs account
/// guidance, not the store-failure text, because retrying alone cannot help.
struct PersistenceRecoveryPresentation: Equatable {
    let title: String
    let message: String
    /// True when the account, not a store, caused the failure. Only then may
    /// the screen offer the device-local home, which opens without an account.
    let isAccountFailure: Bool

    private static let unchanged = "Your saved data was left unchanged."

    init(_ error: Error) {
        guard let guidance = Self.accountGuidance(error) else {
            title = "Groceries unavailable"
            message = "\(Self.unchanged) Try opening it again."
            isAccountFailure = false
            return
        }
        title = "iCloud account unavailable"
        message = "\(guidance) \(Self.unchanged)"
        isAccountFailure = true
    }

    /// Identity and binding-cache failures keep the store-failure screen
    /// (shopper-account); they are not fixed by signing in.
    private static func accountGuidance(_ error: Error) -> String? {
        switch error as? ShopperSessionError {
        case .noAccount, .setupRequired: "Sign in to iCloud in iPhone Settings, then try again."
        case .restricted: "This iPhone can’t use its iCloud account."
        case .temporarilyUnavailable: "Your iCloud account is temporarily unavailable. Try again later."
        case .accountChanged: "Your iCloud account changed. Try again to open the current account."
        case .invalidConfiguration, .invalidIdentity, .cacheUnavailable, nil: nil
        }
    }
}
