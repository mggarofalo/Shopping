import ShoppingCore
import ShoppingStore
import SwiftUI

/// The add field pinned under the list. Return lists the typed name, creating the item when
/// the catalog has none, and the field keeps focus for the next one. Catalog matches show
/// in a row above the field. The category, stores and one-time controls apply to a new item
/// and go back to their defaults after each add.
struct AddBar: View {
    /// Called with the item that was listed, so the list can bring its row into view.
    let added: (String) -> Void

    @Environment(HomeState.self) private var state
    @State private var focused = false
    @State private var category: String?
    @State private var stores: Set<String> = []
    @State private var oneTime = false
    @State private var refusal: Refusal?

    var body: some View {
        @Bindable var state = state
        VStack(spacing: 8) {
            if !state.addMatches.isEmpty {
                matches
            }
            if focused || !state.addText.isEmpty {
                options
            }
            AddField(text: $state.addText, isEditing: $focused, submit: submit)
                .padding(.horizontal)
        }
        .padding(.vertical, 8)
        .background(.bar)
        .refusalAlert($refusal)
    }

    private var matches: some View {
        ScrollView(.horizontal) {
            HStack {
                ForEach(state.addMatches) { match in
                    Button(match.name, systemImage: match.onList ? "checkmark" : "plus") {
                        add(.list(item: match.id))
                    }
                    .accessibilityHint(match.onList ? "Already on the list" : "Adds it to the list")
                }
            }
            .padding(.horizontal)
        }
        .scrollIndicators(.hidden)
        .buttonStyle(.bordered)
        .accessibilityIdentifier("Matches")
    }

    private var options: some View {
        ScrollView(.horizontal) {
            HStack {
                if !state.categories.isEmpty {
                    Menu {
                        Picker("Category", selection: $category) {
                            Text(RowSection.uncategorizedTitle).tag(String?.none)
                            ForEach(state.categories) { Text($0.name).tag(String?.some($0.id)) }
                        }
                    } label: {
                        Label(name(of: category, in: state.categories) ?? "Category", systemImage: "tag")
                    }
                    .accessibilityIdentifier("New item category")
                }
                if !state.stores.isEmpty {
                    Menu {
                        ForEach(state.stores) { store in
                            Toggle(store.name, isOn: $stores.contains(store.id))
                        }
                    } label: {
                        Label(storesTitle, systemImage: "storefront")
                    }
                    .menuActionDismissBehavior(.disabled)
                    .accessibilityIdentifier("New item stores")
                }
                Toggle("One-time", systemImage: "1.circle", isOn: $oneTime)
                    .toggleStyle(.button)
            }
            .padding(.horizontal)
        }
        .scrollIndicators(.hidden)
        .buttonStyle(.bordered)
        .controlSize(.small)
    }

    private var storesTitle: String {
        let chosen = state.stores.filter { stores.contains($0.id) }.map(\.name)
        return chosen.isEmpty ? "Any store" : chosen.joined(separator: ", ")
    }

    private func name(of id: String?, in rows: [SettingsRow]) -> String? {
        rows.first { $0.id == id }?.name
    }

    /// Return. An empty field lets the keyboard go; anything else is added and focus stays.
    private func submit() -> Bool {
        guard !state.addText.trimmingCharacters(in: .whitespaces).isEmpty else { return false }
        Signpost.add.begin()
        add(.add(
            name: state.addText, category: category,
            stores: state.stores.map(\.id).filter(stores.contains), oneTime: oneTime
        ))
        return true
    }

    private func add(_ command: Command) {
        do {
            let item = try state.run(command)
            state.addText = ""
            category = nil
            stores = []
            oneTime = false
            if let item { added(item) }
        } catch {
            refusal = error
        }
    }
}

extension Binding {
    /// Whether the set holds `element`; setting it inserts or removes the element.
    func contains<Element: Hashable & Sendable>(_ element: Element) -> Binding<Bool> where Value == Set<Element> {
        Binding<Bool>(
            get: { wrappedValue.contains(element) },
            set: { if $0 { wrappedValue.insert(element) } else { wrappedValue.remove(element) } }
        )
    }
}

#Preview {
    Color.clear.safeAreaInset(edge: .bottom) { AddBar { _ in } }.previewHome()
}
