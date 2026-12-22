import AppIntents

/// Shows a Space in the Crest window in front.
struct ShowSpaceIntent: AppIntent {
    // MARK: - Static Variables

    static let title: LocalizedStringResource = "Switch Space"
    static let description = IntentDescription(
        "Shows a Space in the Crest window in front.", categoryName: "Spaces")
    #if os(iOS) || os(visionOS)
        /// Crest comes to the front to show what the shortcut asks.
        static let supportedModes: IntentModes = .foreground
    #endif

    static var parameterSummary: some ParameterSummary {
        Summary("Switch to \(\.$space)")
    }

    // MARK: - Variables

    @Parameter(title: "Space") var space: BrowserSpaceEntity

    @Dependency private var automation: BrowserAutomation

    // MARK: - Actions - Performing

    @MainActor
    func perform() async throws -> some IntentResult {
        try await automation.showSpace(space.id)
        return .result()
    }
}
