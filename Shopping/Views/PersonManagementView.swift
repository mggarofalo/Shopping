import CoreData
import SwiftUI

struct PersonManagementView: View {
    @Environment(\.needService) private var service
    @Environment(\.hapticFeedback) private var hapticFeedback
    @Environment(\.persistenceSelection) private var selection
    @Environment(\.persistencePresentation) private var presentation
    @Environment(\.homeEditorDraftStore) private var draftStore
    @FetchRequest(fetchRequest: NavigationFetchRequests.people()) private var people: FetchedResults<Person>
    @FetchRequest(fetchRequest: NavigationFetchRequests.lists()) private var lists: FetchedResults<GroceryList>
    @FetchRequest(fetchRequest: NavigationFetchRequests.households()) private var households: FetchedResults<Household>
    @State private var model = ManagementListModel(entity: .people)

    private var canonicalList: GroceryList? {
        GroceryRowScope.canonicalList(Array(lists), households: Array(households), selection: selection)
    }
    private var householdPeople: [Person] {
        GroceryRowScope.validPeople(Array(people), canonicalList: canonicalList)
    }
    private var activePeople: [Person] { householdPeople.filter { !$0.isArchived } }
    private var archivedPeople: [Person] { householdPeople.filter(\.isArchived) }
    private var selectionAvailable: Bool { service != nil && canonicalList?.household != nil }
    private var commandScope: ManagementCommandScope? { ManagementCommandScope(canonicalList: canonicalList) }

    private var commandContext: ManagementCommandContext? {
        service.map {
            ManagementCommandContext(service: $0, presentation: presentation, haptics: hapticFeedback,
                drafts: draftStore, draftScope: selection.draftScope)
        }
    }

    var body: some View {
        @Bindable var model = model
        Group {
            if model.editMode.isEditing { peopleList(selected: $model.selectedIDs) }
            else { peopleList(selected: nil) }
        }
        .listStyle(.insetGrouped)
        .environment(\.editMode, $model.editMode)
        .navigationTitle(model.editMode.isEditing ? "\(model.selectedIDs.count) Selected" : "People")
        .toolbar {
            ShoppingCollectionToolbar(
                isSelecting: model.editMode.isEditing, allSelected: model.selectedIDs == Set(householdPeople.map(\.id)),
                selectAvailable: selectionAvailable && !householdPeople.isEmpty, addAvailable: selectionAvailable,
                addTitle: "Add person", identifierPrefix: "shopping.people",
                select: { model.editMode = .active }, add: beginCreate, done: model.clearSelection,
                toggleAll: { model.toggleAll(visible: Set(householdPeople.map(\.id))) }
            )
        }
        .shoppingToastHost()
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if model.editMode.isEditing {
                VStack(spacing: 0) {
                    Divider()
                    HStack(spacing: 4) {
                        Button("Delete", systemImage: "trash", role: .destructive) { prepareBatch(.delete) }
                            .tint(.red)
                            .disabled(model.selectedIDs.isEmpty)
                            .accessibilityIdentifier("shopping.people.batchDelete")
                            .frame(maxWidth: .infinity, minHeight: ShoppingListMetrics.minimumRowHeight)
                            .confirmationDialog(
                                model.batchPreview.map(ManagementBatchCopy.title) ?? "Delete selected people?",
                                isPresented: Binding(get: { model.batchPreview != nil }, set: { if !$0 { model.batchPreview = nil } }),
                                titleVisibility: .visible
                            ) {
                                if let preview = model.batchPreview {
                                    Button("Delete", role: .destructive) { applyBatch(preview.token) }
                                }
                                Button("Cancel", role: .cancel) { model.batchPreview = nil }
                            } message: {
                                if let preview = model.batchPreview { Text(ManagementBatchCopy.message(preview)) }
                            }
                        Button("Archive", systemImage: "archivebox") { prepareBatch(.archive) }
                            .disabled(!selectedPeople.contains(where: { !$0.isArchived }))
                            .accessibilityIdentifier("shopping.people.batchArchive")
                            .frame(maxWidth: .infinity, minHeight: ShoppingListMetrics.minimumRowHeight)
                        Button("Restore", systemImage: "arrow.uturn.backward") { prepareBatch(.restore) }
                            .disabled(!selectedPeople.contains(where: \.isArchived))
                            .accessibilityIdentifier("shopping.people.batchRestore")
                            .frame(maxWidth: .infinity, minHeight: ShoppingListMetrics.minimumRowHeight)
                        Button("Edit", systemImage: "pencil") {
                            guard let person = selectedPeople.first else { return }
                            model.clearSelection()
                            beginRename(person)
                        }
                        .disabled(selectedPeople.count != 1)
                        .accessibilityIdentifier("shopping.people.batchEdit")
                        .frame(maxWidth: .infinity, minHeight: ShoppingListMetrics.minimumRowHeight)
                    }
                    .labelStyle(.iconOnly)
                    .frame(minHeight: ShoppingListMetrics.minimumRowHeight)
                    .disabled(model.batchPending || !selectionAvailable)
                    .padding(.horizontal)
                }
                .background(.bar)
            }
        }
        .alert("People updated", isPresented: Binding(
            get: { model.batchNotice != nil }, set: { if !$0 { model.batchNotice = nil } }
        )) { Button("OK", role: .cancel) {} } message: { Text(model.batchNotice ?? "") }
        .sheet(item: $model.editor, onDismiss: { model.editorError = nil }) { session in
            ManagementNameEditor(
                title: session.isCreating ? "Add person" : "Rename person",
                name: $model.editorName, fieldTitle: "Person name",
                fieldIdentifier: "shopping.people.name", saveLabel: "Save person",
                initiallyFocused: session.isCreating,
                unavailableMessage: session.isCreating
                    ? "This household is unavailable. Your draft is still here."
                    : "This person is no longer available. Your draft is still here.",
                available: isCurrent(session),
                busy: model.isSaving,
                onSave: { save(session) }, onCancel: { model.editor = nil },
                draftIdentity: model.entity.draftIdentity(session.targetID),
                errorMessage: model.editorError?.localizedDescription
            )
        }
        .alert("Couldn’t update people", isPresented: Binding(
            get: { model.error != nil }, set: { if !$0 { model.error = nil } }
        )) { Button("OK", role: .cancel) {} } message: { Text(model.error?.localizedDescription ?? "Unknown error") }
        .onChange(of: householdPeople.map(\.id)) { _, ids in model.keepSelection(in: ids) }
        .onDisappear(perform: model.clearSelection)
    }

    private func peopleList(selected: Binding<Set<UUID>>?) -> some View {
        List(selection: selected) {
            Section {
                ForEach(activePeople, id: \.objectID) { person in row(person).shoppingListRowInsets().tag(person.id) }
                    .onMove(perform: reorder)
            }
            if !archivedPeople.isEmpty {
                Section("Archived") {
                    ForEach(archivedPeople, id: \.objectID) { person in row(person).shoppingListRowInsets().tag(person.id) }
                }
            }
        }
    }

    private var removalTitle: String {
        guard let removal = model.removal else { return "Remove person?" }
        switch removal.action {
        case .archive: return "Archive \(removal.name)?"
        case .delete: return "Delete \(removal.name)?"
        case .keepArchived: return "Can’t delete \(removal.name)"
        }
    }

    private var selectedPeople: [Person] { householdPeople.filter { model.selectedIDs.contains($0.id) } }

    private func row(_ person: Person) -> some View {
        Group {
            if model.editMode.isEditing {
                personLabel(person)
            } else {
                Button { beginRename(person) } label: { personLabel(person) }
                    .buttonStyle(.plain)
            }
        }
        .shoppingItemRow()
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button { setArchived(person, !person.isArchived) } label: {
                Label(person.isArchived ? "Restore" : "Archive", systemImage: person.isArchived ? "arrow.uturn.backward" : "archivebox")
                    .labelStyle(.iconOnly)
            }
            .tint(person.isArchived ? .groceryAccentFill : .orange)
            .disabled(!selectionAvailable)
            .accessibilityIdentifier("shopping.people.archive.\(person.id.uuidString)")
            Button(role: .destructive) { beginRemoval(person) } label: {
                Label("Delete", systemImage: "trash").labelStyle(.iconOnly)
            }
            .disabled(!selectionAvailable)
            .accessibilityIdentifier("shopping.people.delete.\(person.id.uuidString)")
        }
        .contextMenu {
            if !model.editMode.isEditing {
                Button("Select", systemImage: "checkmark.circle") {
                    guard selectionAvailable, householdPeople.contains(person) else { return }
                    model.beginSelection(with: person.id)
                }
                .accessibilityIdentifier("shopping.people.contextSelect.\(person.id.uuidString)")
                Button(person.isArchived ? "Restore" : "Archive",
                       systemImage: person.isArchived ? "arrow.uturn.backward" : "archivebox") {
                    setArchived(person, !person.isArchived)
                }
                Button("Delete", systemImage: "trash", role: .destructive) { beginRemoval(person) }
            }
        }
        .accessibilityAction(named: Text("Edit \(person.name)")) { beginRename(person) }
        .accessibilityAction(named: Text("\(person.isArchived ? "Restore" : "Archive") \(person.name)")) {
            setArchived(person, !person.isArchived)
        }
        .accessibilityAction(named: Text("Delete \(person.name)")) { beginRemoval(person) }
        .confirmationDialog(
            removalTitle,
            isPresented: Binding(
                get: { model.removal?.targetObjectID == person.objectID },
                set: { if !$0 { model.removal = nil } }
            ),
            titleVisibility: .visible
        ) {
            if let removal = model.removal, removal.action != .keepArchived {
                Button(removal.action == .archive ? "Archive person" : "Delete person", role: .destructive) {
                    remove(removal)
                }
            }
            Button(model.removal?.action == .keepArchived ? "OK" : "Cancel", role: .cancel) { model.removal = nil }
        } message: {
            switch model.removal?.action {
            case .archive:
                Text("This person is assigned to groceries, so archiving keeps those assignments visible and recoverable.")
            case .keepArchived:
                Text("Groceries are still assigned to this archived person, so they must stay archived to keep those assignments visible.")
            case .delete, nil:
                Text("This person is not assigned to any groceries and can be deleted.")
            }
        }
    }

    private func personLabel(_ person: Person) -> some View {
        ShoppingStatusRowLabel(name: person.name, status: person.isArchived ? "Archived" : nil)
        .frame(maxWidth: .infinity, minHeight: ShoppingListMetrics.minimumRowHeight, alignment: .leading)
        .contentShape(Rectangle())
    }

    /// The editor's scope still matches the screen, and a renamed person is still listed.
    private func isCurrent(_ session: ManagementEditorSession) -> Bool {
        session.scope.matches(canonicalList: canonicalList)
            && (session.targetObjectID.map { id in householdPeople.contains { $0.objectID == id } } ?? true)
    }

    private func prepareBatch(_ action: ManagementBatchAction) {
        guard selectionAvailable, let context = commandContext else { return }
        model.prepareBatch(action, scope: commandScope, context: context)
    }

    private func applyBatch(_ token: ManagementBatchToken) {
        guard let context = commandContext else { return }
        model.applyBatch(token, context: context)
    }

    private func beginCreate() {
        guard let scope = commandScope else { return }
        model.beginCreate(scope: scope)
    }

    private func beginRename(_ person: Person) {
        guard selectionAvailable, householdPeople.contains(person), let scope = commandScope else { return }
        model.beginRename(id: person.id, objectID: person.objectID, name: person.name, scope: scope)
    }

    private func save(_ session: ManagementEditorSession) {
        guard let context = commandContext else { return }
        model.save(session, isCurrent: session.scope.matches(canonicalList: canonicalList), context: context)
    }

    private func reorder(from offsets: IndexSet, to destination: Int) {
        guard selectionAvailable, let context = commandContext, let scope = commandScope else { return }
        var ids = activePeople.map(\.id)
        ids.move(fromOffsets: offsets, toOffset: destination)
        model.reorder(ids, scope: scope, context: context)
    }

    private func setArchived(_ person: Person, _ archived: Bool) {
        guard selectionAvailable, householdPeople.contains(person),
              let context = commandContext, let scope = commandScope else { return }
        model.setArchived(archived, id: person.id, scope: scope, context: context)
    }

    private func beginRemoval(_ person: Person) {
        guard selectionAvailable, householdPeople.contains(person),
              let context = commandContext, let scope = commandScope else { return }
        model.beginRemoval(id: person.id, objectID: person.objectID, name: person.name, scope: scope, context: context)
    }

    private func remove(_ removal: ManagementRemoval) {
        guard selectionAvailable, let context = commandContext else { return }
        let isCurrent = householdPeople.contains { $0.objectID == removal.targetObjectID }
        model.remove(removal, isCurrent: isCurrent, context: context)
    }
}

#Preview("People") {
    ShoppingPreviewHost(.populated) { NavigationStack { PersonManagementView() } }
}
