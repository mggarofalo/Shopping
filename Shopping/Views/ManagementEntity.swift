import Foundation

/// What one management screen (People, Stores, Categories) manages: its copy and
/// its writer commands. `ManagementListModel` runs the commands; the screen keeps
/// its fetch requests, rows and dialogs.
struct ManagementEntity {
    /// The identifiers the commands receive: the record, then its home and list.
    typealias Target = (id: UUID, householdID: UUID, listID: UUID)

    let kind: ManagementEntityKind
    /// Prefix of the editor's draft identity, such as `person`.
    let draftPrefix: String

    let create: @Sendable (NeedService, _ name: String, _ householdID: UUID, _ listID: UUID) throws -> Void
    let rename: @Sendable (NeedService, _ name: String, Target) throws -> Void
    let setArchived: @Sendable (NeedService, Bool, Target) throws -> Void
    let reorder: @Sendable (NeedService, [UUID], _ householdID: UUID, _ listID: UUID) throws -> Void
    /// Single delete: what Delete would do now, and doing it. Nil where Delete goes elsewhere.
    let removal: Removal?

    /// Today's differences between the screens, kept until SHOPPING-437 settles them.
    let settings: Settings

    struct Removal {
        let action: @Sendable (NeedService, Target) throws -> StoreRemovalAction
        let remove: @Sendable (NeedService, Target, StoreRemovalAction) throws -> StoreRemovalAction
        /// Shown when a confirmed delete became an archive because something began using the record.
        let archivedInsteadMessage: (_ name: String) -> String
    }

    struct Settings {
        /// A batch locks the bar while it runs, and is dropped if the selection changed meanwhile.
        var locksBatch = false
        /// The archived-instead notice appears in the batch result alert, not its own alert.
        var archivedInsteadUsesBatchNotice = false
    }

    func draftIdentity(_ id: UUID?) -> String { draftPrefix + "." + (id?.uuidString ?? "new") }
}

extension ManagementEntity {
    static let people = ManagementEntity(
        kind: .person,
        draftPrefix: "person",
        create: { service, name, householdID, listID in
            _ = try service.createPerson(name: name, householdID: householdID, listID: listID)
        },
        rename: { service, name, target in
            try service.renamePerson(name: name, personID: target.id,
                householdID: target.householdID, listID: target.listID)
        },
        setArchived: { service, archived, target in
            _ = try service.setPersonArchived(archived, personID: target.id,
                householdID: target.householdID, listID: target.listID)
        },
        reorder: { service, ids, householdID, listID in
            try service.reorderPeople(ids, householdID: householdID, listID: listID)
        },
        removal: Removal(
            action: { service, target in
                try service.personRemovalAction(personID: target.id,
                    householdID: target.householdID, listID: target.listID)
            },
            remove: { service, target, action in
                try service.removePerson(personID: target.id, householdID: target.householdID,
                    listID: target.listID, confirmedAction: action)
            },
            archivedInsteadMessage: { name in
                "A grocery was assigned to \(name), so they were archived instead of permanently deleted."
            }
        ),
        settings: Settings(locksBatch: true, archivedInsteadUsesBatchNotice: true)
    )

    static let stores = ManagementEntity(
        kind: .store,
        draftPrefix: "store",
        create: { service, name, householdID, listID in
            _ = try service.createStore(name: name, householdID: householdID, listID: listID)
        },
        rename: { service, name, target in
            try service.renameStore(name: name, storeID: target.id,
                householdID: target.householdID, listID: target.listID)
        },
        setArchived: { service, archived, target in
            _ = try service.setStoreArchived(archived, storeID: target.id,
                householdID: target.householdID, listID: target.listID)
        },
        reorder: { service, ids, householdID, listID in
            try service.reorderStores(ids, householdID: householdID, listID: listID)
        },
        removal: Removal(
            action: { service, target in
                try service.storeRemovalAction(storeID: target.id,
                    householdID: target.householdID, listID: target.listID)
            },
            remove: { service, target, action in
                try service.removeStore(storeID: target.id, householdID: target.householdID,
                    listID: target.listID, confirmedAction: action)
            },
            archivedInsteadMessage: { name in
                "A saved item or grocery began using \(name), so it was archived instead of permanently deleted."
            }
        ),
        settings: Settings()
    )

    /// Categories delete through `CategoryMergeModel`, so they have no single-delete removal.
    static let categories = ManagementEntity(
        kind: .category,
        draftPrefix: "category",
        create: { service, name, householdID, listID in
            _ = try service.createCategory(name: name, householdID: householdID, listID: listID)
        },
        rename: { service, name, target in
            try service.renameCategory(name: name, categoryID: target.id,
                householdID: target.householdID, listID: target.listID)
        },
        setArchived: { service, archived, target in
            _ = try service.setCategoryArchived(archived, categoryID: target.id,
                householdID: target.householdID, listID: target.listID)
        },
        reorder: { service, ids, householdID, listID in
            try service.reorderCategories(ids, householdID: householdID, listID: listID)
        },
        removal: nil,
        settings: Settings()
    )
}
