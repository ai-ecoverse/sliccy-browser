import AppIntents

/// The tools the page in a tab offers through WebMCP, which loads that page
/// when it isn't loaded.
struct GetPageToolsIntent: AppIntent {
    // MARK: - Static Variables

    static let title: LocalizedStringResource = "Get Page Tools"
    static let description = IntentDescription(
        "Gets the tools the page in a Crest tab offers, with the arguments each takes.", categoryName: "Page Tools")

    static var parameterSummary: some ParameterSummary {
        Summary("Get the tools of \(\.$tab)")
    }

    // MARK: - Variables

    @Parameter(title: "Tab") var tab: BrowserTabEntity

    @Dependency private var automation: BrowserMacAutomation

    // MARK: - Actions - Performing

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<[BrowserPageToolEntity]> {
        .result(value: try await automation.agents().automationTools(in: tab.id).map(BrowserPageToolEntity.init))
    }
}
