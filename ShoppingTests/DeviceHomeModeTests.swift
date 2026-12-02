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

    /// Simulates an older build changing the home: it writes only the Bools
    /// and never touches the saved mode.
    private func olderBuildWrites(_ defaults: UserDefaults, account: Bool, retained: Bool) {
        defaults.set(account, forKey: DeviceHomeModeStore.legacyAccountKey)
        defaults.set(retained, forKey: DeviceHomeModeStore.legacyRetainedLocalKey)
    }

    func testUpgradeAfterOlderBuildConnectedAccountOpensAccount() throws {
        let defaults = try defaults()
        let store = DeviceHomeModeStore(defaults: defaults)
        store.save(.local)
        olderBuildWrites(defaults, account: true, retained: false)
        XCTAssertEqual(store.load(), .account)
        XCTAssertEqual(defaults.string(forKey: DeviceHomeModeStore.key), DeviceHomeMode.account.rawValue)
        XCTAssertEqual(store.load(), .account, "Re-migration is stable on the next launch")
    }

    func testUpgradeAfterOlderBuildLeftAccountOpensRetainedLocal() throws {
        let defaults = try defaults()
        let store = DeviceHomeModeStore(defaults: defaults)
        store.save(.account)
        olderBuildWrites(defaults, account: false, retained: true)
        XCTAssertEqual(store.load(), .retainedLocal)
        XCTAssertEqual(defaults.string(forKey: DeviceHomeModeStore.key), DeviceHomeMode.retainedLocal.rawValue)
        XCTAssertEqual(preMigrationReaderMode(defaults), .retainedLocal)
    }

    func testOlderBuildSettingBothFlagsUsesItsAccountPrecedence() throws {
        let defaults = try defaults()
        let store = DeviceHomeModeStore(defaults: defaults)
        store.save(.retainedLocal)
        // An older build may connect an account without clearing the route.
        defaults.set(true, forKey: DeviceHomeModeStore.legacyAccountKey)
        XCTAssertEqual(store.load(), .account)
        XCTAssertFalse(defaults.bool(forKey: DeviceHomeModeStore.legacyRetainedLocalKey),
            "Re-migration restores the exclusive projection")
    }

    func testUpgradeWithoutOlderBuildChangeKeepsSavedMode() throws {
        for mode in [DeviceHomeMode.local, .retainedLocal, .account] {
            let defaults = try defaults()
            let store = DeviceHomeModeStore(defaults: defaults)
            store.save(mode)
            // An older build that opened the same home rewrites the same Bools.
            olderBuildWrites(defaults,
                account: defaults.bool(forKey: DeviceHomeModeStore.legacyAccountKey),
                retained: defaults.bool(forKey: DeviceHomeModeStore.legacyRetainedLocalKey))
            XCTAssertEqual(store.load(), mode)
            XCTAssertEqual(defaults.string(forKey: DeviceHomeModeStore.key), mode.rawValue)
        }
    }

    func testUnknownSavedModeOpensLocalWithoutOverwriting() throws {
        let defaults = try defaults()
        defaults.set("future", forKey: DeviceHomeModeStore.key)
        defaults.set(true, forKey: DeviceHomeModeStore.legacyAccountKey)
        XCTAssertEqual(DeviceHomeModeStore(defaults: defaults).load(), .local)
        XCTAssertEqual(defaults.string(forKey: DeviceHomeModeStore.key), "future",
            "A newer build's mode is never re-migrated from the Bools")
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
