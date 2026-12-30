import AppIntents

/// The Focus filter that shows a Space while a Focus is on, and what the
/// window showed before, a Space or private browsing, once it ends. A Focus
/// that changes while no Crest window is up applies when one comes up.
struct BrowserSpaceFocusFilter: SetFocusFilterIntent {
    // MARK: - Static Variables

    static let title: LocalizedStringResource = "Show a Space"
    static let description: IntentDescription? = IntentDescription(
        "Shows a Crest Space while this Focus is on.")

    // MARK: - Variables

    @Parameter(title: "Space") var space: BrowserSpaceEntity?

    @Dependency private var automation: BrowserAutomation

    var displayRepresentation: DisplayRepresentation {
        guard let space else { return DisplayRepresentation(title: "Show a Space") }
        return DisplayRepresentation(title: "Show \(space.name)")
    }

    // MARK: - Actions - Performing

    /// The system runs the filter as its Focus starts, with the Space chosen,
    /// and as it ends, with none.
    @MainActor
    func perform() async throws -> some IntentResult {
        try await automation.focus(on: space?.id)
        return .result()
    }
}
