import AppIntents
import ShoppingStore

/// `Add item` in Shortcuts: puts the named item on the list as the add field's Return does,
/// without opening the app. The system runs it in the app's own process, started in the
/// background when the app is not running, so it changes the same `HomeState` the screens
/// read: one `home.json`, one sync state, and an open list shows the item at once.
struct AddItemIntent: AppIntent {
    static let title: LocalizedStringResource = "Add item"
    static let supportedModes: IntentModes = .background

    @Parameter(title: "Item")
    var name: String

    static var parameterSummary: some ParameterSummary {
        Summary("Add \(\.$name)")
    }

    @Dependency private var launch: Launch

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let state = try launch.home
        let addition: Addition
        do {
            addition = try state.add(name: name)
        } catch {
            throw ShortcutFailure(message: error.message)
        }
        // The system may suspend the app once this returns, so the change is on disk first.
        await state.waitForSave()
        if let saveError = state.saveError { throw ShortcutFailure(message: saveError) }
        return .result(dialog: "\(addition.answer)")
    }
}

extension Addition {
    /// What the action says it did.
    var answer: String {
        switch outcome {
        case .added: "Added \(name)"
        case .alreadyListed: "\(name) is already on the list"
        case .alreadyInMyCart: "\(name) is already in my cart"
        }
    }
}

/// Why a Shortcuts action stopped, in words Shortcuts shows.
struct ShortcutFailure: Error, CustomLocalizedStringResourceConvertible {
    let message: String

    var localizedStringResource: LocalizedStringResource { "\(message)" }
}

extension Launch {
    /// The Home the actions act on, or the reason the app could not open it.
    var home: HomeState {
        get throws(ShortcutFailure) {
            switch self {
            case .ready(let state, _): return state
            case .failed(let reason): throw ShortcutFailure(message: reason)
            }
        }
    }
}
