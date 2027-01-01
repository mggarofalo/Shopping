import Foundation

/// Why a command was not carried out. The Home is unchanged.
public enum Refusal: Error, Equatable, Sendable {
    case emptyName
    /// Another item, store, category or person already has this name.
    case nameTaken(existing: String)
    case invalidQuantity
    /// A store or category that items still use cannot be deleted.
    case inUse(name: String, itemCount: Int)
    case notListed
    case notFound

    public var message: String {
        switch self {
        case .emptyName:
            "Enter a name."
        case .nameTaken(let existing):
            "“\(existing)” already exists."
        case .invalidQuantity:
            "Quantity is blank or a whole number from 1 to 99."
        case .inUse(let name, let itemCount):
            "\(itemCount) \(itemCount == 1 ? "item uses" : "items use") \(name). Move \(itemCount == 1 ? "it" : "them") first."
        case .notListed:
            "That item is not on the list."
        case .notFound:
            "That is no longer here."
        }
    }
}
