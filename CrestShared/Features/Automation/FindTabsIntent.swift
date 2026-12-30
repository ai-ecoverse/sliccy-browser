import AppIntents

/// The tabs of the person's own Spaces a shortcut may use, narrowed to a
/// Space, to pinned tabs, or to words in their titles or addresses.
struct FindTabsIntent: AppIntent {
    // MARK: - Static Variables

    static let title: LocalizedStringResource = "Find Tabs"
    static let description = IntentDescription(
        "Finds Crest tabs by Space, by whether they are pinned, or by words in their titles or addresses.",
        categoryName: "Tabs")

    static var parameterSummary: some ParameterSummary {
        Summary("Find tabs containing \(\.$text)") {
            \.$space
            \.$pinnedOnly
        }
    }

    // MARK: - Variables

    @Parameter(title: "Containing") var text: String?
    @Parameter(title: "Space") var space: BrowserSpaceEntity?
    @Parameter(title: "Pinned Only", default: false) var pinnedOnly: Bool

    @Dependency private var automation: BrowserAutomation

    // MARK: - Actions - Performing

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<[BrowserTabEntity]> {
        let tabs = try await automation.findTabs(in: space?.id, pinnedOnly: pinnedOnly, containing: text)
        return .result(value: try await BrowserTabEntity.entities(tabs, from: automation))
    }
}
