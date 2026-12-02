import Foundation

/// Which home this device opens. Account mode and the retained device-local
/// route are exclusive, so one value replaces the older independent flags.
enum DeviceHomeMode: String, Equatable, Sendable {
    /// The device's primary local store.
    case local
    /// A device-local home kept after the device connected to an account.
    case retainedLocal
    /// The signed-in shopper's account store with personal carts.
    case account
}

/// The single persisted owner of the device's launch mode. Older builds wrote
/// two independent Bools; the first read migrates them into one value.
///
/// For one release, every save also projects the mode onto those legacy Bools
/// so a downgraded build opens the same home. They are never both true, and
/// this build reads them only when the new key is absent. Remove the legacy
/// writes in a later phase (SHOPPING-330).
struct DeviceHomeModeStore {
    static let key = "shopping.deviceHomeMode"
    static let legacyAccountKey = "shopping.personalCart.enabled"
    static let legacyRetainedLocalKey = "shopping.homeAdoption.showRetainedLocal"
    /// Written only by older builds: a source path awaiting account import,
    /// without any approved account identity. Current code reads and clears it.
    static let legacyPendingImportKey = "shopping.personalCart.pendingImport"

    let defaults: UserDefaults

    /// Reads the saved mode, migrating the legacy flags once. Account mode won
    /// over the retained route in older builds, so it wins here too. An unknown
    /// value from a newer build opens the local store without overwriting it.
    func load() -> DeviceHomeMode {
        if let raw = defaults.string(forKey: Self.key) {
            return DeviceHomeMode(rawValue: raw) ?? .local
        }
        let migrated: DeviceHomeMode
        if defaults.bool(forKey: Self.legacyAccountKey) { migrated = .account }
        else if defaults.bool(forKey: Self.legacyRetainedLocalKey) { migrated = .retainedLocal }
        else { migrated = .local }
        save(migrated)
        return migrated
    }

    func save(_ mode: DeviceHomeMode) {
        defaults.set(mode.rawValue, forKey: Self.key)
        // Downgrade projection: an older build checks account first, then the
        // retained route, so exactly one (or neither) flag is ever set.
        defaults.set(mode == .account, forKey: Self.legacyAccountKey)
        defaults.set(mode == .retainedLocal, forKey: Self.legacyRetainedLocalKey)
    }

    /// Leaves the retained route without changing an account or local choice.
    func leaveRetainedLocal() {
        if load() == .retainedLocal { save(.local) }
    }

    var legacyPendingImportSource: URL? {
        defaults.string(forKey: Self.legacyPendingImportKey).map { URL(fileURLWithPath: $0) }
    }

    func clearLegacyPendingImport() {
        defaults.removeObject(forKey: Self.legacyPendingImportKey)
    }
}
