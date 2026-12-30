import AppIntents

/// An address as Super Copy leaves it: without the trackers and redirect
/// wrappers Crest removes when it copies a link.
struct CleanLinkIntent: AppIntent {
    // MARK: - Static Variables

    static let title: LocalizedStringResource = "Clean Link"
    static let description = IntentDescription(
        "Removes trackers and redirect wrappers from an address, as Crest does when it copies a link.",
        categoryName: "Links")

    static var parameterSummary: some ParameterSummary {
        Summary("Clean \(\.$url)")
    }

    // MARK: - Variables

    @Parameter(title: "URL") var url: URL

    @Dependency private var automation: BrowserAutomation

    // MARK: - Actions - Performing

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<URL> {
        .result(value: try await automation.cleanLink(url))
    }
}
