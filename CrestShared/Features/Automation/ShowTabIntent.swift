import AppIntents

/// Shows a tab in the Crest window in front.
struct ShowTabIntent: AppIntent {
    // MARK: - Static Variables

    static let title: LocalizedStringResource = "Switch to Tab"
    static let description = IntentDescription(
        "Shows a tab in the Crest window in front.", categoryName: "Tabs")
    #if os(iOS) || os(visionOS)
        /// Crest comes to the front to show what the shortcut asks.
        static let supportedModes: IntentModes = .foreground
    #endif

    static var parameterSummary: some ParameterSummary {
        Summary("Switch to \(\.$tab)")
    }

    // MARK: - Variables

    @Parameter(title: "Tab") var tab: BrowserTabEntity

    @Dependency private var automation: BrowserAutomation

    // MARK: - Actions - Performing

    @MainActor
    func perform() async throws -> some IntentResult {
        try await automation.showTab(tab.id)
        return .result()
    }
}
