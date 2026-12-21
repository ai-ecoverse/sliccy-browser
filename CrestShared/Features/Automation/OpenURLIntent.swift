import AppIntents

/// Opens an address as a new tab of a Space, shown in front unless the
/// shortcut opens it in the background, and returns the tab.
struct OpenURLIntent: AppIntent {
    // MARK: - Static Variables

    static let title: LocalizedStringResource = "Open URL"
    static let description = IntentDescription(
        "Opens an address as a new tab in a Crest Space.", categoryName: "Tabs")
    #if os(iOS) || os(visionOS)
        /// Crest comes to the front to show what the shortcut asks.
        static let supportedModes: IntentModes = .foreground
    #endif

    static var parameterSummary: some ParameterSummary {
        Summary("Open \(\.$url) in \(\.$space)") {
            \.$inBackground
        }
    }

    // MARK: - Variables

    @Parameter(title: "URL") var url: URL
    @Parameter(title: "Space", description: "The Space in front when none is chosen.") var space: BrowserSpaceEntity?
    @Parameter(title: "In Background", default: false) var inBackground: Bool

    @Dependency private var automation: BrowserAutomation

    // MARK: - Actions - Performing

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<BrowserTabEntity> {
        let tab = try await automation.openTab(url, in: space?.id, shows: !inBackground)
        return .result(value: try await BrowserTabEntity.entities([tab], from: automation)[0])
    }
}
