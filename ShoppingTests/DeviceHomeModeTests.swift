import XCTest
@testable import Shopping

final class DeviceHomeModeTests: XCTestCase {
    private func defaults() throws -> UserDefaults {
        let suite = "DeviceHomeMode." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock { defaults.removePersistentDomain(forName: suite) }
        return defaults
    }

    /// The launch decision every pre-SHOPPING-307 build makes from its Bools.
    private func preMigrationReaderMode(_ defaults: UserDefaults) -> DeviceHomeMode {
        if defaults.bool(forKey: DeviceHomeModeStore.legacyAccountKey) { return .account }
        if defaults.bool(forKey: DeviceHomeModeStore.legacyRetainedLocalKey) { return .retainedLocal }
        return .local
    }

    func testLegacyFlagsMigrateToOneModeAndStayProjected() throws {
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
            XCTAssertEqual(preMigrationReaderMode(defaults), expected,
                "A downgraded build still opens the migrated mode")
            XCTAssertFalse(defaults.bool(forKey: DeviceHomeModeStore.legacyAccountKey)
                && defaults.bool(forKey: DeviceHomeModeStore.legacyRetainedLocalKey))
            XCTAssertEqual(store.load(), expected, "Migration is stable on the next launch")
        }
    }

    func testEverySavedModeProjectsOntoLegacyFlagsForDowngrade() throws {
        let defaults = try defaults()
        let store = DeviceHomeModeStore(defaults: defaults)
        let projections: [(DeviceHomeMode, account: Bool, retained: Bool)] = [
            (.local, false, false), (.retainedLocal, false, true), (.account, true, false),
        ]
        // Walk through every transition order so stale flags never survive a save.
        for (mode, account, retained) in projections + projections.reversed() {
            store.save(mode)
            XCTAssertEqual(defaults.string(forKey: DeviceHomeModeStore.key), mode.rawValue)
            XCTAssertEqual(defaults.bool(forKey: DeviceHomeModeStore.legacyAccountKey), account, "\(mode)")
            XCTAssertEqual(defaults.bool(forKey: DeviceHomeModeStore.legacyRetainedLocalKey), retained, "\(mode)")
            XCTAssertEqual(preMigrationReaderMode(defaults), mode)
            XCTAssertEqual(store.load(), mode)
        }
        store.save(.retainedLocal)
        store.leaveRetainedLocal()
        XCTAssertEqual(preMigrationReaderMode(defaults), .local)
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
