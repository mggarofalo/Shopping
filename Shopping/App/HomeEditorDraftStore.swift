import SwiftUI

/// The home a draft belongs to, so a draft never opens in another home.
protocol EditorDraftScope: Sendable {
    var draftNamespace: String { get }
}

extension ActiveHomeScope: EditorDraftScope {
    var draftNamespace: String { preferenceNamespace }
}

/// The device-local home has no account scope; its household and list identify it,
/// as they do for its Siri entity identifiers (SHOPPING-370).
struct LocalHomeDraftScope: EditorDraftScope, Equatable {
    let householdID: UUID
    let listID: UUID
    var draftNamespace: String { "local:\(householdID):\(listID)" }
}

extension PersistenceSelection {
    /// Where this selection's editor drafts are kept: the account home, or else the device-local home.
    var draftScope: (any EditorDraftScope)? {
        if let homeScope { return homeScope }
        guard let householdID, let listID else { return nil }
        return LocalHomeDraftScope(householdID: householdID, listID: listID)
    }
}

/// Only editable values are retained; managed objects and command/checkout tokens never are.
@MainActor
final class HomeEditorDraftStore {
    struct Lease {
        let scope: any EditorDraftScope
        let editor: String
        fileprivate let id: UUID
    }
    /// A draft with the values its editor opened with. Restoring it over values that changed
    /// since would overwrite a newer edit, possibly from another device (SHOPPING-348).
    private struct Retained<Value: Codable>: Codable {
        let base: Value
        let value: Value
    }

    private static let prefix = "shopping.editorDraft.v2."
    private let defaults: UserDefaults
    private var leases: [String: UUID] = [:]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        // v1 drafts have no opened values, so they can never be restored safely.
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix("shopping.editorDraft.v1.") {
            defaults.removeObject(forKey: key)
        }
    }

    func open(scope: any EditorDraftScope, editor: String) -> Lease {
        let lease = Lease(scope: scope, editor: editor, id: UUID())
        leases[key(scope: scope, editor: editor)] = lease.id
        return lease
    }

    func currentLease(scope: (any EditorDraftScope)?, editor: String) -> Lease? {
        guard let scope, let id = leases[key(scope: scope, editor: editor)] else { return nil }
        return Lease(scope: scope, editor: editor, id: id)
    }

    func save<T: Encodable>(_ value: T, lease: Lease) throws {
        guard leases[key(scope: lease.scope, editor: lease.editor)] == lease.id else { return }
        try save(value, scope: lease.scope, editor: lease.editor)
    }

    /// Saves `value` with the values its editor opened with, while `lease` is the current one.
    func save<T: Codable>(_ value: T, base: T, lease: Lease) throws {
        try save(Retained(base: base, value: value), lease: lease)
    }

    /// The draft for `lease`, only if its editor opened with `base`; a draft that started
    /// from other values is deleted, with its child drafts, and nil is returned.
    func restore<T: Codable & Equatable>(_ type: T.Type, base: T, lease: Lease) throws -> T? {
        guard leases[key(scope: lease.scope, editor: lease.editor)] == lease.id,
              let retained = try load(Retained<T>.self, scope: lease.scope, editor: lease.editor) else { return nil }
        guard retained.base == base else {
            removeValues(root: key(scope: lease.scope, editor: lease.editor))
            return nil
        }
        return retained.value
    }

    func finish(_ lease: Lease) {
        guard leases[key(scope: lease.scope, editor: lease.editor)] == lease.id else { return }
        remove(scope: lease.scope, editor: lease.editor)
    }

    func load<T: Decodable>(_ type: T.Type, scope: any EditorDraftScope, editor: String) throws -> T? {
        guard let data = defaults.data(forKey: key(scope: scope, editor: editor)) else { return nil }
        return try JSONDecoder().decode(type, from: data)
    }

    func save<T: Encodable>(_ value: T, scope: any EditorDraftScope, editor: String) throws {
        defaults.set(try JSONEncoder().encode(value), forKey: key(scope: scope, editor: editor))
    }

    func remove(scope: any EditorDraftScope, editor: String) {
        let root = key(scope: scope, editor: editor)
        removeValues(root: root)
        leases = leases.filter { $0.key != root && !$0.key.hasPrefix(root + ".") }
    }

    /// Nested category/store drafts belong to this editor, never to its next use.
    private func removeValues(root: String) {
        for entry in defaults.dictionaryRepresentation().keys where entry == root || entry.hasPrefix(root + ".") {
            defaults.removeObject(forKey: entry)
        }
    }

    private func key(scope: any EditorDraftScope, editor: String) -> String {
        Self.prefix + "\(scope.draftNamespace).\(editor)"
    }
}

private struct HomeEditorDraftStoreKey: EnvironmentKey {
    static let defaultValue: HomeEditorDraftStore? = nil
}

extension EnvironmentValues {
    var homeEditorDraftStore: HomeEditorDraftStore? {
        get { self[HomeEditorDraftStoreKey.self] }
        set { self[HomeEditorDraftStoreKey.self] = newValue }
    }
}

struct GroceryEditorDraft: Codable, Equatable {
    var remembered: Bool
    var name: String
    var catalogNotes: String
    var purchaseNotes: String
    var quantity: Int?
    var urgency: String
    var categoryID: UUID?
    var storeIDs: Set<UUID>
    var anyStore: Bool
    var personID: UUID?
    var isPromotingOneTime: Bool
    var promotionChoice: String
    var catalogSearch: String
    var selectedCatalogItemID: UUID?
}

struct CatalogEditorDraft: Codable, Equatable {
    var itemID: UUID?
    var name: String
    var notes: String
    var categoryID: UUID?
    var anyStore: Bool
    var storeIDs: Set<UUID>

    /// A draft that switched to another item (`Edit <name>`, or `Save and Add` creating one) must
    /// not reopen in an editor for a different item, where Save would edit the wrong one (SHOPPING-369).
    func restores(into editorItemID: UUID?) -> Bool { itemID == editorItemID }
}
