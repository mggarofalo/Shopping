import AppIntents
import Foundation
import UIKit

struct AddGroceryIntent: ForegroundContinuableIntent {
    static var title: LocalizedStringResource = "Add item"
    static var description = IntentDescription("Add a remembered item to your selected Home, or create a new item in the app.")
    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(title: "Item name", requestValueDialog: "What would you like to add?")
    var name: String?

    @Parameter(title: "Catalog item")
    var catalogItem: CatalogItemEntity?

    static var parameterSummary: some ParameterSummary {
        When(\.$catalogItem, .hasAnyValue) {
            Summary("Add \(\.$catalogItem) to groceries")
        } otherwise: {
            Summary("Add \(\.$name) to groceries")
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        SiriActionLog.started("Prompted add")
        do {
            return try await .result(dialog: add())
        } catch {
            SiriActionLog.failed("Prompted add", error)
            throw error
        }
    }

    @MainActor
    private func add() async throws -> IntentDialog {
        let runtime = ShoppingApplicationRuntime.shared
        let context = try await CatalogActionContext(runtime: runtime, ready: runtime.ready())
        // A blank name is a missing one: ask rather than fail.
        let given = name.flatMap { CatalogAddDialogue.collapsed($0).isEmpty ? nil : $0 }
        let spoken: String?
        if catalogItem != nil || given != nil { spoken = given }
        else { spoken = try await $name.requestValue("What would you like to add?") }
        let dialogue = try await CatalogAddDialogue(context: context, name: spoken, entityID: catalogItem?.id)
        if let need = dialogue.existingOneTime {
            SiriActionLog.finished("Prompted add", "existing one-time need")
            return "\(need.title) is already on your grocery list."
        }
        if dialogue.candidates.isEmpty {
            try await Self.handOff(dialogue, appInFront: UIApplication.shared.applicationState == .active) { dialog, queue in
                try await requestToContinueInForeground(dialog) { try queue() }
            }
            SiriActionLog.finished("Prompted add", "handed off to the editor")
            return "Review \(dialogue.name) in the app, then save and add it."
        }
        let selectedID: String
        if dialogue.candidates.count == 1 {
            selectedID = context.entityID(for: dialogue.candidates[0].id)
            if let partial = dialogue.partialMatch {
                try await requestConfirmation(result: .result(dialog: "Did you mean \(partial.name)?"),
                                              confirmationActionName: .add)
            }
        } else {
            let choices = dialogue.candidates.enumerated().map {
                CatalogItemEntity(item: $0.element, context: context, choiceNumber: $0.offset + 1)
            }
            selectedID = try await $catalogItem.requestDisambiguation(
                among: choices, dialog: "Which catalog item do you mean?").id
        }
        let (item, _, added) = try await dialogue.add(entityID: selectedID)
        SiriActionLog.finished("Prompted add", added ? "added" : "existing catalog need")
        return added
            ? "Added \(item.name) to your grocery list."
            : "\(item.name) is already on your grocery list."
    }
}

extension AddGroceryIntent {
    /// Asking to continue while the app is already in front stalled the iOS 27 voice add
    /// in system execution (SHOPPING-258), so the editor is queued directly then, as
    /// `Add grocery by voice` does. Otherwise a declined question queues nothing.
    @MainActor
    static func handOff(
        _ dialogue: CatalogAddDialogue, appInFront: Bool,
        askToContinue: (IntentDialog, @escaping @MainActor () throws -> Void) async throws -> Void
    ) async throws {
        try dialogue.rejectRepeatedCreation()
        guard !appInFront else { return try dialogue.createInApp() }
        try await askToContinue("No catalog match for \(dialogue.name). Continue in Milk & Bananas to create it?") {
            try dialogue.createInApp()
        }
    }
}

enum CatalogActionError: LocalizedError, Equatable {
    case tooManyMatches, conflictingSelection

    var errorDescription: String? {
        switch self {
        case .tooManyMatches:
            return "Several catalog items match. Please try a more specific item name."
        case .conflictingSelection:
            return "The item name and selected catalog item do not match. Choose one item and try again."
        }
    }
}
