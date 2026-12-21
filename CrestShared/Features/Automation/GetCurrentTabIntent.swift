import AppIntents

/// The tab the Crest window in front shows.
struct GetCurrentTabIntent: AppIntent {
    // MARK: - Static Variables

    static let title: LocalizedStringResource = "Get Current Tab"
    static let description = IntentDescription(
        "Gets the tab the Crest window in front shows, with its title and clean address.", categoryName: "Tabs")

    static var parameterSummary: some ParameterSummary {
        Summary("Get the current tab")
    }

    // MARK: - Variables

    @Dependency private var automation: BrowserAutomation

    // MARK: - Actions - Performing

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<BrowserTabEntity> {
        let tab = try await automation.shownTab()
        return .result(value: try await BrowserTabEntity.entities([tab], from: automation)[0])
    }
}
