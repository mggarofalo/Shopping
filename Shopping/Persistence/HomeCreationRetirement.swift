import Foundation
import OSLog

/// The one owner that retires home-creation requests. A request is retired when
/// the Home it names is settled: its result reached the initiating UI, a relaunch
/// finished an interrupted local creation, or the Home was deleted. Every trigger
/// names the created IDs, so a different (newer) request is always left pending.
enum HomeCreationRetirement {
    private static let log = Logger(subsystem: "com.mggarofalo.shopping", category: "HomeCreation")

    static func retireAccount(householdID: UUID, listID: UUID, session: ShopperSession,
                              storeURL: URL, storeIdentifier: String) throws {
        try HomeCreationJournal(url: HomeCreationJournal.location(storeURL: storeURL, session: session))
            .retire(householdID: householdID, listID: listID, session: session, storeIdentifier: storeIdentifier)
    }

    static func retireLocal(householdID: UUID, listID: UUID, storeURL: URL, storeIdentifier: String) throws {
        try LocalHomeCreationJournal(storeURL: storeURL)
            .retire(householdID: householdID, listID: listID, storeIdentifier: storeIdentifier)
    }

    /// Store-load recovery for a first local Home whose creation was interrupted
    /// before the UI observed it. Replays the exact journaled IDs (a no-op when the
    /// save already committed), then retires the request. A request that cannot be
    /// replayed stays pending for the deletion trigger. That includes any request
    /// whose Home has a local deletion record at any stage: a starter deletion at
    /// `submitted` does not fence reinsertion, so replaying it could resurrect a
    /// Home whose atomic delete already committed. Returns the resumed IDs, or nil.
    @discardableResult
    static func resumeLocal(persistence: PersistenceController, service: NeedService)
        -> (householdID: UUID, listID: UUID)? {
        guard persistence.personalCartSessionProvider == nil,
              let store = persistence.primaryStore, persistence.role(of: store) == .local,
              let storeURL = store.url, let storeIdentifier = store.identifier else { return nil }
        do {
            guard let pending = try LocalHomeCreationJournal(storeURL: storeURL)
                .pending(storeIdentifier: storeIdentifier) else { return nil }
            guard try !LocalHomeDeletionJournal(storeURL: storeURL).contains(storeIdentifier: storeIdentifier,
                householdID: pending.householdID, listID: pending.listID) else { return nil }
            let created = try service.createLocalHousehold(command: pending)
            try retireLocal(householdID: created.householdID, listID: created.listID,
                            storeURL: storeURL, storeIdentifier: storeIdentifier)
            return created
        } catch {
            let value = error as NSError
            log.error("Resume local home creation failed: \(value.domain, privacy: .public) code \(value.code, privacy: .public)")
            return nil
        }
    }
}
