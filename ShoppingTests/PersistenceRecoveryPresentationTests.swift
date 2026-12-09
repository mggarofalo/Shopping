import XCTest
@testable import Shopping

final class PersistenceRecoveryPresentationTests: XCTestCase {
    func testStoreFailureKeepsGenericRecoveryText() {
        let presentation = PersistenceRecoveryPresentation(CocoaError(.fileReadUnknown))
        XCTAssertEqual(presentation.title, "Groceries unavailable")
        XCTAssertEqual(presentation.message, "Your saved data was left unchanged. Try opening it again.")
        XCTAssertFalse(presentation.isAccountFailure)
    }

    func testSignedOutAccountShowsSignInGuidance() {
        let presentation = PersistenceRecoveryPresentation(ShopperSessionError.noAccount)
        XCTAssertEqual(presentation.title, "iCloud account unavailable")
        XCTAssertEqual(presentation.message,
            "Sign in to iCloud in iPhone Settings, then try again. Your saved data was left unchanged.")
        XCTAssertTrue(presentation.isAccountFailure)
    }

    func testRestrictedAccountExplainsTheDevice() {
        XCTAssertEqual(PersistenceRecoveryPresentation(ShopperSessionError.restricted).message,
            "This iPhone can’t use its iCloud account. Your saved data was left unchanged.")
    }

    func testIdentityAndBindingFailuresStayStoreFailures() {
        for error in [ShopperSessionError.invalidIdentity, .cacheUnavailable, .invalidConfiguration] {
            XCTAssertFalse(PersistenceRecoveryPresentation(error).isAccountFailure, "\(error)")
        }
    }
}
