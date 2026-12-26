import ShoppingCore
import ShoppingStore
import SwiftUI

/// The add field pinned under the list. Return lists the typed name, creating the item when
/// the catalog has none, and the field keeps focus for the next one. Catalog matches show
/// in a row above the field. The category, stores and one-time controls show once something
/// is typed, apply to a new item and go back to their defaults after each add; category and
/// stores hide while the name is a catalog item's, which keeps its own. An add that
/// puts no new row in view says why in one line above the field.
struct AddBar: View {
    /// Called with the item that was listed, so the list can bring its row into view.
    let added: (String) -> Void

    @Environment(HomeState.self) private var state
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var category: String?
    @State private var stores: Set<String> = []
    @State private var oneTime = false
    @State private var refusal: Refusal?
    @State private var notice: AddNotice?

    var body: some View {
        @Bindable var state = state
        VStack(spacing: 8) {
            if !state.addMatches.isEmpty {
                matches
            }
            if !state.addText.isEmpty {
                options
            }
            if let notice {
                line(notice)
            }
            // The system's glass, like the tab bar under it. The field fills it, so a tap anywhere takes focus.
            AddField(
                placeholder: "Add an item", text: $state.addText, borderStyle: .none, minHeight: 44, submit: submit
            )
                .padding(.horizontal)
                .glassEffect(.regular, in: .capsule)
                .padding(.horizontal)
        }
        .padding(.vertical, 8)
        .refusalAlert($refusal)
        // The line is about the last add. It goes when the next one starts or the store changes.
        .onChange(of: state.addText) {
            if !state.addText.isEmpty { notice = nil }
        }
        .onChange(of: state.filter.store) {
            notice = nil
        }
    }

    private func line(_ notice: AddNotice) -> some View {
        // Large text leaves no room for the control beside the line, so it goes underneath.
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
        return layout {
            Text(notice.text)
                .accessibilityIdentifier("Add notice")
                .frame(maxWidth: .infinity, alignment: .leading)
            if let item = notice.hiddenItem {
                Button("Show all stores") {
                    state.filter.store = nil
                    added(item)
                }
            }
        }
        .font(.subheadline)
        .padding(.horizontal)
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
        .buttonStyle(.glass)
        .accessibilityIdentifier("Matches")
    }

    private var options: some View {
        ScrollView(.horizontal) {
            HStack {
                if !namesCatalogItem, !state.categories.isEmpty {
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
                if !namesCatalogItem, !state.stores.isEmpty {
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
        .buttonStyle(.glass)
        .controlSize(.small)
    }

    /// Whether Return would list a catalog item as it is saved, so a category or store chosen
    /// here would be dropped. An exact match is always among the few matches shown.
    private var namesCatalogItem: Bool {
        guard !oneTime else { return false }
        let key = Names.key(state.addText)
        return state.addMatches.contains { Names.key($0.name) == key }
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
            let wasListed = lists(command)
            let item = try state.run(command)
            state.addText = ""
            category = nil
            stores = []
            oneTime = false
            guard let item, let record = state.home.items[item] else { return }
            if state.home.isInCart(item) {
                say(AddNotice(text: "\(record.name): already in my cart.", hiddenItem: nil))
                return
            }
            added(item)
            let what = wasListed ? "\(record.name): already on the list" : "Added \(record.name)"
            if let store = state.stores.first(where: { $0.id == state.filter.store }), !record.isEligible(at: store.id) {
                say(AddNotice(text: "\(what), hidden at \(store.name).", hiddenItem: item))
            } else {
                say(wasListed ? AddNotice(text: "\(what).", hiddenItem: nil) : nil)
            }
        } catch {
            refusal = error
        }
    }

    /// Whether the command names an item that is already listed, so that running it changes nothing.
    private func lists(_ command: Command) -> Bool {
        let item: String? = switch command {
        case .list(let item): item
        case .add(let name, _, _, false): state.home.catalogID(named: name)
        default: nil
        }
        return item.flatMap { state.home.items[$0]?.listing } != nil
    }

    private func say(_ notice: AddNotice?) {
        self.notice = notice
        if let notice { AccessibilityNotification.Announcement(notice.text).post() }
    }
}

/// Why the last add put no new row in view.
private struct AddNotice: Equatable {
    let text: String
    /// The added item, when the selected store hides it.
    let hiddenItem: String?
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
