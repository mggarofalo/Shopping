import Foundation

@MainActor
final class GroceryNavigationState: ObservableObject {
    enum Tab: Hashable { case groceries, catalog, settings }

    @Published var selectedTab: Tab = .groceries
    @Published var groceryPath: [GroceryDestination] = []
    @Published var selectedStoreID: UUID? { didSet { persist() } }
    @Published var includedStoreIDs: Set<UUID> { didSet { persist() } }
    @Published var excludedStoreIDs: Set<UUID> { didSet { persist() } }
    @Published var urgentOnly: Bool { didSet { persist() } }
    @Published var categoryID: UUID? { didSet { persist() } }
    @Published var searchText = ""
    @Published var systemAddRequestID: UUID?
    private(set) var systemNewItemName: String?
    @Published var systemCatalogRequestID: UUID?
    private(set) var systemCatalogQuery = ""

    func requestSystemAction(_ destination: ShoppingActionDestination) {
        switch destination {
        case .addItem:
            systemNewItemName = nil
            groceryPath = []
            selectedTab = .groceries
            systemAddRequestID = UUID()
        case .createItem(let name):
            systemNewItemName = name
            groceryPath = []
            selectedTab = .groceries
            systemAddRequestID = UUID()
        case .groceries:
            groceryPath = []
            selectedTab = .groceries
        case .catalog(let query):
            systemCatalogQuery = query
            selectedTab = .catalog
            systemCatalogRequestID = UUID()
        }
    }

    /// The Add sheet a system request opens. A request that names a new item came from
    /// Siri or Shortcuts; the icon menu's Add item names none.
    func systemAddScope(householdID: UUID?, listID: UUID?) -> GroceryAddScope {
        GroceryAddScope(householdID: householdID, listID: listID, selectedStoreID: nil, selectedStoreName: nil,
                        origin: systemNewItemName == nil ? .app : .systemCreation)
    }

    @Published private(set) var pendingNeedFocusID: UUID?

    private struct SavedFilter: Codable, Equatable {
        var selectedStoreID: UUID?
        var includedStoreIDs: Set<UUID>
        var excludedStoreIDs: Set<UUID>
        var urgentOnly: Bool
        var categoryID: UUID?
    }

    private let defaults: UserDefaults
    private let keyPrefix: String
    private var householdID: UUID?
    private var scopeNamespace: String?
    private var isRestoring = false

    init(defaults: UserDefaults = .standard, keyPrefix: String = "shopping.groceryFilter") {
        self.defaults = defaults
        self.keyPrefix = keyPrefix
        selectedStoreID = nil
        includedStoreIDs = []
        excludedStoreIDs = []
        urgentOnly = false
        categoryID = nil
        pendingNeedFocusID = nil
    }

    var activeFilterCount: Int {
        includedStoreIDs.count + excludedStoreIDs.count + (urgentOnly ? 1 : 0) + (categoryID == nil ? 0 : 1)
    }

    /// Pass nil `activeStoreIDs` while the home's list is unresolved: its active stores and
    /// categories are unknown then, so the saved view is restored but not sanitized (SHOPPING-415).
    func configure(
        householdID: UUID?,
        activeStoreIDs: Set<UUID>?,
        activeCategoryIDs: Set<UUID> = [],
        scopeNamespace: String? = nil
    ) {
        guard self.householdID != householdID || self.scopeNamespace != scopeNamespace else {
            if let activeStoreIDs { sanitize(activeStoreIDs: activeStoreIDs, activeCategoryIDs: activeCategoryIDs) }
            return
        }
        isRestoring = true
        self.householdID = householdID
        self.scopeNamespace = scopeNamespace
        pendingNeedFocusID = nil
        searchText = ""
        if let householdID,
           let data = defaults.data(forKey: key(for: householdID)),
           let saved = try? JSONDecoder().decode(SavedFilter.self, from: data) {
            selectedStoreID = saved.selectedStoreID
            includedStoreIDs = saved.includedStoreIDs
            excludedStoreIDs = saved.excludedStoreIDs
            urgentOnly = saved.urgentOnly
            categoryID = saved.categoryID
        } else {
            selectedStoreID = nil
            includedStoreIDs = []
            excludedStoreIDs = []
            urgentOnly = false
            categoryID = nil
        }
        isRestoring = false
        if let activeStoreIDs { sanitize(activeStoreIDs: activeStoreIDs, activeCategoryIDs: activeCategoryIDs) }
    }

    func selectAll() { selectedStoreID = nil }

    func selectStore(_ id: UUID) { selectedStoreID = id }

    func setIncluded(_ included: Bool, storeID: UUID) {
        if included {
            includedStoreIDs.insert(storeID)
        } else {
            includedStoreIDs.remove(storeID)
        }
    }

    func setExcluded(_ excluded: Bool, storeID: UUID) {
        if excluded {
            excludedStoreIDs.insert(storeID)
        } else {
            excludedStoreIDs.remove(storeID)
        }
    }

    func resetFilters() {
        includedStoreIDs = []
        excludedStoreIDs = []
        urgentOnly = false
        categoryID = nil
    }

    func requestNeedFocus(_ id: UUID) {
        pendingNeedFocusID = id
        selectedTab = .groceries
    }

    func consumeNeedFocus(_ id: UUID) {
        if pendingNeedFocusID == id { pendingNeedFocusID = nil }
    }

    /// Drops filters whose store or category is no longer active. Screens call this on every
    /// store change, including CloudKit merges, so valid filters are left untouched: writing
    /// a `@Published` value, even an equal one, re-renders every observing screen.
    func sanitize(activeStoreIDs: Set<UUID>, activeCategoryIDs: Set<UUID> = []) {
        isRestoring = true
        var changed = false
        if let selectedStoreID, !activeStoreIDs.contains(selectedStoreID) {
            self.selectedStoreID = nil
            changed = true
        }
        if !includedStoreIDs.isSubset(of: activeStoreIDs) {
            includedStoreIDs.formIntersection(activeStoreIDs)
            changed = true
        }
        if !excludedStoreIDs.isSubset(of: activeStoreIDs) {
            excludedStoreIDs.formIntersection(activeStoreIDs)
            changed = true
        }
        if let categoryID, !activeCategoryIDs.contains(categoryID) {
            self.categoryID = nil
            changed = true
        }
        isRestoring = false
        if changed { persist() }
    }

    private func persist() {
        guard !isRestoring, let householdID else { return }
        let saved = SavedFilter(
            selectedStoreID: selectedStoreID,
            includedStoreIDs: includedStoreIDs,
            excludedStoreIDs: excludedStoreIDs,
            urgentOnly: urgentOnly,
            categoryID: categoryID
        )
        if let data = try? JSONEncoder().encode(saved) {
            defaults.set(data, forKey: key(for: householdID))
        }
    }

    private func key(for householdID: UUID) -> String {
        if let scopeNamespace { return "\(keyPrefix).scope.\(scopeNamespace)" }
        return "\(keyPrefix).\(householdID.uuidString.lowercased())"
    }
}

struct GroceryAddScope: Identifiable, Equatable {
    /// A Siri or Shortcuts request that opened the app's editor. iOS already knows about
    /// that request, so adds made from it are not donated (SHOPPING-282).
    enum Origin: Equatable { case app, systemCreation }

    let id = UUID()
    let householdID: UUID?
    let listID: UUID?
    let selectedStoreID: UUID?
    let selectedStoreName: String?
    let includedStoreIDs: Set<UUID>
    let excludedStoreIDs: Set<UUID>
    let categoryID: UUID?
    let textFilter: String
    let urgentOnly: Bool
    let origin: Origin

    init(
        householdID: UUID?,
        listID: UUID?,
        selectedStoreID: UUID?,
        selectedStoreName: String?,
        includedStoreIDs: Set<UUID> = [],
        excludedStoreIDs: Set<UUID> = [],
        categoryID: UUID? = nil,
        textFilter: String = "",
        urgentOnly: Bool = false,
        origin: Origin = .app
    ) {
        self.householdID = householdID
        self.listID = listID
        self.selectedStoreID = selectedStoreID
        self.selectedStoreName = selectedStoreName
        self.includedStoreIDs = includedStoreIDs
        self.excludedStoreIDs = excludedStoreIDs
        self.categoryID = categoryID
        self.textFilter = textFilter
        self.urgentOnly = urgentOnly
        self.origin = origin
    }

    func addOneTime(
        title: String,
        usesSelectedStore: Bool,
        currentSelection: PersistenceSelection,
        service: NeedService?
    ) throws -> UUID {
        try addOneTime(
            title: title,
            selectedStoreIDs: usesSelectedStore ? Set(selectedStoreID.map { [$0] } ?? []) : [],
            anyStore: !usesSelectedStore,
            currentSelection: currentSelection,
            service: service
        )
    }

    func addOneTime(
        title: String,
        selectedStoreIDs: Set<UUID>,
        anyStore: Bool,
        currentSelection: PersistenceSelection,
        service: NeedService?
    ) throws -> UUID {
        guard currentSelection.householdID == householdID,
              currentSelection.listID == listID else {
            throw GroceryAddError.selectionChanged
        }
        guard let service, householdID != nil, let listID else {
            throw GroceryAddError.householdUnavailable
        }
        return try service.addOneTimeNeed(
            title: title, storeIDs: selectedStoreIDs, anyStore: anyStore, listID: listID
        )
    }

}

enum GroceryAddError: LocalizedError, Equatable {
    case householdUnavailable
    case selectionChanged

    var errorDescription: String? {
        switch self {
        case .householdUnavailable:
            return "This household is not available yet. Try again when loading finishes."
        case .selectionChanged:
            return "The selected household changed. Close this draft and add the grocery again."
        }
    }
}
