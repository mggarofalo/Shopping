import XCTest
@testable import Shopping

final class DeviceHomeModeTests: XCTestCase {
    private func defaults() throws -> UserDefaults {
        let suite = "DeviceHomeMode." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock { defaults.removePersistentDomain(forName: suite) }
        return defaults
    }

    func testLegacyFlagsMigrateToOneModeAndAreRemoved() throws {
        let cases: [(account: Bool, retained: Bool, expected: DeviceHomeMode)] = [
            (false, false, .local),
            (false, true, .retainedLocal),
            (true, false, .account),
            // Older builds opened account mode first, so the stale route loses.
            (true, true, .account),
        ]
        for (account, retained, expected) in cases {
            let defaults = try defaults()
            defaults.set(account, forKey: DeviceHomeModeStore.legacyAccountKey)
            defaults.set(retained, forKey: DeviceHomeModeStore.legacyRetainedLocalKey)
            let store = DeviceHomeModeStore(defaults: defaults)
            XCTAssertEqual(store.load(), expected, "account \(account), retained \(retained)")
            XCTAssertEqual(defaults.string(forKey: DeviceHomeModeStore.key), expected.rawValue)
            XCTAssertNil(defaults.object(forKey: DeviceHomeModeStore.legacyAccountKey))
            XCTAssertNil(defaults.object(forKey: DeviceHomeModeStore.legacyRetainedLocalKey))
            XCTAssertEqual(store.load(), expected, "Migration is stable on the next launch")
        }
    }

    func testFreshInstallOpensLocal() throws {
        XCTAssertEqual(DeviceHomeModeStore(defaults: try defaults()).load(), .local)
    }

    func testSavedModeWinsOverReappearingLegacyFlags() throws {
        let defaults = try defaults()
        let store = DeviceHomeModeStore(defaults: defaults)
        store.save(.retainedLocal)
        defaults.set(true, forKey: DeviceHomeModeStore.legacyAccountKey)
        XCTAssertEqual(store.load(), .retainedLocal)
    }

    func testUnknownSavedModeOpensLocalWithoutOverwriting() throws {
        let defaults = try defaults()
        defaults.set("future", forKey: DeviceHomeModeStore.key)
        XCTAssertEqual(DeviceHomeModeStore(defaults: defaults).load(), .local)
        XCTAssertEqual(defaults.string(forKey: DeviceHomeModeStore.key), "future")
    }

    func testLeavingRetainedRouteKeepsAccountMode() throws {
        let store = DeviceHomeModeStore(defaults: try defaults())
        store.save(.account)
        store.leaveRetainedLocal()
        XCTAssertEqual(store.load(), .account)
        store.save(.retainedLocal)
        store.leaveRetainedLocal()
        XCTAssertEqual(store.load(), .local)
    }

    func testLegacyPendingImportIsReadAndCleared() throws {
        let defaults = try defaults()
        let store = DeviceHomeModeStore(defaults: defaults)
        XCTAssertNil(store.legacyPendingImportSource)
        defaults.set("/tmp/Old.sqlite", forKey: DeviceHomeModeStore.legacyPendingImportKey)
        XCTAssertEqual(store.legacyPendingImportSource, URL(fileURLWithPath: "/tmp/Old.sqlite"))
        store.clearLegacyPendingImport()
        XCTAssertNil(store.legacyPendingImportSource)
    }

    func testRetainedCopyStateHasOneDerivation() {
        typealias State = HomeEntrySnapshot.RetainedLocalCopyState
        for resumes in [false, true] {
            XCTAssertEqual(State(nil, copyResumes: resumes), .available)
            XCTAssertEqual(State(.destinationDeleted, copyResumes: resumes), .available)
            XCTAssertEqual(State(.copied, copyResumes: resumes), .copied)
        }
        XCTAssertEqual(State(.pending, copyResumes: true), .copying)
        XCTAssertEqual(State(.pending, copyResumes: false), .available,
            "Nothing resumes a pending copy outside account mode")
    }
}
