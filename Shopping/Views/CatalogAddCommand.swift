import Foundation

/// One add of catalog items to a list, as a screen captured it. Capture and apply share the
/// same store and filter constraint, so the constraint a preview was checked against is the one
/// the write applies (SHOPPING-436); apply also assigns the person. Each screen keeps its own
/// refusal rules and copy.
struct CatalogAddCommand {
    let service: NeedService
    let householdID: UUID
    let listID: UUID
    var selectedStoreID: UUID?
    var scopeConstraint: CatalogAddScopeConstraint?
    var personID: UUID?

    func capture(itemIDs: Set<UUID>) async throws -> CatalogAddPreview {
        let service = service, householdID = householdID, listID = listID
        let selectedStoreID = selectedStoreID, scopeConstraint = scopeConstraint
        return try await BlockingWriterWork.run {
            try service.captureCatalogAdd(itemIDs: itemIDs, householdID: householdID,
                listID: listID, selectedStoreID: selectedStoreID, scopeConstraint: scopeConstraint)
        }
    }

    func apply(_ token: CatalogAddToken, renewCarted: Bool) async throws -> CatalogAddResult {
        let service = service, scopeConstraint = scopeConstraint, personID = personID
        return try await BlockingWriterWork.run {
            try service.applyCatalogAdd(token, renewCarted: renewCarted,
                scopeConstraint: scopeConstraint, personID: personID)
        }
    }
}
