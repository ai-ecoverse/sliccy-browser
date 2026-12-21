import AppIntents

/// Opens an address in Peek over the tab the Crest window in front shows.
struct OpenPeekIntent: AppIntent {
    // MARK: - Static Variables

    static let title: LocalizedStringResource = "Open in Peek"
    static let description = IntentDescription(
        "Opens an address in Peek over the tab the Crest window in front shows.", categoryName: "Windows")
    #if os(iOS) || os(visionOS)
        /// Crest comes to the front to show what the shortcut asks.
        static let supportedModes: IntentModes = .foreground
    #endif

    static var parameterSummary: some ParameterSummary {
        Summary("Peek at \(\.$url)")
    }

    // MARK: - Variables

    @Parameter(title: "URL") var url: URL

    @Dependency private var automation: BrowserAutomation

    // MARK: - Actions - Performing

    @MainActor
    func perform() async throws -> some IntentResult {
        try await automation.openPeek(url)
        return .result()
    }
}
