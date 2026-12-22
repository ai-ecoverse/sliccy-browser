import AppIntents

/// The readable text of the page in a tab, as Markdown, which loads that
/// page when it isn't loaded.
struct GetPageTextIntent: AppIntent {
    // MARK: - Static Variables

    static let title: LocalizedStringResource = "Get Page Text"
    static let description = IntentDescription(
        "Gets the readable text of the page in a Crest tab as Markdown.", categoryName: "Tabs")
    #if os(iOS) || os(visionOS)
        /// Crest comes to the front to show what the shortcut asks.
        static let supportedModes: IntentModes = .foreground
    #endif

    static var parameterSummary: some ParameterSummary {
        Summary("Get the text of \(\.$tab)")
    }

    // MARK: - Variables

    @Parameter(title: "Tab") var tab: BrowserTabEntity

    @Dependency private var automation: BrowserAutomation

    // MARK: - Actions - Performing

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        .result(value: try await automation.pageText(in: tab.id))
    }
}
