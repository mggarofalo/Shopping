import Foundation

/// A Groceries read or action that failed, titled by what the user was doing.
struct GroceryActionFailure {
    enum Action: Equatable {
        case load
        case addToCart
        case removeFromCart
        case changeQuantity
        case needAgain
        case undoRemove
    }

    let action: Action
    let error: Error

    var title: String {
        switch action {
        case .load: "Couldn’t load groceries"
        case .addToCart: "Couldn’t move to In cart"
        case .removeFromCart: "Couldn’t move out of In cart"
        case .changeQuantity: "Couldn’t change quantity"
        case .needAgain: "Couldn’t add again"
        case .undoRemove: "Couldn’t undo remove"
        }
    }

    var message: String { error.localizedDescription }
}
