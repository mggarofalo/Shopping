import AppIntents

/// `Search catalog` in Shortcuts: opens the app on the catalog, showing what matches the
/// text, or with the cursor in the search field when there is none.
struct SearchCatalogIntent: AppIntent {
    static let title: LocalizedStringResource = "Search catalog"
    static let supportedModes: IntentModes = .foreground(.immediate)

    @Parameter(title: "Text")
    var text: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Search the catalog for \(\.$text)")
    }

    @Dependency private var launch: Launch
    @Dependency private var navigation: Navigation

    @MainActor
    func perform() async throws -> some IntentResult {
        let text = text?.trimmingCharacters(in: .whitespaces) ?? ""
        if text.isEmpty {
            navigation.showCatalogSearch()
        } else {
            navigation.showCatalog(matching: text, in: try launch.home)
        }
        return .result()
    }
}
