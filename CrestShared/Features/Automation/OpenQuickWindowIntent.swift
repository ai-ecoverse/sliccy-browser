import AppIntents

/// Opens an address in a Quick Window of a Space.
struct OpenQuickWindowIntent: AppIntent {
    // MARK: - Static Variables

    static let title: LocalizedStringResource = "Open in Quick Window"
    static let description = IntentDescription(
        "Opens an address in a Crest Quick Window, which you can keep as a tab or let go.", categoryName: "Windows")
    #if os(iOS) || os(visionOS)
        /// Crest comes to the front to show what the shortcut asks.
        static let supportedModes: IntentModes = .foreground
    #endif

    static var parameterSummary: some ParameterSummary {
        Summary("Open \(\.$url) in a Quick Window") {
            \.$space
        }
    }

    // MARK: - Variables

    @Parameter(title: "URL") var url: URL
    @Parameter(title: "Space", description: "The Space in front when none is chosen.") var space: BrowserSpaceEntity?

    @Dependency private var automation: BrowserAutomation

    // MARK: - Actions - Performing

    @MainActor
    func perform() async throws -> some IntentResult {
        try await automation.openQuickWindow(url, in: space?.id)
        return .result()
    }
}
