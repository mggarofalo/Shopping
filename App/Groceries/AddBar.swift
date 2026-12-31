import ShoppingCore
import ShoppingStore
import SwiftUI

/// The add field pinned under the list. Return lists the typed name, creating the item when
/// the catalog has none, and the field keeps focus for the next one. Catalog matches show
/// in a row above the field. Once something is typed, a menu at the field's end holds the
/// category, stores and one-time options. They apply to a new item and go back to their
/// defaults after each add; category and stores are left out while the name is a catalog
/// item's, which keeps its own. An add that puts no new row in view says why in one line
/// above the field.
struct AddBar: View {
    /// Called with the item that was listed, so the list can bring its row into view.
    let added: (String) -> Void

    @Environment(HomeState.self) private var state
    @Environment(Navigation.self) private var navigation
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var category: String?
    @State private var stores: [String] = []
    @State private var oneTime = false
    @State private var refusal: Refusal?
    @State private var notice: AddNotice?

    var body: some View {
        @Bindable var state = state
        @Bindable var navigation = navigation
        VStack(spacing: 8) {
            if !state.addMatches.isEmpty {
                matches
            }
            if let notice {
                line(notice)
            }
            // The system's glass, like the tab bar under it. The field fills it, so a tap anywhere takes focus.
            HStack(spacing: 0) {
                AddField(
                    placeholder: "Add an item", text: $state.addText, borderStyle: .none, minHeight: 44,
                    focus: navigation.addFieldFocus, focusTaken: $navigation.addFieldFocusTaken, submit: submit
                )
                if !state.addText.isEmpty {
                    options
                }
            }
            .padding(.leading)
            .glassEffect(.regular, in: .capsule)
            .padding(.horizontal)
        }
        .padding(.vertical, 8)
        .readableWidth()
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
                        add { () throws(Refusal) in try state.add(item: match.id) }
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

    /// The icon takes the accent once an option is off its default, so a set option shows before Return.
    private var options: some View {
        Menu {
            if !namesCatalogItem, !state.categories.isEmpty {
                Picker("Category", selection: $category) {
                    Text(RowSection.uncategorizedTitle).tag(String?.none)
                    ForEach(state.categories) { Text($0.name).tag(String?.some($0.id)) }
                }
                .pickerStyle(.menu)
                .accessibilityIdentifier("New item category")
            }
            if !namesCatalogItem, !state.stores.isEmpty {
                StoresMenu(stores: $stores)
            }
            Toggle("One-time", systemImage: "1.circle", isOn: $oneTime)
        } label: {
            Image(systemName: "slider.horizontal.3")
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(.rect)
        }
        .tint(category == nil && stores.isEmpty && !oneTime ? Color.secondary : Color.accentColor)
        .accessibilityLabel("Options")
        .accessibilityIdentifier("New item options")
    }

    /// Whether Return would list a catalog item as it is saved, so a category or store chosen
    /// here would be dropped. An exact match is always among the few matches shown.
    private var namesCatalogItem: Bool {
        guard !oneTime else { return false }
        let key = Names.key(state.addText)
        return state.addMatches.contains { Names.key($0.name) == key }
    }

    /// Return. An empty field lets the keyboard go; anything else is added and focus stays.
    private func submit() -> Bool {
        guard !state.addText.trimmingCharacters(in: .whitespaces).isEmpty else { return false }
        Signpost.add.begin()
        add { () throws(Refusal) in
            try state.add(name: state.addText, category: category, stores: stores, oneTime: oneTime)
        }
        return true
    }

    private func add(_ addition: () throws(Refusal) -> Addition) {
        do {
            let addition = try addition()
            state.addText = ""
            category = nil
            stores = []
            oneTime = false
            let item = addition.item
            if addition.outcome == .alreadyInMyCart {
                say(AddNotice(text: "\(addition.name): already in my cart.", hiddenItem: nil))
                return
            }
            added(item)
            let wasListed = addition.outcome == .alreadyListed
            let what = wasListed ? "\(addition.name): already on the list" : "Added \(addition.name)"
            if let store = state.stores.first(where: { $0.id == state.filter.store }),
               state.home.items[item]?.isEligible(at: store.id) == false {
                say(AddNotice(text: "\(what), hidden at \(store.name).", hiddenItem: item))
            } else {
                say(wasListed ? AddNotice(text: "\(what).", hiddenItem: nil) : nil)
            }
        } catch {
            refusal = error
        }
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

#Preview {
    Color.clear.safeAreaInset(edge: .bottom) { AddBar { _ in } }.previewHome().environment(Navigation())
}
