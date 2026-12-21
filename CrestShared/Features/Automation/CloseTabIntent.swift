import AppIntents

/// Closes an open tab. Pinned and saved tabs are the person's, and stay.
struct CloseTabIntent: AppIntent {
    // MARK: - Static Variables

    static let title: LocalizedStringResource = "Close Tab"
    static let description = IntentDescription(
        "Closes an open Crest tab. Pinned and saved tabs stay.", categoryName: "Tabs")

    static var parameterSummary: some ParameterSummary {
        Summary("Close \(\.$tab)")
    }

    // MARK: - Variables

    @Parameter(title: "Tab") var tab: BrowserTabEntity

    @Dependency private var automation: BrowserAutomation

    // MARK: - Actions - Performing

    @MainActor
    func perform() async throws -> some IntentResult {
        try await automation.closeTab(tab.id)
        return .result()
    }
}
