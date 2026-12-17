import CoreData
import SwiftUI

struct GroceryEditorTarget: Identifiable {
    let id = UUID()
    let scope: GroceryAddScope
    let need: Need?
    let needID: UUID?
    let originalCategoryID: UUID?
    let prefilledName: String
    let initiallyRemembered: Bool
    let prefilledPersonID: UUID?

    init(
        scope: GroceryAddScope,
        need: Need?,
        prefilledName: String = "",
        initiallyRemembered: Bool = true,
        prefilledPersonID: UUID? = nil
    ) {
        self.scope = scope
        self.need = need
        self.needID = need?.id
        self.originalCategoryID = need?.item?.category?.id
            ?? (need?.kind == NeedKind.oneTime.rawValue ? need?.oneTimeCategory?.id : nil)
        self.prefilledName = prefilledName
        self.initiallyRemembered = initiallyRemembered
        self.prefilledPersonID = prefilledPersonID
    }
}

private enum GroceryEditorField: Hashable {
    case name
    case catalogNotes
    case purchaseNotes
}

struct GroceryEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.needService) private var service
    @Environment(\.personalCart) private var personalCart
    @Environment(\.hapticFeedback) private var hapticFeedback
    @Environment(\.persistenceSelection) private var selection
    @Environment(\.homeEditorDraftStore) private var draftStore
    @Environment(\.persistencePresentation) private var presentation
    @State private var draftScope: (any EditorDraftScope)?
    @State private var draftLease: HomeEditorDraftStore.Lease?
    /// The values this editor opened with; a draft is restored only over the same values.
    @State private var draftBase: GroceryEditorDraft?
    @State private var draftLoaded = false
    @State private var draftFinished = false
    @FetchRequest(fetchRequest: NavigationFetchRequests.items()) private var items: FetchedResults<Item>
    @FetchRequest(fetchRequest: NavigationFetchRequests.needs()) private var needs: FetchedResults<Need>
    @FetchRequest(fetchRequest: NavigationFetchRequests.categories()) private var categories:
        FetchedResults<Category>
    @FetchRequest(fetchRequest: NavigationFetchRequests.stores()) private var stores: FetchedResults<Store>
    @FetchRequest(fetchRequest: NavigationFetchRequests.people()) private var people: FetchedResults<Person>
    @FetchRequest(fetchRequest: NavigationFetchRequests.lists()) private var lists:
        FetchedResults<GroceryList>
    @FetchRequest(fetchRequest: NavigationFetchRequests.households()) private var households:
        FetchedResults<Household>
    @State private var form: GroceryEditorForm
    @FocusState private var quantityFocused: Bool
    @State private var error: Error?
    @State private var allowDuplicate = false
    @State private var mode = GroceryEditorMode.initial
    @State private var conflictingNeedID: UUID?
    @State private var showingCategoryCreation = false
    @State private var showingStoreCreation = false
    @State private var didRequestInitialFocus = false
    @FocusState private var focusedField: GroceryEditorField?
    let target: GroceryEditorTarget
    let onSaved: (UUID, GroceryEditorSave, UUID?) -> Void
    let onFocusNeed: (UUID) -> Void
    let onRemoved: (UUID, GroceryAddScope) -> Void

    init(
        target: GroceryEditorTarget, onSaved: @escaping (UUID, GroceryEditorSave, UUID?) -> Void, onFocusNeed: @escaping (UUID) -> Void,
        onRemoved: @escaping (UUID, GroceryAddScope) -> Void
    ) {
        self.target = target
        self.onSaved = onSaved
        self.onFocusNeed = onFocusNeed
        self.onRemoved = onRemoved
        _form = State(initialValue: GroceryEditorForm(target: target))
    }

    private var isEditing: Bool { target.needID != nil }
    private var canonicalList: GroceryList? {
        GroceryRowScope.canonicalList(Array(lists), households: Array(households), selection: selection)
    }
    private var scopedItems: [Item] {
        GroceryRowScope.validItems(Array(items), canonicalList: canonicalList)
    }
    private var canonicalNeed: Need? {
        guard let needID = target.needID else { return nil }
        return GroceryRowScope.validNeeds(Array(needs), canonicalList: canonicalList).first {
            $0.id == needID && $0.objectID == target.need?.objectID && !$0.archived
        }
    }
    private var scopedPeople: [Person] {
        GroceryRowScope.validPeople(Array(people), canonicalList: canonicalList)
    }
    private var scopeValid: Bool {
        guard presentation?.isActive != false, service != nil, let householdID = target.scope.householdID,
            let listID = target.scope.listID, let canonicalList,
            selection.householdID == householdID, selection.listID == listID,
            canonicalList.id == listID, canonicalList.household?.id == householdID
        else { return false }
        guard isEditing else { return true }
        guard let need = canonicalNeed else { return false }
        if form.remembered {
            return need.kind == NeedKind.remembered.rawValue && scopedItems.contains { $0 == need.item }
        }
        return need.isUnpromotedOneTime
    }
    private var personSelectionValid: Bool {
        guard let personID = form.personID else { return true }
        if scopedPeople.contains(where: { $0.id == personID && !$0.isArchived }) { return true }
        return canonicalNeed?.person?.id == personID &&
            scopedPeople.contains(where: { $0.id == personID && $0.isArchived })
    }
    /// Whether the form's values can be written, ignoring whether a write is running.
    private var formValid: Bool {
        guard scopeValid, form.isQuantityValid, personSelectionValid else { return false }
        if mode.promotion == .existing {
            return selectedCatalogItem != nil
        }
        return !CatalogProjection.normalizedName(form.name).isEmpty
    }
    private var canSave: Bool { mode.acceptsEdits && formValid }
    /// The check `enterPromotion` applies, also applied to a restored draft's promotion.
    private var promotionEligible: Bool {
        isEditing && scopeValid && canonicalNeed?.kind == NeedKind.oneTime.rawValue
    }
    private var promotionChoice: Binding<GroceryPromotionChoice> {
        Binding(get: { mode.promotion ?? .create }, set: { mode.choosePromotion($0) })
    }
    private var scopedCategories: [Category] {
        GroceryRowScope.validCategories(Array(categories), canonicalList: canonicalList)
    }
    private var activeStoreIDs: Set<UUID> {
        Set(GroceryRowScope.validStores(Array(stores), canonicalList: canonicalList)
            .filter { !$0.isArchived }.map(\.id))
    }
    private var activeRememberedNeeds: ActiveRememberedNeedIndex {
        let validItems = Set(scopedItems.map(\.objectID))
        return ActiveRememberedNeedIndex(needs: Array(needs), canonicalList: canonicalList,
            outstandingNeedIDs: personalCart?.outstandingNeedIDs) { validItems.contains($0.objectID) }
    }
    private var suggestedItems: [Item] {
        guard scopeValid, !isEditing, form.remembered else { return [] }
        let activeNeeds = activeRememberedNeeds
        let eligibleItems = scopedItems.filter { item in
            !activeNeeds.isAmbiguous(item.id) &&
            CatalogProjection.textMatches(item.name, query: target.scope.textFilter) &&
                (!target.scope.urgentOnly ||
                    activeNeeds[item.id]?.urgency == NeedUrgency.urgent.rawValue)
        }
        let itemsByID = Dictionary(uniqueKeysWithValues: eligibleItems.map { ($0.id, $0) })
        let suggestions = CatalogSuggestionMatcher.suggestions(
            for: form.name,
            candidates: eligibleItems.map {
                CatalogSuggestionCandidate(
                    id: $0.id,
                    name: $0.name,
                    categoryID: $0.category?.id,
                    explicitStoreIDs: Set($0.stores?.map(\.id) ?? []),
                    anyStore: $0.anyStore,
                    isArchived: $0.isArchived
                )
            },
            purchaseFilter: PurchaseFilter(
                selectedStoreID: target.scope.selectedStoreID,
                includedStoreIDs: target.scope.includedStoreIDs,
                excludedStoreIDs: target.scope.excludedStoreIDs
            ),
            activeStoreIDs: activeStoreIDs,
            categoryID: target.scope.categoryID
        )
        return suggestions.compactMap { itemsByID[$0.candidate.id] }
    }
    private var promotionCatalogMatches: [Item] {
        let query = CatalogProjection.normalizedName(form.catalogSearch)
        return scopedItems.filter { item in
            !item.isArchived && (query.isEmpty || CatalogProjection.normalizedName(item.name).contains(query))
        }
    }
    private var selectedCatalogItem: Item? {
        guard let selectedCatalogItemID = form.selectedCatalogItemID else { return nil }
        return promotionCatalogMatches.first { $0.id == selectedCatalogItemID }
            ?? scopedItems.first { $0.id == selectedCatalogItemID && !$0.isArchived }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if mode.promotion == .existing {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(selectedCatalogItem?.name ?? "Choose an item from Catalog")
                            Text("The selected item’s name and saved Catalog details are read-only.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .shoppingMultilineText()
                        }
                        .accessibilityIdentifier("shopping.grocery.promotion.selectedName")
                    } else {
                        TextField("Item name", text: $form.name)
                            .accessibilityIdentifier("shopping.grocery.name")
                            .focused($focusedField, equals: .name)
                            .submitLabel(.done)
                            .onSubmit { focusedField = nil }
                    }
                    ShoppingQuantityField(text: $form.quantityText, focus: $quantityFocused,
                                          identifier: "shopping.grocery.quantity")
                } footer: {
                    if !form.isQuantityValid {
                        Text("Use a number from 1 to 99, or leave blank.")
                    }
                }
                Section {
                    if isEditing {
                        Label(
                            form.remembered ? "Remembered item" : "One-time item",
                            systemImage: form.remembered ? "bookmark" : "1.circle"
                        ).accessibilityIdentifier(
                            form.remembered ? "shopping.grocery.remembered" : "shopping.grocery.oneTime")
                    } else if target.need?.kind == NeedKind.oneTime.rawValue {
                        Label("One-time item", systemImage: "1.circle").accessibilityIdentifier(
                            "shopping.grocery.oneTime")
                    } else {
                        Toggle("Remember this item", isOn: $form.remembered).accessibilityIdentifier(
                            "shopping.grocery.remembered")
                    }
                    if !form.remembered && !mode.isPromoting {
                        Text("This item won’t be remembered in Catalog.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .shoppingMultilineText()
                    }
                    if form.remembered || mode.promotion == .create {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Item notes")
                                .font(.subheadline).fontWeight(.semibold)
                                .shoppingMultilineText()
                                .accessibilityIdentifier("shopping.grocery.catalogNotesHeading")
                            TextField(
                                "Saved for future needs",
                                text: $form.catalogNotes,
                                axis: .vertical
                            )
                            .lineLimit(2...4)
                            .focused($focusedField, equals: .catalogNotes)
                            .accessibilityIdentifier("shopping.grocery.catalogNotes")
                        }
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text(form.remembered ? "Temporary notes" : "Notes")
                            .font(.subheadline).fontWeight(.semibold)
                            .shoppingMultilineText()
                            .accessibilityIdentifier("shopping.grocery.purchaseNotesHeading")
                        TextField(
                            form.remembered ? "Only for this need" : "Notes for this one-time need",
                            text: $form.purchaseNotes,
                            axis: .vertical
                        )
                        .lineLimit(2...4)
                        .focused($focusedField, equals: .purchaseNotes)
                        .accessibilityIdentifier("shopping.grocery.purchaseNotes")
                    }
                }
                if !isEditing { matches }
                if isEditing, !form.remembered {
                    promotionSection
                }
                Section {
                    Toggle("Urgent", isOn: Binding(
                        get: { form.urgency == .urgent },
                        set: { form.urgency = $0 ? .urgent : .normal }
                    ))
                    .accessibilityIdentifier("shopping.grocery.urgency")
                    Picker("Person", selection: $form.personID) {
                        Text("No person").tag(UUID?.none)
                        ForEach(scopedPeople.filter { !$0.isArchived }, id: \.objectID) { person in
                            Text(person.name).tag(Optional(person.id))
                        }
                        if let personID = form.personID,
                           !scopedPeople.contains(where: { $0.id == personID && !$0.isArchived }) {
                            if let person = scopedPeople.first(where: { $0.id == personID }) {
                                Text("\(person.name) (archived)").tag(Optional(personID))
                            } else {
                                Text("Person unavailable").tag(Optional(personID))
                            }
                        }
                    }
                    .accessibilityIdentifier("shopping.grocery.person")
                    if !personSelectionValid {
                        Text("This person is no longer available. Choose another person or No person.")
                            .font(.footnote).foregroundStyle(.secondary)
                            .shoppingMultilineText()
                            .accessibilityIdentifier("shopping.grocery.personUnavailable")
                    }
                }
                if mode.promotion != .existing {
                    IntelligentCategoryPicker(
                        selection: $form.categoryID,
                        itemName: form.name,
                        categories: scopedCategories,
                        householdID: target.scope.householdID,
                        listID: target.scope.listID,
                        onAddCategory: { showingCategoryCreation = true }
                    )
                    PurchaseRulesPicker(
                        storeIDs: $form.storeIDs, anyStore: $form.anyStore, householdID: target.scope.householdID,
                        listID: target.scope.listID, onAddStore: { showingStoreCreation = true })
                }
                if !scopeValid {
                    Text(
                        "This item or household is no longer available. Your draft has been kept; close it and try again."
                    )
                    .foregroundStyle(.secondary)
                    .shoppingMultilineText()
                }
                if let error {
                    Text(message(for: error))
                        .foregroundStyle(.red)
                        .shoppingMultilineText()
                    if case NeedServiceError.catalogNameCollision = error {
                        if mode.isPromoting { collisionChoices }
                        Button("Create distinct item") {
                            allowDuplicate = true
                            save()
                        }
                        .frame(minHeight: ShoppingListMetrics.minimumRowHeight)
                        .accessibilityIdentifier("shopping.grocery.createDistinct")
                    }
                    if let conflictingNeedID,
                       let conflictingNeed = activeRememberedNeed(id: conflictingNeedID) {
                        Button("View existing item") { onFocusNeed(conflictingNeed.id) }
                            .frame(minHeight: ShoppingListMetrics.minimumRowHeight)
                            .accessibilityIdentifier("shopping.grocery.promotion.viewConflict")
                    }
                }
                if isEditing {
                    Button("Remove item", systemImage: "trash", role: .destructive) { remove() }
                        .disabled(!scopeValid)
                        .accessibilityIdentifier("shopping.grocery.remove")
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .disabled(!mode.acceptsEdits)
            .navigationTitle(isEditing ? "Edit item" : "Add item")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { finishEditing() }
                        .disabled(mode.isInFlight)
                        .accessibilityIdentifier("shopping.grocery.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    if mode.mutation == .saving {
                        ProgressView().accessibilityLabel("Saving item")
                    } else {
                        Button(
                            mode.isPromoting ? "Remember" : "Save",
                            systemImage: "checkmark",
                            action: save
                        )
                        .disabled(!canSave)
                        .accessibilityIdentifier("shopping.grocery.save")
                    }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { focusedField = nil; quantityFocused = false }
                        .accessibilityIdentifier("shopping.grocery.keyboardDone")
                }
            }
            .sheet(isPresented: $showingCategoryCreation) {
                CategoryCreationView(
                    householdID: target.scope.householdID,
                    listID: target.scope.listID
                ) { form.categoryID = $0 }
            }
            .sheet(isPresented: $showingStoreCreation) {
                StoreCreationView(
                    householdID: target.scope.householdID,
                    listID: target.scope.listID
                ) { id in
                    if form.storeIDs.isEmpty { form.anyStore = false }
                    form.storeIDs.insert(id)
                }
            }
            .onAppear {
                restoreDraft()
                guard !isEditing, !didRequestInitialFocus else { return }
                didRequestInitialFocus = true
                DispatchQueue.main.async { focusedField = .name }
            }
            .onChange(of: form.name) { _, _ in allowDuplicate = false; error = nil }
            .onChange(of: draftValues) { _, _ in retainDraft() }
            .onChange(of: form.quantityText) { _, _ in
                form.quantityTextChanged()
                retainDraft()
            }
            // Drafts are crash and home-switch recovery only: any dismissal in the open home ends it.
            .onDisappear { if presentation?.isActive == false { retainDraft() } else { clearDraft() } }
            .onChange(of: mode.promotion) { _, _ in
                allowDuplicate = false
                conflictingNeedID = nil
                error = nil
            }
        }
        .interactiveDismissDisabled(mode.isInFlight)
        .environment(\.homeEditorParentKey, draftKey)
    }

    private var draftKey: String { "grocery." + (target.needID?.uuidString ?? "new") }

    private var draftValues: GroceryEditorDraft { form.draft(mode: mode) }

    private func restoreDraft() {
        guard !draftLoaded else { return }
        draftLoaded = true
        draftScope = selection.draftScope
        guard let draftScope, let draftStore else { return }
        let lease = draftStore.open(scope: draftScope, editor: draftKey), base = draftValues
        draftLease = lease
        draftBase = base
        do {
            guard let value = try draftStore.restore(GroceryEditorDraft.self, base: base, lease: lease) else { return }
            form.restore(value)
            // A draft can outlive the one-time need it was promoting.
            mode.restorePromotion(isPromoting: value.isPromotingOneTime, choice: value.promotionChoice,
                eligible: promotionEligible)
        } catch { self.error = error }
    }

    private func retainDraft() {
        guard draftLoaded, !draftFinished, let draftLease, let draftBase, let draftStore else { return }
        do { try draftStore.save(draftValues, base: draftBase, lease: draftLease) }
        catch { self.error = error }
    }

    private func clearDraft() {
        draftFinished = true
        if let draftLease { draftStore?.finish(draftLease) }
    }

    private func finishEditing() {
        clearDraft()
        dismiss()
    }

    @ViewBuilder
    private var promotionSection: some View {
        if let promotion = mode.promotion {
            Section("Remember this item") {
                Picker("Save to Catalog", selection: promotionChoice) {
                    Text("Create new").tag(GroceryPromotionChoice.create)
                        .accessibilityIdentifier("shopping.grocery.promotion.choice.create")
                    Text("Use existing").tag(GroceryPromotionChoice.existing)
                        .accessibilityIdentifier("shopping.grocery.promotion.choice.existing")
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("shopping.grocery.promotion.choice")

                if promotion == .create {
                    Text("The item name, category, and purchase rules in this editor will become a new Catalog item. Notes, quantity, and urgency stay with this item.")
                        .font(.footnote).foregroundStyle(.secondary)
                } else {
                    TextField("Search Catalog", text: $form.catalogSearch)
                        .accessibilityIdentifier("shopping.grocery.promotion.search")
                    if promotionCatalogMatches.isEmpty {
                        Text("No active Catalog items match your search.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    ForEach(promotionCatalogMatches, id: \.objectID) { item in
                        Button { form.selectedCatalogItemID = item.id; error = nil } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(item.name)
                                    Text(catalogSummary(item))
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if form.selectedCatalogItemID == item.id {
                                    Image(systemName: "checkmark.circle.fill")
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .frame(minHeight: ShoppingListMetrics.minimumRowHeight)
                        .accessibilityIdentifier("shopping.grocery.promotion.item.\(item.id.uuidString)")
                    }
                    if let item = selectedCatalogItem {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Saved Catalog details").font(.headline)
                            Text(catalogSummary(item))
                            if !item.notes.isEmpty { Text(item.notes).foregroundStyle(.secondary) }
                            Text("These saved details won’t be changed.")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                        .accessibilityIdentifier("shopping.grocery.promotion.selectedMetadata")
                    }
                }
                Button("Keep as one-time") { exitPromotion() }
                    .frame(minHeight: ShoppingListMetrics.minimumRowHeight)
                    .accessibilityIdentifier("shopping.grocery.promotion.keepOneTime")
            }
        } else {
            Section {
                Button("Remember this item") { enterPromotion() }
                    .frame(minHeight: ShoppingListMetrics.minimumRowHeight)
                    .accessibilityIdentifier("shopping.grocery.promotion.start")
            } footer: {
                Text("Review Catalog details before saving. Nothing changes until you tap Remember.")
            }
        }
    }

    @ViewBuilder
    private var collisionChoices: some View {
        if let serviceError = error as? NeedServiceError,
           case .catalogNameCollision(let ids) = serviceError {
            ForEach(scopedItems.filter { ids.contains($0.id) && !$0.isArchived }, id: \.objectID) { item in
                Button("Use existing \(item.name)") {
                    mode.choosePromotion(.existing)
                    form.selectedCatalogItemID = item.id
                    error = nil
                }
                .frame(minHeight: ShoppingListMetrics.minimumRowHeight)
                .accessibilityIdentifier("shopping.grocery.promotion.collision.\(item.id.uuidString)")
            }
        }
    }

    @ViewBuilder
    private var matches: some View {
        if !suggestedItems.isEmpty {
            Section {
                ForEach(suggestedItems, id: \.objectID) { item in
                    let status = needStatus(item)
                    let details = catalogSummary(item)
                    VStack(alignment: .leading, spacing: 8) {
                        Button { selectSuggestion(item.id) } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                ShoppingStatusRowLabel(name: item.name, status: status.label)
                                Text(details)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.borderless)
                        .frame(minHeight: ShoppingListMetrics.minimumRowHeight)
                        .accessibilityLabel(
                            status == .notNeeded
                                ? "Need again \(item.name)"
                                : "Edit current \(item.name)"
                        )
                        .accessibilityValue(status.accessibilityValue(details: details))
                        .accessibilityIdentifier(suggestionIdentifier(item))
                        if status == .inCart {
                            needAgainButton(item)
                        }
                    }
                }
            } header: {
                Text("Suggestions")
            } footer: {
                if let selectedStoreName = target.scope.selectedStoreName {
                    Text("Showing saved items available for \(selectedStoreName). Clear the store on Groceries to reuse other Catalog items.")
                } else {
                    Text("Choosing a suggestion is explicit. Typing does not change your Catalog or grocery list.")
                }
            }
        }
    }

    private func needAgainButton(_ item: Item) -> some View {
        Button("Need again \(item.name)") { needAgain(item) }
            .buttonStyle(.borderless)
            .frame(minHeight: ShoppingListMetrics.minimumRowHeight)
            .disabled(!scopeValid)
            .accessibilityIdentifier("shopping.grocery.needAgain.\(item.id.uuidString)")
    }

    private func needStatus(_ item: Item) -> CatalogNeedStatus {
        CatalogNeedStatus(activeNeed: activeRememberedNeeds[item.id], personalCart: personalCart)
    }

    private func suggestionIdentifier(_ item: Item) -> String {
        if let need = activeRememberedNeeds[item.id] {
            return "shopping.grocery.activeMatch.\(need.id.uuidString)"
        }
        return "shopping.grocery.suggestion.\(item.id.uuidString)"
    }

    /// Where the editor shows the items a name collides with, if anywhere.
    enum CollisionMatches { case above, below, none }

    static func collisionMessage(shownMatches: CollisionMatches) -> String {
        let lead = "A remembered item already has this name."
        switch shownMatches {
        case .above: return "\(lead) Choose an existing match above or explicitly create a distinct item."
        case .below: return "\(lead) Use an existing item below or explicitly create a distinct item."
        case .none: return "\(lead) Change the name or explicitly create a distinct item."
        }
    }

    /// Mirrors what the form shows: `collisionChoices` below the message while promoting, Suggestions above it otherwise.
    private func shownCollisionMatches(_ ids: [UUID]) -> CollisionMatches {
        if mode.isPromoting {
            return scopedItems.contains { ids.contains($0.id) && !$0.isArchived } ? .below : .none
        }
        return suggestedItems.contains { ids.contains($0.id) } ? .above : .none
    }

    private func message(for error: Error) -> String {
        guard let serviceError = error as? NeedServiceError else { return error.localizedDescription }
        switch serviceError {
        case .catalogNameCollision(let ids):
            return Self.collisionMessage(shownMatches: shownCollisionMatches(ids))
        case .activeRememberedNeedConflict:
            return
                "That Catalog item is already on the current list. Both items were kept; you can view the existing item or choose another Catalog item."
        case .invalidQuantity:
            return "Enter a quantity from 1 to 99, or clear it."
        case .invalidName:
            return "Enter an item name."
        case .storeNotFound, .invalidStoreIdentity:
            return "A selected store is unavailable. Choose an active store or Any store and try again."
        case .categoryNotFound:
            return "This category is unavailable. Choose another category or Uncategorized."
        case .itemArchived:
            return "This item is archived in Catalog. Restore it there before adding it again."
        case .activeRememberedNeedDuplicates, .invalidCatalogIdentity, .invalidOccurrenceIdentity:
            return
                "This item has conflicting saved records. Your draft has been kept and nothing was changed."
        case .scopeChanged, .householdNotFound, .listNotFound, .itemNotFound, .needNotFound:
            return
                "The item or household changed. Your draft has been kept; close it and reopen the current item."
        default:
            return "The item could not be saved. Your draft has been kept; try again."
        }
    }

    private func values() -> RememberedNeedValues {
        RememberedNeedValues(quantity: form.quantity.map(Int64.init), purchaseNotes: form.purchaseNotes, urgency: form.urgency)
    }

    private func save() {
        guard canSave, mode.begin(.saving) else { return }
        Task { await saveItem() }
    }

    @MainActor
    private func saveItem() async {
        defer {
            allowDuplicate = false
            mode.finish()
        }
        guard formValid, let service, let householdID = target.scope.householdID,
            let listID = target.scope.listID
        else { return }
        if mode.isPromoting {
            await promoteOneTime()
            return
        }
        do {
            let savedID: UUID
            let save: GroceryEditorSave = target.needID != nil ? .edited
                : form.remembered ? .addedCatalogItem : .addedOneTime
            let catalog = CatalogItemValues(
                name: form.name, notes: form.catalogNotes, categoryID: form.categoryID,
                anyStore: form.anyStore, storeIDs: form.storeIDs)
            let needValues = values()
            let personID = form.personID, allowDuplicate = self.allowDuplicate
            let savedCategoryID = form.categoryID
            if let needID = target.needID {
                if form.remembered {
                    try await service.saveRememberedGrocery(
                        needID: needID, householdID: householdID,
                        listID: listID, catalog: catalog, need: needValues,
                        personID: personID,
                        allowingCatalogNameCollision: allowDuplicate)
                } else {
                    try await service.saveOneTimeGrocery(
                        needID: needID, householdID: householdID,
                        listID: listID, title: form.name, categoryID: form.categoryID, storeIDs: form.storeIDs,
                        anyStore: form.anyStore, need: needValues, personID: personID)
                }
                savedID = needID
            } else if form.remembered {
                savedID = try await BlockingWriterWork.run {
                    try service.createRememberedGrocery(householdID: householdID, listID: listID,
                        catalog: catalog, need: needValues, personID: personID,
                        allowingCatalogNameCollision: allowDuplicate).needID
                }
            } else {
                let title = form.name, notes = form.purchaseNotes, categoryID = form.categoryID
                let storeIDs = form.storeIDs, anyStore = form.anyStore
                let quantity = form.quantity.map(Int64.init), urgency = form.urgency
                savedID = try await BlockingWriterWork.run {
                    try service.addOneTimeNeed(title: title, notes: notes, categoryID: categoryID,
                        storeIDs: storeIDs, anyStore: anyStore, quantity: quantity, urgency: urgency,
                        personID: personID, householdID: householdID, listID: listID)
                }
            }
            finishCommittedWrite(householdID: householdID, listID: listID) {
                hapticFeedback.play(.success)
                onSaved(savedID, save, savedCategoryID)
            }
        } catch { self.error = error }
    }

    /// Ends editing after a committed write. The callback runs only while the editor's
    /// household and list are still selected, but the editor always ends: a committed
    /// create must never be offered a second Save.
    private func finishCommittedWrite(householdID: UUID, listID: UUID, notify: () -> Void) {
        mode.commit()
        clearDraft()
        if presentation?.isActive != false, selection.householdID == householdID, selection.listID == listID {
            notify()
        }
        finishEditing()
    }

    private func enterPromotion() {
        guard promotionEligible else { return }
        mode.enterPromotion(eligible: true)
        guard mode.promotion == .create else { return }
        form.catalogSearch = ""
        form.selectedCatalogItemID = nil
        conflictingNeedID = nil
        allowDuplicate = false
        error = nil
    }

    private func exitPromotion() {
        guard mode.acceptsEdits else { return }
        mode.exitPromotion()
        form.selectedCatalogItemID = nil
        conflictingNeedID = nil
        allowDuplicate = false
        error = nil
    }

    private func promoteOneTime() async {
        defer { allowDuplicate = false }
        guard let promotion = mode.promotion, formValid, let service, let needID = target.needID,
              let householdID = target.scope.householdID, let listID = target.scope.listID else { return }
        do {
            let savedCategoryID: UUID?
            let needValues = values(), personID = form.personID, allowDuplicate = self.allowDuplicate
            switch promotion {
            case .create:
                let selectedCategoryID = form.categoryID
                let catalog = CatalogItemValues(
                    name: form.name, notes: form.catalogNotes, categoryID: selectedCategoryID,
                    anyStore: form.anyStore, storeIDs: form.storeIDs
                )
                _ = try await BlockingWriterWork.run {
                    try service.rememberOneTimeGroceryCreatingItem(
                        needID: needID, householdID: householdID, listID: listID,
                        catalog: catalog, need: needValues, personID: personID,
                        allowingCatalogNameCollision: allowDuplicate)
                }
                savedCategoryID = selectedCategoryID
            case .existing:
                guard let item = selectedCatalogItem else { return }
                let itemID = item.id, itemCategoryID = item.category?.id
                _ = try await BlockingWriterWork.run {
                    try service.rememberOneTimeGrocery(
                        needID: needID, householdID: householdID, listID: listID,
                        existingItemID: itemID, need: needValues, personID: personID)
                }
                savedCategoryID = itemCategoryID
            }
            finishCommittedWrite(householdID: householdID, listID: listID) {
                hapticFeedback.play(.success)
                onSaved(needID, .edited, savedCategoryID)
            }
        } catch {
            self.error = error
            if case NeedServiceError.activeRememberedNeedConflict(let needID) = error {
                conflictingNeedID = needID
            } else {
                conflictingNeedID = nil
            }
        }
    }

    private func activeRememberedNeed(id: UUID) -> Need? {
        GroceryRowScope.validNeeds(Array(needs), canonicalList: canonicalList).first {
            $0.id == id && !$0.archived && $0.kind == NeedKind.remembered.rawValue && $0.item != nil
        }
    }

    private func catalogSummary(_ item: Item) -> String {
        let validCategories = GroceryRowScope.validCategories(Array(categories), canonicalList: canonicalList)
        let category: String
        if let itemCategory = item.category {
            category = validCategories.contains(itemCategory) ? itemCategory.name : "Unavailable category"
        } else {
            category = "Uncategorized"
        }
        let purchaseRule: String
        let validStores = GroceryRowScope.validStores(Array(stores), canonicalList: canonicalList)
        let savedStoreLabels = validStores.filter { (item.stores ?? []).contains($0) }
            .map { $0.isArchived ? "\($0.name) (archived)" : $0.name }
        purchaseRule = CatalogSuggestionPurchaseSummary.text(
            anyStore: item.anyStore,
            savedStoreLabels: savedStoreLabels,
            hasSavedStores: !(item.stores ?? []).isEmpty
        )
        return "\(category) · \(purchaseRule)"
    }

    private func selectSuggestion(_ itemID: UUID) {
        guard scopeValid, let item = suggestedItems.first(where: { $0.id == itemID }) else { return }
        applySuggestion(item, renewCarted: false)
    }

    private func needAgain(_ item: Item) {
        guard scopeValid, suggestedItems.contains(item) else { return }
        applySuggestion(item, renewCarted: true)
    }

    private func applySuggestion(_ item: Item, renewCarted: Bool) {
        guard scopeValid, suggestedItems.contains(item), let service,
              let householdID = target.scope.householdID, let listID = target.scope.listID,
              mode.begin(.applyingSuggestion) else { return }
        let expectedNeed = activeRememberedNeeds[item.id]
        let itemID = item.id, itemRevision = item.revision, itemCategoryID = item.category?.id
        let expectedNeedID = expectedNeed?.id, expectedNeedRevision = expectedNeed?.revision
        let purchaseFilter = PurchaseFilter(selectedStoreID: target.scope.selectedStoreID,
            includedStoreIDs: target.scope.includedStoreIDs, excludedStoreIDs: target.scope.excludedStoreIDs)
        let categoryID = target.scope.categoryID, textFilter = target.scope.textFilter
        let urgentOnly = target.scope.urgentOnly, renewLegacyCart = personalCart == nil && renewCarted
        let personID = form.personID
        Task {
            defer { mode.finish() }
            do {
                let result = try await BlockingWriterWork.run {
                    try service.applyCatalogSuggestion(itemID: itemID, itemRevision: itemRevision,
                        expectedNeedID: expectedNeedID, expectedNeedRevision: expectedNeedRevision,
                        listID: listID, householdID: householdID, purchaseFilter: purchaseFilter,
                        categoryID: categoryID, textFilter: textFilter, urgentOnly: urgentOnly,
                        renewCarted: renewLegacyCart, personID: personID)
                }
                switch result {
                case .added(let needID):
                    finishCommittedWrite(householdID: householdID, listID: listID) {
                        onSaved(needID, .addedCatalogItem, itemCategoryID)
                    }
                case .renewed(let needID):
                    // Renewing a legacy cart flag only moves the grocery out of the cart.
                    finishCommittedWrite(householdID: householdID, listID: listID) {
                        onSaved(needID, .movedOutOfCart, itemCategoryID)
                    }
                case .focusExisting(let needID):
                    guard presentation?.isActive != false,
                          selection.householdID == householdID, selection.listID == listID else { return }
                    if renewCarted, let personalCart,
                       let entry = personalCart.entries.first(where: { $0.needID == needID }) {
                        try await personalCart.uncart(entry).value
                        finishCommittedWrite(householdID: householdID, listID: listID) {
                            onSaved(needID, .movedOutOfCart, itemCategoryID)
                        }
                    } else {
                        clearDraft()
                        onFocusNeed(needID)
                    }
                }
            } catch { self.error = error }
        }
    }

    private func remove() {
        guard scopeValid, let service, let need = canonicalNeed,
              let householdID = target.scope.householdID,
              let listID = target.scope.listID, mode.begin(.removing) else { return }
        let needID = need.id, revision = need.revision, scope = target.scope
        Task {
            defer { mode.finish() }
            do {
                let operationID = try await BlockingWriterWork.run {
                    try service.removeNeed(needID: needID, householdID: householdID,
                        listID: listID, expectedRevision: revision)
                }
                finishCommittedWrite(householdID: householdID, listID: listID) {
                    // The same warning as the row's Remove swipe (SHOPPING-427).
                    hapticFeedback.play(.warning)
                    onRemoved(operationID, scope)
                }
            } catch { self.error = error }
        }
    }

}

private struct GroceryEditorPreview: View {
    @Environment(\.persistenceSelection) private var selection

    var body: some View {
        GroceryEditorView(
            target: GroceryEditorTarget(
                scope: GroceryAddScope(
                    householdID: selection.householdID, listID: selection.listID, selectedStoreID: nil,
                    selectedStoreName: nil), need: nil),
            onSaved: { _, _, _ in }, onFocusNeed: { _ in }, onRemoved: { _, _ in }
        )
    }
}

#Preview("Add item") { ShoppingPreviewHost(.populated) { GroceryEditorPreview() } }
