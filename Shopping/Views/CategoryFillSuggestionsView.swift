import CoreData
import SwiftUI

struct CategoryFillSuggestionsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.hapticFeedback) private var hapticFeedback
    @Environment(\.managedObjectContext) private var viewContext
    @Environment(\.needService) private var service
    @Environment(\.persistenceSelection) private var persistenceSelection
    @Environment(\.personalCart) private var personalCart

    let categoryID: UUID
    let categoryName: String
    let purchaseFilter: PurchaseFilter
    /// Urgent under Groceries' `Urgent only`, so the added items stay in view.
    let newNeedUrgency: NeedUrgency
    /// Receives the names put on the list.
    let onAdded: ([String]) -> Void

    @State private var candidates: [CategoryFillCandidate] = []
    @State private var categoryRevision: Int64?
    @State private var selectedItemIDs: Set<UUID> = []
    @State private var isLoading = true
    @State private var loadFailed = false
    @State private var isAdding = false
    @State private var loadRevision = 0
    @State private var notice: CategoryFillNotice?

    var body: some View {
        NavigationStack {
            Group {
                switch CategoryFillContent(isLoading: isLoading, loadFailed: loadFailed, candidates: candidates) {
                case .loading:
                    ProgressView("Finding saved items…")
                case .loadFailed:
                    // A failed read is not an empty category (SHOPPING-482).
                    ContentUnavailableView {
                        Label("Couldn’t Load Suggestions", systemImage: "exclamationmark.triangle")
                    } description: {
                        Text(CategoryFillNotice.loadFailed.message)
                    } actions: {
                        Button("Try Again") { loadCandidates() }
                            .accessibilityIdentifier("shopping.category.fill.retry")
                    }
                case .empty:
                    ContentUnavailableView(
                        "No Saved Items to Add",
                        systemImage: "checkmark.circle",
                        description: Text("Every eligible \(categoryName) item is already on the list, or there are no saved items in this category yet.")
                    )
                case .candidates:
                    List(candidates) { candidate in
                        candidateRow(candidate)
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .navigationTitle(categoryName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(addButtonTitle, action: addSelectedItems)
                        .disabled(selectedItemIDs.isEmpty || isLoading || loadFailed || isAdding)
                        .accessibilityIdentifier("shopping.category.fill.add")
                }
            }
            .overlay {
                if isAdding {
                    ProgressView()
                        .padding()
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                }
            }
            .alert(notice?.title ?? "", isPresented: Binding(
                get: { notice != nil },
                set: { if !$0 { notice = nil } }
            ), presenting: notice) { _ in
                Button("OK", role: .cancel) {}
            } message: { notice in
                Text(notice.message)
            }
            .task { loadCandidates() }
        }
        .interactiveDismissDisabled(isAdding)
    }

    private var addButtonTitle: String {
        selectedItemIDs.isEmpty ? "Add" : "Add \(selectedItemIDs.count)"
    }

    private func candidateRow(_ candidate: CategoryFillCandidate) -> some View {
        let isSelected = selectedItemIDs.contains(candidate.itemID)
        return Button {
            toggle(candidate.itemID)
        } label: {
            HStack {
                Text(candidate.name)
                    .foregroundStyle(.primary)
                Spacer()
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(candidate.name)
        .accessibilityValue(isSelected ? "Selected" : "Not selected")
    }

    private func toggle(_ itemID: UUID) {
        if selectedItemIDs.remove(itemID) == nil {
            selectedItemIDs.insert(itemID)
        }
        hapticFeedback.play(.lightImpact)
    }

    private func loadCandidates() {
        guard FoundationModelCategoryClassifier.availability().allowsSuggestions else {
            dismiss()
            return
        }
        guard let coordinator = viewContext.persistentStoreCoordinator else {
            isLoading = false
            loadFailed = true
            notice = .loadFailed
            return
        }
        loadRevision += 1
        let revision = loadRevision
        let selection = persistenceSelection
        let outstandingNeedIDs = personalCart?.outstandingNeedIDs
        isLoading = true
        Task {
            do {
                let snapshot = try await CategoryFillCandidateLoader().loadInBackground(
                    coordinator: coordinator, selection: selection, categoryID: categoryID,
                    purchaseFilter: purchaseFilter, outstandingNeedIDs: outstandingNeedIDs)
                guard revision == loadRevision, persistenceSelection == selection else { return }
                candidates = snapshot.candidates
                categoryRevision = snapshot.categoryRevision
                loadFailed = false
                selectedItemIDs.formIntersection(Set(candidates.map(\.itemID)))
                isLoading = false
            } catch {
                guard revision == loadRevision else { return }
                isLoading = false
                loadFailed = true
                notice = .loadFailed
            }
        }
    }

    private func addSelectedItems() {
        guard FoundationModelCategoryClassifier.availability().allowsSuggestions else {
            dismiss()
            return
        }
        guard let service,
              let householdID = persistenceSelection.householdID,
              let listID = persistenceSelection.listID,
              let categoryRevision else {
            notice = .addFailed("The household changed. Open the suggestions again.")
            return
        }
        guard !isAdding else { return }
        isAdding = true
        let selected = candidates.filter { selectedItemIDs.contains($0.itemID) }
        let purchaseFilter = self.purchaseFilter, categoryID = self.categoryID
        let newNeedUrgency = self.newNeedUrgency
        Task {
            defer { isAdding = false }
            let counts = await Task.detached(priority: .userInitiated) { () -> ([String], Int) in
                var added: [String] = [], skipped = 0
                for candidate in selected {
                    do {
                        switch try service.applyCatalogSuggestion(itemID: candidate.itemID,
                            itemRevision: candidate.itemRevision, expectedNeedID: nil,
                            expectedNeedRevision: nil, listID: listID, householdID: householdID,
                            purchaseFilter: purchaseFilter, categoryID: categoryID,
                            expectedCategoryRevision: categoryRevision, textFilter: "",
                            urgentOnly: false, renewCarted: false, newNeedUrgency: newNeedUrgency) {
                        case .added: added.append(candidate.name)
                        case .renewed, .focusExisting: skipped += 1
                        }
                    } catch { skipped += 1 }
                }
                return (added, skipped)
            }.value
            guard persistenceSelection.householdID == householdID,
                  persistenceSelection.listID == listID else { return }
            let (added, skippedCount) = counts
            let addedCount = added.count
            guard addedCount > 0 else {
                notice = .addFailed("Those items changed or are already on the list. Nothing was added.")
                loadCandidates()
                return
            }
            hapticFeedback.play(.success)
            onAdded(added)
            if skippedCount == 0 {
                dismiss()
            } else {
                notice = .partiallyAdded(added: addedCount, skipped: skippedCount)
                loadCandidates()
            }
        }
    }
}

/// What the category fill sheet shows: a failed read is never presented as an empty category.
enum CategoryFillContent: Equatable {
    case loading, loadFailed, empty, candidates

    init(isLoading: Bool, loadFailed: Bool, candidates: [CategoryFillCandidate]) {
        if isLoading { self = .loading }
        else if loadFailed { self = .loadFailed }
        else if candidates.isEmpty { self = .empty }
        else { self = .candidates }
    }
}

/// An alert whose title states what actually happened: nothing loaded, nothing added, or only some added.
struct CategoryFillNotice: Equatable {
    let title: String
    let message: String

    static let loadFailed = CategoryFillNotice(title: "Couldn’t Load Suggestions",
        message: "The current category and saved items could not be read.")

    static func addFailed(_ message: String) -> CategoryFillNotice {
        CategoryFillNotice(title: "Couldn’t Add Items", message: message)
    }

    static func partiallyAdded(added: Int, skipped: Int) -> CategoryFillNotice {
        CategoryFillNotice(title: "Some Items Weren’t Added",
            message: "Added \(added). Skipped \(skipped) because they changed or were already on the list.")
    }
}

extension CategoryFillCandidate: Identifiable {
    var id: UUID { itemID }
}

#Preview {
    Text("Category fill suggestions require a configured household preview.")
}
