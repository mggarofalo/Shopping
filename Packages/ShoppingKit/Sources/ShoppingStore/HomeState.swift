import Foundation
import Observation
import ShoppingCore

/// What the views read: the Home and everything drawn from it, already grouped, sorted and
/// filtered. A change shows here synchronously and is saved afterwards.
@MainActor @Observable
public final class HomeState {
    public private(set) var home: Home
    /// Listed items outside my cart, under the current filter.
    public private(set) var list: ListContent
    /// My cart, under the current filter.
    public private(set) var cart: ListContent
    /// The number for `Check out (n)`: the items my checkout will take off the list. Cart
    /// entries showing the Already purchased notice are not counted.
    public private(set) var checkoutCount: Int
    public private(set) var catalog: [RowSection]
    public private(set) var stores: [SettingsRow]
    /// Why each store is worth a visit, by store. A store with no reason has no entry.
    public private(set) var storeNeeds: [String: StoreNeed]
    public private(set) var categories: [SettingsRow]
    public private(set) var people: [SettingsRow]
    /// Catalog items matching `addText`.
    public private(set) var addMatches: [Match] = []
    /// The title of the change Undo would reverse, or `nil` when there is none.
    public private(set) var undoTitle: String?
    /// Set when a save failed and the unsaved changes were rolled back. The view clears it.
    public var saveError: String?
    /// My member in the Home: whose cart is mine.
    public private(set) var me: String
    /// Whether the Home is in iCloud and, if it cannot sync, why.
    public internal(set) var syncStatus: SyncStatus
    public private(set) var members: [MemberRow]
    /// The members still invited, when I joined and the app could not tell which one I am.
    /// Not empty means: ask "Which one are you?" and call `claim(member:)`.
    public internal(set) var unclaimed: [MemberRow] = []
    /// Values of mine that someone else's change replaced, until dismissed or restored.
    public internal(set) var notices: [Notice]

    /// The store, search and filters of the list and the cart. The store is remembered on this device.
    public var filter: Filter {
        didSet {
            guard filter != oldValue else { return }
            defaults.set(filter.store, forKey: Self.storeKey)
            refreshList()
        }
    }

    /// The add field's text.
    public var addText = "" {
        didSet { refreshMatches() }
    }

    public var catalogSearch = "" {
        didSet { if catalogSearch != oldValue { refreshCatalog() } }
    }

    private static let storeKey = "selectedStore"
    private let store: HomeStore?
    private let defaults: UserDefaults
    var undoList: UndoList
    private var names: NameIndex
    /// Exactly what the file holds.
    private(set) var saved: HomeStore.Contents
    var sync: SyncState?
    var cloud: (any HomeCloud)?
    /// The unsent records last handed to `cloud`.
    private var queued: [String: Unsent]?
    private var needsSave = false
    private var saveTask: Task<Void, Never>?
    /// The undo entry the last `run` made, while it is still the newest. Only it can be extended.
    private var extendable: UUID?

    /// The app's state, from what the store read at launch.
    public convenience init(store: HomeStore, defaults: UserDefaults = .standard, now: Date = Date()) {
        self.init(
            home: store.initial.home, undo: store.initial.undo, sync: store.initial.sync, notices: store.initial.notices,
            store: store, defaults: defaults, now: now
        )
    }

    /// State for previews and tests. Without a store nothing is saved.
    public init(
        home: Home, undo: UndoList = UndoList(), sync: SyncState? = nil, notices: [Notice] = [],
        store: HomeStore? = nil, defaults: UserDefaults = .standard, now: Date = Date()
    ) {
        let current = home.discardingExpiredOneTimeItems(at: now)
        let me = sync?.me ?? Member.localID
        let selected = defaults.string(forKey: Self.storeKey).flatMap { current.stores[$0] == nil ? nil : $0 }
        let index = NameIndex(current)
        let initialFilter = Filter(store: selected)
        self.home = current
        self.store = store
        self.defaults = defaults
        undoList = undo
        names = index
        saved = HomeStore.Contents(home: home, undo: undo, sync: sync, notices: notices)
        var noted = sync
        if current != home { noted?.note(home.changes(to: current)) }
        self.sync = noted
        self.notices = notices
        self.me = me
        syncStatus = sync == nil ? .local : .ok
        members = current.memberRows(sync)
        filter = initialFilter
        list = current.listContent(initialFilter, me: me, names: index)
        cart = current.cartContent(initialFilter, me: me, names: index)
        checkoutCount = current.checkoutCount(me: me)
        catalog = current.catalogSections(names: index)
        stores = current.settingsRows(.store)
        storeNeeds = current.storeNeeds()
        categories = current.settingsRows(.category)
        people = current.settingsRows(.person)
        undoTitle = undo.entries.last?.title
        if current != home { save() }
    }

    /// Carries out a command. The change is in every value above when this returns.
    /// Returns the record the command acted on or created. With `extendingUndo`, the change
    /// joins the undo step of the command run just before it when both changed the same
    /// record, as the steps of one run of a stepper do.
    @discardableResult
    public func run(_ command: Command, extendingUndo: Bool = false) throws(Refusal) -> String? {
        let outcome = try home.applying(command, by: me)
        guard let entry = outcome.undo else { return outcome.subject }
        if extendingUndo, let extendable, undoList.entries.last?.id == extendable {
            undoList.extend(with: entry)
        } else {
            undoList.push(entry)
        }
        extendable = undoList.entries.last?.id == entry.id ? entry.id : nil
        sync?.note(entry.changes)
        show(outcome.home, entry.changes)
        save()
        return outcome.subject
    }

    /// Reverses the most recent change still in the undo list.
    public func undo() {
        guard let entry = undoList.pop() else { return }
        extendable = nil
        commit(home.undoing(entry), entry.changes)
    }

    /// Replaces the Home's contents with an export file's. Clears the undo list and the filter.
    public func importFile(_ data: Data) throws(ImportError) {
        let imported = try home.importing(try ExportFile.decode(data))
        undoList = UndoList()
        sync?.note(home.changes(to: imported))
        home = imported
        filter = Filter()
        commit(imported, nil)
    }

    /// Drops one-time items bought 7 or more days ago. Launch does this; call it when the
    /// app returns to the foreground, so an app left running does not keep them.
    public func discardExpiredOneTimeItems(at now: Date = Date()) {
        let current = home.discardingExpiredOneTimeItems(at: now)
        if current != home { commit(current, nil) }
    }

    /// Returns once every change made so far is on disk or has been rolled back.
    public func waitForSave() async {
        await saveTask?.value
    }

    /// Shows and saves a Home this device changed, and notes what is now unsent.
    func commit(_ new: Home, _ changes: [RecordChange]?) {
        if sync != nil { sync?.note(home.changes(to: new)) }
        show(new, changes)
        save()
    }

    /// Makes `new` the Home every value above is drawn from. `changes` is what differs from
    /// the Home shown before, or `nil` when anything may.
    func show(_ new: Home, _ changes: [RecordChange]?) {
        home = new
        assign(\.me, sync?.me ?? Member.localID)
        assign(\.members, new.memberRows(sync))
        if let changes { names.update(changes, in: new) } else { names = NameIndex(new) }
        // A store or category that is gone cannot stay selected: the picker no longer has it.
        if let selected = filter.store, new.stores[selected] == nil { filter.store = nil }
        if let selected = filter.category, selected != RowSection.uncategorizedID, new.categories[selected] == nil {
            filter.category = nil
        }
        refreshList()
        refreshCatalog()
        refreshMatches()
        assign(\.stores, home.settingsRows(.store))
        assign(\.storeNeeds, home.storeNeeds())
        assign(\.categories, home.settingsRows(.category))
        assign(\.people, home.settingsRows(.person))
        assign(\.undoTitle, undoList.entries.last?.title)
    }

    // Each of these rebuilds what one input feeds, so typing in a search field or the add
    // field does not rebuild the rest.

    /// What `filter` narrows.
    private func refreshList() {
        assign(\.list, home.listContent(filter, me: me, names: names))
        assign(\.cart, home.cartContent(filter, me: me, names: names))
        assign(\.checkoutCount, home.checkoutCount(me: me))
    }

    /// What `catalogSearch` narrows.
    private func refreshCatalog() {
        assign(\.catalog, home.catalogSections(search: catalogSearch, names: names))
    }

    /// What `addText` narrows.
    private func refreshMatches() {
        assign(\.addMatches, home.matches(for: addText, names: names))
    }

    /// Writes only real changes, so a view that reads an unchanged value is not redrawn.
    private func assign<T: Equatable>(_ keyPath: ReferenceWritableKeyPath<HomeState, T>, _ value: T) {
        if self[keyPath: keyPath] != value { self[keyPath: keyPath] = value }
    }

    /// One save runs at a time and always writes the latest state. When a save fails, memory
    /// goes back to what is on disk, so the app never shows a change it could not keep. The
    /// file is written whole or not at all, so `saved` is always exactly what is on disk.
    func save() {
        guard let store else { return }
        needsSave = true
        guard saveTask == nil else { return }
        saveTask = Task {
            while needsSave {
                needsSave = false
                let contents = HomeStore.Contents(home: home, undo: undoList, sync: sync, notices: notices)
                do {
                    try await store.save(contents)
                    saved = contents
                    // Only what is on disk is handed to iCloud, so nothing rolled back is sent.
                    if let cloud, let unsent = contents.sync?.sendable, unsent != queued {
                        queued = unsent
                        await cloud.enqueue(pending())
                    }
                } catch {
                    needsSave = false
                    undoList = saved.undo
                    sync = saved.sync
                    notices = saved.notices
                    show(saved.home, nil)
                    saveError = "Your last change could not be saved and was undone. \(error.localizedDescription)"
                }
            }
            saveTask = nil
        }
    }
}
