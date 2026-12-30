import ShoppingCore

/// What putting an item on the list came to, for whoever asked to say so.
public struct Addition: Equatable, Sendable {
    public enum Outcome: Equatable, Sendable {
        case added
        /// It was on the list already, and nothing changed.
        case alreadyListed
        /// It was on the list and in my cart already, and nothing changed.
        case alreadyInMyCart
    }

    public let item: String
    /// The item's name as the Home has it, which may differ in case from what was typed.
    public let name: String
    public let outcome: Outcome
}

extension HomeState {
    /// The add field's Return, and the Shortcuts action: lists the catalog item with this
    /// name, creating it first when there is none. See `Command.add`.
    public func add(
        name: String, category: String? = nil, stores: [String] = [], oneTime: Bool = false
    ) throws(Refusal) -> Addition {
        try add(
            .add(name: name, category: category, stores: stores, oneTime: oneTime),
            existing: oneTime ? nil : home.catalogID(named: name)
        )
    }

    /// A tap on one of the add field's matches: lists that catalog item.
    public func add(item: String) throws(Refusal) -> Addition {
        try add(.list(item: item), existing: item)
    }

    /// `existing` is the item the command will list, when the Home already has it.
    private func add(_ command: Command, existing: String?) throws(Refusal) -> Addition {
        let wasListed = existing.flatMap { home.items[$0]?.listing } != nil
        guard let item = try run(command), let record = home.items[item] else { throw .notFound }
        let outcome: Addition.Outcome = if home.isInCart(item, of: me) {
            .alreadyInMyCart
        } else if wasListed {
            .alreadyListed
        } else {
            .added
        }
        return Addition(item: item, name: record.name, outcome: outcome)
    }
}
