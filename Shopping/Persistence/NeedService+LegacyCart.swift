import CoreData

struct ClearCartedToken: Codable, Equatable, Sendable {
    let id: UUID
    let householdID: UUID
    let listID: UUID
    let revisionsByNeedID: [UUID: Int64]

    /// True when this token is `confirmed` limited to some of its groceries, as a
    /// clear operation stores it. Older builds stored the whole confirmed token.
    func isNarrowing(of confirmed: ClearCartedToken) -> Bool {
        id == confirmed.id && householdID == confirmed.householdID && listID == confirmed.listID
            && revisionsByNeedID.allSatisfy { confirmed.revisionsByNeedID[$0.key] == $0.value }
    }
}

struct ClearCartedPreview: Equatable, Sendable {
    let token: ClearCartedToken
    let rows: [ClearCartedPreviewRow]
}

struct ClearCartedPreviewRow: Equatable, Sendable {
    let needID: UUID
    let revision: Int64
    let title: String
    let quantity: Int64?
    let oneTime: Bool
}

// The legacy shared-cart flag: prepare, clear and undo carted groceries.
extension NeedService {
    func setCarted(_ carted: Bool, needID: UUID) throws {
        try requireLegacyCartMode()
        try editNeed(id: needID) { self.setCartedState(carted, for: $0) }
    }

    func setNeedCarted(needID: UUID, householdID: UUID, listID: UUID, carted: Bool) throws {
        try requireLegacyCartMode()
        try write { context in
            let resolved = try self.validatedActiveNeed(
                needID: needID, householdID: householdID, listID: listID, in: context)
            try self.recordEdit(of: resolved.need)
            self.setCartedState(carted, for: resolved.need)
        }
    }

    func captureCarted(
        householdID: UUID,
        listID: UUID,
        // A pre-confirmation allowlist captured by the caller (for example, visible or selected rows).
        restrictedToNeedIDs: Set<UUID>? = nil
    ) throws -> ClearCartedToken {
        try prepareClearCarted(
            householdID: householdID, listID: listID, filter: GroceryNeedFilter(carted: true),
            restrictedToNeedIDs: restrictedToNeedIDs
        ).token
    }

    func prepareCheckout(householdID: UUID, listID: UUID) throws -> ClearCartedPreview {
        try prepareClearCarted(
            householdID: householdID,
            listID: listID,
            filter: GroceryNeedFilter(carted: true)
        )
    }

    func prepareClearCarted(
        householdID: UUID,
        listID: UUID,
        filter: GroceryNeedFilter,
        restrictedToNeedIDs: Set<UUID>? = nil
    ) throws -> ClearCartedPreview {
        try requireLegacyCartMode()
        return try readOnWriter { context in
            guard let household = try self.household(id: householdID, in: context),
                let list = try self.list(id: listID, in: context)
            else { throw NeedServiceError.scopeChanged }
            try self.validate(list: list, belongsTo: household)
            let activeStores = try self.activeStoreIDs(household: household, in: context)
            let request = Need.fetchRequest()
            request.predicate = NeedLifecycle.activeNeeds(
                matching: NSPredicate(format: "list == %@ AND carted == YES", list))
            let candidates = try context.fetch(request)
            try self.validateOccurrenceIdentities(candidates)
            let captured = try candidates.filter { need in
                guard restrictedToNeedIDs?.contains(need.id) ?? true else { return false }
                guard let canonicalNeed = try self.need(id: need.id, in: context), canonicalNeed === need
                else {
                    throw NeedServiceError.invalidOccurrenceIdentity
                }
                let item = need.item
                if let item {
                    guard let canonicalItem = try self.item(id: item.id, in: context), canonicalItem === item
                    else {
                        throw NeedServiceError.invalidCatalogIdentity
                    }
                    try self.validate(item: item, belongsTo: household)
                }
                let oneTime = need.kind == NeedKind.oneTime.rawValue
                let relatedStores = item?.stores ?? (oneTime ? need.oneTimeStores ?? [] : [])
                for store in relatedStores {
                    guard let canonicalStore = try self.store(id: store.id, in: context),
                        canonicalStore === store,
                        store.household == household,
                        store.objectID.persistentStore == household.objectID.persistentStore
                    else {
                        throw NeedServiceError.invalidStoreIdentity
                    }
                }
                let relatedCategory = item?.category ?? (oneTime ? need.oneTimeCategory : nil)
                if let category = relatedCategory {
                    guard let canonicalCategory = try self.category(id: category.id, in: context),
                        canonicalCategory === category,
                        category.household == household,
                        category.objectID.persistentStore == household.objectID.persistentStore
                    else {
                        throw NeedServiceError.categoryNotFound
                    }
                }
                if let person = need.person {
                    guard person.id != PersistenceModel.unsetID,
                          let canonicalPerson = try self.person(id: person.id, in: context),
                          canonicalPerson === person,
                          self.belongs(person, to: household) else {
                        throw NeedServiceError.invalidPersonIdentity
                    }
                }
                let value = PurchaseRuleValue(
                    explicitStoreIDs: item.map { Set($0.stores?.map(\.id) ?? []) }
                        ?? (oneTime ? Set(need.oneTimeStores?.map(\.id) ?? []) : []),
                    anyStore: item?.anyStore ?? (oneTime && need.oneTimeAnyStore),
                    hasResolvedIdentity: item != nil || oneTime)
                return filter.purchase.matches(value, activeStoreIDs: activeStores)
                    && CatalogProjection.textMatches(item?.name ?? need.title, query: filter.text)
                    && (filter.categoryID == nil
                        || (item?.category ?? (oneTime ? need.oneTimeCategory : nil))?.id == filter.categoryID)
                    && (filter.urgency == nil || need.urgency == filter.urgency)
            }
            var snapshot: [UUID: Int64] = [:]
            for need in captured {
                guard need.id != PersistenceModel.unsetID, snapshot[need.id] == nil else {
                    throw NeedServiceError.invalidOccurrenceIdentity
                }
                snapshot[need.id] = need.revision
            }
            let token = ClearCartedToken(
                id: UUID(), householdID: householdID, listID: listID, revisionsByNeedID: snapshot)
            let rows = CategoryGrouping.orderedNeeds(
                captured,
                categories: Array(household.categories ?? []),
                household: household
            ).map {
                ClearCartedPreviewRow(
                    needID: $0.id, revision: $0.revision, title: $0.item?.name ?? $0.title,
                    quantity: $0.quantity, oneTime: $0.kind == NeedKind.oneTime.rawValue)
            }
            return ClearCartedPreview(token: token, rows: rows)
        }
    }

    @discardableResult
    func clearCarted(using token: ClearCartedToken) throws -> Int {
        try requireLegacyCartMode()
        return try write { context in
            guard let household = try self.household(id: token.householdID, in: context),
                  let list = try self.list(id: token.listID, in: context),
                  list.household == household else {
                throw NeedServiceError.scopeChanged
            }
            if let existing = try self.clearOperation(id: token.id, in: context) {
                guard existing.household == household, existing.list == list else {
                    throw NeedServiceError.scopeChanged
                }
                guard let snapshot = existing.snapshot else {
                    throw NeedServiceError.incompleteRecoveryData
                }
                let existingToken = try self.decoder.decode(ClearCartedToken.self, from: snapshot)
                // The stored token holds only what the first confirmation cleared.
                guard existingToken.isNarrowing(of: token) else { throw NeedServiceError.scopeChanged }
                // A retry after a committed clear reports that clear, not a fresh one (SHOPPING-424).
                return existingToken.revisionsByNeedID.count
            }

            var cleared: [UUID: Int64] = [:]
            for (needID, capturedRevision) in token.revisionsByNeedID {
                guard let need = try self.need(id: needID, in: context),
                      need.list == list,
                      need.carted,
                      let lifecycle = try? need.lifecycle.cleared(by: token.id, expectedRevision: capturedRevision) else {
                    continue
                }
                need.lifecycle = lifecycle
                cleared[needID] = capturedRevision
            }
            // A clear that cleared nothing has nothing to restore, so it leaves no operation.
            guard !cleared.isEmpty else { return 0 }
            let operation: ClearOperation = self.insert("ClearOperation", in: context)
            operation.id = token.id
            operation.createdAt = Date()
            operation.snapshot = try self.encoder.encode(ClearCartedToken(id: token.id,
                householdID: token.householdID, listID: token.listID, revisionsByNeedID: cleared))
            self.route(operation, with: household, in: context)
            operation.household = household
            operation.list = list
            return cleared.count
        }
    }

    @discardableResult
    func undoClear(
        operationID: UUID,
        expectedHouseholdID: UUID? = nil,
        expectedListID: UUID? = nil
    ) throws -> Int {
        try write { context in
            guard let operation = try self.clearOperation(id: operationID, in: context) else { return 0 }
            if expectedHouseholdID != nil || expectedListID != nil {
                guard let expectedHouseholdID, let expectedListID,
                      let expectedHousehold = try self.household(id: expectedHouseholdID, in: context),
                      let expectedList = try self.list(id: expectedListID, in: context),
                      expectedList.household == expectedHousehold,
                      operation.household == expectedHousehold,
                      operation.list == expectedList else {
                    throw NeedServiceError.scopeChanged
                }
            }
            guard let snapshot = operation.snapshot else { throw NeedServiceError.incompleteRecoveryData }
            let token = try self.decoder.decode(ClearCartedToken.self, from: snapshot)
            guard token.id == operationID,
                  operation.household?.id == token.householdID,
                  operation.list?.id == token.listID else {
                throw NeedServiceError.scopeChanged
            }

            // A need that counts as fulfilled, such as one a newer occurrence replaced, stays off
            // the list, so restoring it would report a grocery nobody can see (SHOPPING-470).
            let captured = try token.revisionsByNeedID.keys.compactMap { try self.need(id: $0, in: context) }
            let outstandingIDs = Set(try self.outstanding(captured, in: context).map(\.id))
            var count = 0
            for (needID, capturedRevision) in token.revisionsByNeedID {
                guard let need = try self.need(id: needID, in: context),
                      outstandingIDs.contains(need.id),
                      let restored = try? need.lifecycle.restored(from: operationID, capturedRevision: capturedRevision),
                      need.list?.id == token.listID,
                      need.list?.household?.id == token.householdID else {
                    continue
                }
                if let itemID = need.item?.id,
                   try self.hasActiveRememberedNeed(itemID: itemID, listID: token.listID, excluding: need.id, in: context) {
                    continue
                }
                need.lifecycle = restored
                count += 1
            }
            return count
        }
    }

    private func clearOperation(id: UUID, in context: NSManagedObjectContext) throws -> ClearOperation? {
        try fetch(
            id: id,
            request: ClearOperation.fetchRequest(),
            in: context,
            identityError: .invalidClearOperationIdentity
        )
    }

    private func hasActiveRememberedNeed(
        itemID: UUID,
        listID: UUID,
        excluding needID: UUID,
        in context: NSManagedObjectContext
    ) throws -> Bool {
        let request = Need.fetchRequest()
        request.predicate = NeedLifecycle.activeNeeds(matching: NSPredicate(
            format: "item.id == %@ AND list.id == %@ AND id != %@",
            itemID as CVarArg,
            listID as CVarArg,
            needID as CVarArg
        ))
        return try !self.outstanding(context.fetch(request), in: context).isEmpty
    }
}
