import AppIntents

/// Opens private browsing, at an address when the shortcut gives one.
struct OpenPrivateWindowIntent: AppIntent {
    // MARK: - Static Variables

    static let title: LocalizedStringResource = "New Private Window"
    static let description = IntentDescription(
        "Opens private browsing in Crest, at an address when one is given.", categoryName: "Windows")
    #if os(iOS) || os(visionOS)
        /// Crest comes to the front to show what the shortcut asks.
        static let supportedModes: IntentModes = .foreground
    #endif

    static var parameterSummary: some ParameterSummary {
        Summary("Open a private window at \(\.$url)")
    }

    // MARK: - Variables

    @Parameter(title: "URL") var url: URL?

    @Dependency private var automation: BrowserAutomation

    // MARK: - Actions - Performing

    @MainActor
    func perform() async throws -> some IntentResult {
        try await automation.openPrivateWindow(at: url)
        return .result()
    }
}
